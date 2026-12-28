#include <IQM/hdrvdp_common/resident_hdrvdp2.h>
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
 // w h c encoding automatic raw explicit-surround ppd settings spectral jnd csf mask quality sp3 runtime out profile pool mask mtf
 if(argc!=22)throw std::runtime_error("invalid arguments");
 HDR2FullInput in;auto& di=in.display;
 di.width=std::stoul(argv[1]);di.height=std::stoul(argv[2]);di.channels=std::stoul(argv[3]);
 di.encoding=HDR2Encoding(std::stoul(argv[4]));uint32_t automatic=std::stoul(argv[5]);if(automatic>1)throw std::runtime_error("surround mode");di.automaticSurround=automatic!=0;
 in.pixelsPerDegree=std::stod(argv[8]);
 std::string profile=argv[18];if(profile!="legacy"&&profile!="corrected")throw std::runtime_error("profile");
 in.profile=profile=="legacy"?ReconstructionProfile::LegacyOctave:ReconstructionProfile::CorrectedOctave;
 uint32_t pool=std::stoul(argv[19]),mask=std::stoul(argv[20]),mtf=std::stoul(argv[21]);if(pool>1||mask>1||mtf>1)throw std::runtime_error("invalid options");
 in.spatialPooling=pool!=0;in.masking=mask!=0;in.mtf=mtf!=0;
 std::vector<char> quality(168);load(argv[14],quality);memcpy(in.quality.data(),quality.data(),168);
 VulkanInstance instance(true,"NVIDIA",true);
 if(static_cast<VkDebugUtilsMessengerEXT>(*instance.debugMessenger)==VK_NULL_HANDLE||!instance.syncValidationEnabled)throw std::runtime_error("sync validation unavailable");
 VkDevice d=static_cast<VkDevice>(**instance.device());VkPhysicalDevice phys=static_cast<VkPhysicalDevice>(**instance.physicalDevice());
 VkQueue q=static_cast<VkQueue>(**instance.queue());VkCommandBuffer cmd=static_cast<VkCommandBuffer>(**instance.cmdBuf());
 VkCommandPool cp=static_cast<VkCommandPool>(**instance.cmdPool());vk::raii::Fence fence(*instance.device(),vk::FenceCreateInfo{});VkFence f=static_cast<VkFence>(*fence);
 uint32_t levels=0;
 {
 Harness t(d,phys,q,cmd,argv[16]);di.decodedPair=t.inputFile(argv[6],16ull*di.width*di.height*di.channels);
 if(!di.automaticSurround)di.explicitSurround=t.inputFile(argv[7],8ull*di.channels);
 in.mtfSettings=t.inputFile(argv[9],72);in.spectralMatrix=t.inputFile(argv[10],32ull*di.channels);in.jndTable=t.inputFile(argv[11],8ull*8192);
 in.csfModel=t.inputFile(argv[12],8ull*286);in.maskConstants=t.inputFile(argv[13],40);
 std::string assets=argv[15];const char*names[]={"hi0","lo0","lo","b0","b1","b2","b3"};uint32_t ks[]={15,9,17,9,9,9,9};
 for(int k=0;k<7;++k)in.filters[k]=t.inputFile(assets+"/"+names[k]+".bin",8ull*ks[k]*ks[k]);
 auto out=recordHDR2Full(t.graph,phys,d,q,cp,f,cmd,in);levels=out.levels;
 std::vector<BufferRegion> regions;
 for(auto v:{out.display.emittedPair,out.display.surround,out.optics.mtf,out.optics.rawPair,out.optics.opticalPair})regions.push_back(whole(v));
 for(auto v:{out.baseband.means,out.baseband.parameters,out.baseband.rho,out.baseband.filters,out.baseband.rawPair})regions.push_back(whole(v));
 for(auto v:{out.photo.lmsr,out.photo.adaptationPair,out.photo.jnd,out.photo.columns,out.photo.means,out.photo.centered,out.photo.responsePair})regions.push_back(whole(v));
 regions.push_back(whole(out.csf.logAdaptation));
 for(uint32_t k=0;k<out.pyramid.size();++k){for(auto v:{out.csf.table[k],out.csf.logAdaptationBand[k],out.csf.sensitivity[k],out.csf.noise[k]})regions.push_back(whole(v));}
 for(auto b:out.pyramid)regions.push_back(whole(b.pair));
 for(uint32_t k=0;k<out.pyramid.size();++k){for(auto v:{out.mask.mutual[k],out.mask.orientationSum[k],out.mask.details[k]})regions.push_back(whole(v));}
 for(auto v:{out.downstream.qualityContributions,out.downstream.qualityScores,out.downstream.signedReconstruction,out.downstream.maps,out.downstream.poolingStats,out.downstream.finalScalars})regions.push_back(whole(v));
 t.finish(regions,argv[17]);
 }
 std::cout<<"DISPLAY_RESIDENT=1\nAUTO_SURROUND="<<automatic<<"\nAUTO_PYRAMID_LEVELS="<<levels<<"\nFULL_RESIDENT=1\n";
 std::cout<<"OPTICS_RESIDENT=1\nBASEBAND_RESIDENT=1\nBASEBAND_FFT_GPU=1\nMETRIC_FFT_GPU="<<mtf<<"\n";
 std::cout<<"RESIDENT_API=1\nGPU_SUBMITS=1\nSYNC_VALIDATION="<<(instance.syncValidationEnabled?1:0)<<"\nRECON_PROFILE="<<profile<<"\nDEVICE="<<instance.selectedDevice<<"\nVALIDATION_ERRORS="<<instance.validationErrorCount()<<"\nVALIDATION_WARNINGS="<<instance.validationWarningCount()<<"\n";
 return instance.validationErrorCount()||instance.validationWarningCount()?2:0;
}catch(const std::exception&e){std::cerr<<e.what()<<"\n";return 1;}}
