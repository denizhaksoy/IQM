#include <IQM/hdrvdp_common/resident_optics.h>
#include <IQM/hdrvdp_common/resident_baseband.h>
#include <IQM/hdrvdp_common/resident_masking.h>
#include <IQM/hdrvdp_common/resident_pyramid.h>
#include <IQM/hdrvdp_common/resident_csf.h>
#include <IQM/hdrvdp_common/resident_photoreceptor.h>
#include <vulkan_instance.h>
#include <algorithm>
#include <fstream>
#include <cstring>
#include <iostream>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>
using namespace IQM::HDRVDP;
using namespace IQM::Bin;
static void checkResult(VkResult r, const char* operation) {
    if (r != VK_SUCCESS)
        throw std::runtime_error(
            std::string(operation) + ": Vulkan error: " + std::to_string(int(r)));
}

#define check(x) checkResult((x), #x)

struct Buffer {
 VkDevice d; VkBuffer b{}; VkDeviceMemory m{}; size_t n;
 Buffer(VkDevice dev,VkPhysicalDevice phys,size_t bytes,bool local=false):d(dev),n(bytes){
  VkBufferCreateInfo c{VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO}; c.size=n;c.usage=VK_BUFFER_USAGE_STORAGE_BUFFER_BIT|VK_BUFFER_USAGE_TRANSFER_SRC_BIT|VK_BUFFER_USAGE_TRANSFER_DST_BIT;c.sharingMode=VK_SHARING_MODE_EXCLUSIVE;check(vkCreateBuffer(d,&c,nullptr,&b));
  VkMemoryRequirements r;vkGetBufferMemoryRequirements(d,b,&r);VkPhysicalDeviceMemoryProperties p;vkGetPhysicalDeviceMemoryProperties(phys,&p);
  uint32_t i=0;for(;i<p.memoryTypeCount;++i)if((r.memoryTypeBits&(1u<<i))&&(p.memoryTypes[i].propertyFlags&(local?1u:6u))==(local?1u:6u))break;
  if(i==p.memoryTypeCount)throw std::runtime_error("No coherent host visible memory");
  VkMemoryAllocateInfo a{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};a.allocationSize=r.size;a.memoryTypeIndex=i;check(vkAllocateMemory(d,&a,nullptr,&m));check(vkBindBufferMemory(d,b,m,0));
 }
 ~Buffer(){vkDestroyBuffer(d,b,nullptr);vkFreeMemory(d,m,nullptr);}
 void write(const void* x){void* p;check(vkMapMemory(d,m,0,n,0,&p));memcpy(p,x,n);vkUnmapMemory(d,m);}
 void read(void* x){void* p;check(vkMapMemory(d,m,0,n,0,&p));memcpy(x,p,n);vkUnmapMemory(d,m);}
};
void barrier(VkCommandBuffer c,VkPipelineStageFlags a,VkPipelineStageFlags b,VkAccessFlags x,VkAccessFlags y){VkMemoryBarrier m{VK_STRUCTURE_TYPE_MEMORY_BARRIER};m.srcAccessMask=x;m.dstAccessMask=y;vkCmdPipelineBarrier(c,a,b,0,1,&m,0,nullptr,0,nullptr);}

static void load(const std::string& path, std::vector<char>& data){
 std::ifstream in(path,std::ios::binary|std::ios::ate);
 if(!in||in.tellg()!=static_cast<std::streamoff>(data.size()))throw std::runtime_error("invalid file length: "+path);
 in.seekg(0);if(!in.read(data.data(),static_cast<std::streamsize>(data.size())))throw std::runtime_error("read: "+path);
}




