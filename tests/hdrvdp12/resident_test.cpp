#include <IQM/hdrvdp_common/resident_graph.h>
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
void hdr1(Harness& t,char**argv){
 uint32_t n=std::stoul(argv[2]),c=std::stoul(argv[3]),enabled=std::stoul(argv[4]);
 if(!n||!c||c>31||enabled>1)throw std::runtime_error("shape");
 HDR1DownstreamInput in{n,c,enabled!=0,t.inputFile(argv[6],8ull*n*c),t.inputFile(argv[7],4),t.inputFile(argv[8],8ull*n)};
 auto out=recordHDR1Downstream(t.graph,in);
 t.finish({out.probabilityBeforeFix,whole(out.finalMap)},argv[9]);
}
void hdr2(Harness& t,char**argv){
 HDR2DownstreamInput in;
 in.width=std::stoul(argv[2]);in.height=std::stoul(argv[3]);in.channels=std::stoul(argv[4]);
 std::string profile=argv[12],assets=argv[9];uint32_t pooling=std::stoul(argv[13]);
 if((profile!="legacy"&&profile!="corrected")||pooling>1)throw std::runtime_error("profile");
 in.profile=profile=="legacy"?ReconstructionProfile::LegacyOctave:ReconstructionProfile::CorrectedOctave;
 in.spatialPooling=pooling!=0;
 std::ifstream shape(argv[5]);uint32_t count=0;if(!(shape>>count)||count<2||count>66||(count-2)%4)throw std::runtime_error("band count");
 in.bands.resize(count);size_t dBytes=0;
 for(auto&b:in.bands){if(!(shape>>b.width>>b.height)||!b.width||!b.height||b.width>in.width||b.height>in.height)throw std::runtime_error("band shape");dBytes+=8ull*b.width*b.height;}
 std::vector<char>D(dBytes),params(23ull*8*count);load(argv[7],D);load(argv[8],params);
 in.imagePair=t.inputFile(argv[6],16ull*in.width*in.height*in.channels);
 size_t off=0;
 for(uint32_t k=0;k<count;k++){auto& b=in.bands[k];size_t bytes=8ull*b.width*b.height;b.difference=t.input(D.data()+off,bytes);off+=bytes;b.parameters=t.input(params.data()+23ull*8*k,23*8);}
 const char* names[]={"hi0","lo0","lo","b0","b1","b2","b3"};uint32_t ks[]={15,9,17,9,9,9,9};
 for(int k=0;k<7;++k)in.filters[k]=t.inputFile(assets+"/"+names[k]+".bin",8ull*ks[k]*ks[k]);
 auto out=recordHDR2Downstream(t.graph,in);
 t.finish({whole(out.qualityContributions),whole(out.qualityScores),whole(out.signedReconstruction),whole(out.maps),whole(out.poolingStats),whole(out.finalScalars)},argv[11]);
 std::cout<<"RECON_PROFILE="<<profile<<"\n";
}
int main(int argc,char**argv){try{
 if(argc<2)throw std::runtime_error("mode");
 std::string mode=argv[1];
 if((mode=="hdr1"&&argc!=10)||(mode=="hdr2"&&argc!=14)||(mode!="hdr1"&&mode!="hdr2"))throw std::runtime_error("invalid arguments");
#if IQM_HDRVDP12_METRIC == 1
 if(mode!="hdr1")throw std::runtime_error("wrong worktree target");
#elif IQM_HDRVDP12_METRIC == 2
 if(mode!="hdr2")throw std::runtime_error("wrong worktree target");
#else
#error IQM_HDRVDP12_METRIC must be 1 or 2
#endif
 VulkanInstance instance(true,"NVIDIA",true);
 if(static_cast<VkDebugUtilsMessengerEXT>(*instance.debugMessenger)==VK_NULL_HANDLE||!instance.syncValidationEnabled)throw std::runtime_error("validation/synchronization validation unavailable");
 VkDevice d=static_cast<VkDevice>(**instance.device());VkPhysicalDevice phys=static_cast<VkPhysicalDevice>(**instance.physicalDevice());
 VkQueue q=static_cast<VkQueue>(**instance.queue());VkCommandBuffer cmd=static_cast<VkCommandBuffer>(**instance.cmdBuf());
 {Harness t(d,phys,q,cmd,mode=="hdr1"?argv[5]:argv[10]);if(mode=="hdr1")hdr1(t,argv);else hdr2(t,argv);}
 std::cout<<"RESIDENT_API=1\nGPU_SUBMITS=1\nSYNC_VALIDATION="<<(instance.syncValidationEnabled?1:0)<<"\nDEVICE="<<instance.selectedDevice<<"\nVALIDATION_ERRORS="<<instance.validationErrorCount()<<"\nVALIDATION_WARNINGS="<<instance.validationWarningCount()<<"\n";
 return instance.validationErrorCount()||instance.validationWarningCount()?2:0;
}catch(const std::exception&e){std::cerr<<e.what()<<"\n";return 1;}}