BufferRegion whole(BufferView v){return {v,0,v.bytes};}
struct Harness {
 VkDevice d;VkPhysicalDevice phys;VkQueue q;VkCommandBuffer cmd;
 std::vector<std::unique_ptr<Buffer>> owners,staging;
 ResidentGraph graph;
 Harness(VkDevice dev,VkPhysicalDevice p,VkQueue queue,VkCommandBuffer c,const std::string& path):d(dev),phys(p),q(queue),cmd(c),graph(p,dev,c,path){
  VkCommandBufferBeginInfo begin{VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO};check(vkBeginCommandBuffer(cmd,&begin));
 }
 BufferView input(const char* x,size_t bytes){
  staging.push_back(std::make_unique<Buffer>(d,phys,bytes));
  auto* u=staging.back().get();u->write(x);
  owners.push_back(std::make_unique<Buffer>(d,phys,bytes,true));auto* b=owners.back().get();
  barrier(cmd,VK_PIPELINE_STAGE_HOST_BIT,VK_PIPELINE_STAGE_TRANSFER_BIT,VK_ACCESS_HOST_WRITE_BIT,VK_ACCESS_TRANSFER_READ_BIT);
  VkBufferCopy cp{0,0,bytes};vkCmdCopyBuffer(cmd,u->b,b->b,1,&cp);return {b->b,bytes};
 }
 BufferView inputFile(const std::string& path,size_t bytes){std::vector<char> data(bytes);load(path,data);return input(data.data(),bytes);}
 void finish(std::vector<BufferRegion> regions,const std::string& path){
  size_t total=0;for(auto&r:regions)total+=r.bytes;Buffer down(d,phys,total);
  graph.computeToTransfer();
  VkDeviceSize offset=0;
  for(auto&r:regions){graph.copy(r,{down.b,down.n},offset);offset+=r.bytes;}
  barrier(cmd,VK_PIPELINE_STAGE_TRANSFER_BIT,VK_PIPELINE_STAGE_HOST_BIT,VK_ACCESS_TRANSFER_WRITE_BIT,VK_ACCESS_HOST_READ_BIT);
  check(vkEndCommandBuffer(cmd));VkSubmitInfo sub{VK_STRUCTURE_TYPE_SUBMIT_INFO};sub.commandBufferCount=1;sub.pCommandBuffers=&cmd;check(vkQueueSubmit(q,1,&sub,VK_NULL_HANDLE));check(vkQueueWaitIdle(q));
  std::vector<char> output(total);down.read(output.data());std::ofstream f(path,std::ios::binary);f.write(output.data(),output.size());if(!f)throw std::runtime_error("output");
 }
};
int main(int argc,char**argv){try{
 // w h channels shape image spectral_matrix jnd_table downstream_params constants assets runtime out profile pool mask csf_model
 if(argc!=20)throw std::runtime_error("invalid arguments");
 HDR2DownstreamInput in;HDR2MaskInput m;
 m.width=in.width=std::stoul(argv[1]);m.height=in.height=std::stoul(argv[2]);in.channels=std::stoul(argv[3]);
 std::string profile=argv[13],assets=argv[10];
 uint32_t opticalEnabled=std::stoul(argv[19]);if(opticalEnabled>1)throw std::runtime_error("invalid MTF option");
 uint32_t pool=std::stoul(argv[14]),mask=std::stoul(argv[15]);
 if((profile!="legacy"&&profile!="corrected")||pool>1||mask>1)throw std::runtime_error("profile");
 in.profile=profile=="legacy"?ReconstructionProfile::LegacyOctave:ReconstructionProfile::CorrectedOctave;
 in.spatialPooling=pool!=0;m.enabled=mask!=0;
 std::ifstream shape(argv[4]);uint32_t count=0;if(!(shape>>count)||count<2||count>66||(count-2)%4)throw std::runtime_error("band count");
 m.bands.resize(count);size_t n=0;
 for(auto&b:m.bands){if(!(shape>>b.width>>b.height)||!b.width||!b.height||b.width>in.width||b.height>in.height)throw std::runtime_error("band shape");n+=size_t(b.width)*b.height;}
 std::vector<char> params(184ull*count);
 load(argv[8],params);
 VulkanInstance instance(true,"NVIDIA",true);
 if(static_cast<VkDebugUtilsMessengerEXT>(*instance.debugMessenger)==VK_NULL_HANDLE||!instance.syncValidationEnabled)throw std::runtime_error("sync validation unavailable");
 VkDevice d=static_cast<VkDevice>(**instance.device());VkPhysicalDevice phys=static_cast<VkPhysicalDevice>(**instance.physicalDevice());
 VkQueue q=static_cast<VkQueue>(**instance.queue());VkCommandBuffer cmd=static_cast<VkCommandBuffer>(**instance.cmdBuf());
 VkCommandPool cp=static_cast<VkCommandPool>(**instance.cmdPool());vk::raii::Fence fence(*instance.device(),vk::FenceCreateInfo{});VkFence f=static_cast<VkFence>(*fence);
 {
 Harness t(d,phys,q,cmd,argv[11]);in.imagePair=t.inputFile(argv[5],16ull*in.width*in.height*in.channels);
 m.constants=t.inputFile(argv[9],40);
 for(uint32_t k=0;k<count;++k)m.bands[k].parameters=t.input(params.data()+184ull*k,184);
 const char* names[]={"hi0","lo0","lo","b0","b1","b2","b3"};uint32_t ks[]={15,9,17,9,9,9,9};
 for(int k=0;k<7;++k)in.filters[k]=t.inputFile(assets+"/"+names[k]+".bin",8ull*ks[k]*ks[k]);
 auto optics=recordHDR2Optics(t.graph,phys,d,q,cp,f,cmd,{in.width,in.height,in.channels,in.imagePair,t.inputFile(argv[17],72),t.inputFile(argv[18],8ull*in.channels),opticalEnabled!=0});
 auto photo=recordHDR2Photoreceptor(t.graph,{in.width,in.height,in.channels,optics.opticalPair,t.inputFile(argv[6],32ull*in.channels),t.inputFile(argv[7],8ull*8192)});
 HDR2PyramidInput pin{in.width,in.height,(count-2)/4,photo.responsePair,in.filters};
 auto pyramid=recordHDR2Pyramid(t.graph,pin);
 if(pyramid.size()!=count)throw std::runtime_error("pyramid band count");
 auto csfTable=t.inputFile(argv[16],8ull*(30+256));
 auto base=recordHDR2Baseband(t.graph,phys,d,q,cp,f,cmd,{in.width,in.height,photo.adaptationPair,pyramid.back(),csfTable,m.bands.back().parameters});
 pyramid.back().pair=base.filteredPair;
 for(uint32_t k=0;k<count;++k){auto& b=m.bands[k];const auto& p=pyramid[k];
 if(b.width!=p.width||b.height!=p.height)throw std::runtime_error("pyramid shape");
 b.pair=p.pair;}
 HDR2CSFInput cin;cin.width=in.width;cin.height=in.height;
 cin.adaptationPair=photo.adaptationPair;
 cin.modelTable=csfTable;cin.bands=pyramid;
 for(const auto& b:m.bands)cin.parameters.push_back(b.parameters);
 auto csf=recordHDR2CSF(t.graph,cin);
 for(uint32_t k=0;k<count;++k)m.bands[k].noise=csf.noise[k];
 auto masked=recordHDR2Masking(t.graph,m);in.bands=masked.downstream;
 auto out=recordHDR2Downstream(t.graph,in);
 std::vector<BufferRegion> regions;
 for(auto v:{optics.mtf,optics.rawPair,optics.opticalPair})regions.push_back(whole(v));
 for(auto v:{base.means,base.parameters,base.rho,base.filters,base.rawPair})regions.push_back(whole(v));
 for(auto v:{photo.lmsr,photo.adaptationPair,photo.jnd,photo.columns,photo.means,photo.centered,photo.responsePair})regions.push_back(whole(v));
 regions.push_back(whole(csf.logAdaptation));
 for(uint32_t k=0;k<count;++k){
 regions.push_back(whole(csf.table[k]));regions.push_back(whole(csf.logAdaptationBand[k]));
 regions.push_back(whole(csf.sensitivity[k]));regions.push_back(whole(csf.noise[k]));
 }
 for(const auto& b:pyramid)regions.push_back(whole(b.pair));
 for(uint32_t k=0;k<count;++k){regions.push_back(whole(masked.mutual[k]));regions.push_back(whole(masked.orientationSum[k]));regions.push_back(whole(masked.details[k]));}
 for(auto v:{out.qualityContributions,out.qualityScores,out.signedReconstruction,out.maps,out.poolingStats,out.finalScalars})regions.push_back(whole(v));
 t.finish(regions,argv[12]);
 }
 std::cout<<"OPTICS_RESIDENT=1\nMTF_ENABLED="<<opticalEnabled<<"\nMETRIC_FFT_GPU="<<opticalEnabled<<"\n";
 std::cout<<"BASEBAND_RESIDENT=1\nBASEBAND_FFT_GPU=1\n";
 std::cout<<"PHOTO_RESIDENT=1\nCSF_RESIDENT=1\nPYRAMID_RESIDENT=1\nRECON_PROFILE="<<profile<<"\nMASKING_ENABLED="<<mask<<"\n";
 std::cout<<"RESIDENT_API=1\nGPU_SUBMITS=1\nSYNC_VALIDATION="<<(instance.syncValidationEnabled?1:0)<<"\nDEVICE="<<instance.selectedDevice<<"\nVALIDATION_ERRORS="<<instance.validationErrorCount()<<"\nVALIDATION_WARNINGS="<<instance.validationWarningCount()<<"\n";
 return instance.validationErrorCount()||instance.validationWarningCount()?2:0;
}catch(const std::exception&e){std::cerr<<e.what()<<"\n";return 1;}}
