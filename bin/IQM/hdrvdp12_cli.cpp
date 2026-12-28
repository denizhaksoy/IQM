#include "args.h"
#include "vulkan_instance.h"
#include "hdrvdp12_cli.h"
#include <IQM/hdrvdp_common/pfm.h>
#if IQM_HDRVDP12_CLI_METRIC == 1
#include <IQM/hdrvdp_common/hdr1_full.h>
#elif IQM_HDRVDP12_CLI_METRIC == 2
#include <IQM/hdrvdp_common/final_output.h>
#else
#error Missing HDR-VDP metric definition
#endif
#include <algorithm>
#include <fstream>
#include <cstring>
#include <iostream>
#include <iomanip>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>
#include <filesystem>
#include <cmath>
using namespace IQM::HDRVDP;
using namespace IQM::Bin;
namespace {
static void checkResult(VkResult r, const char* operation) {
    if (r != VK_SUCCESS)
        throw std::runtime_error(
            std::string(operation) + ": Vulkan error: " + std::to_string(int(r)));
}

#define check(x) checkResult((x), #x)

struct Buffer {
 VkDevice d; VkBuffer b{}; VkDeviceMemory m{}; size_t n;
 Buffer(VkDevice dev,VkPhysicalDevice phys,size_t bytes,bool local=false):d(dev),n(bytes){try{
  VkBufferCreateInfo c{VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO}; c.size=n;c.usage=VK_BUFFER_USAGE_STORAGE_BUFFER_BIT|VK_BUFFER_USAGE_TRANSFER_SRC_BIT|VK_BUFFER_USAGE_TRANSFER_DST_BIT;c.sharingMode=VK_SHARING_MODE_EXCLUSIVE;check(vkCreateBuffer(d,&c,nullptr,&b));
  VkMemoryRequirements r;vkGetBufferMemoryRequirements(d,b,&r);VkPhysicalDeviceMemoryProperties p;vkGetPhysicalDeviceMemoryProperties(phys,&p);
  uint32_t i=0;for(;i<p.memoryTypeCount;++i)if((r.memoryTypeBits&(1u<<i))&&(p.memoryTypes[i].propertyFlags&(local?1u:6u))==(local?1u:6u))break;
  if(i==p.memoryTypeCount)throw std::runtime_error("No coherent host visible memory");
  VkMemoryAllocateInfo a{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};a.allocationSize=r.size;a.memoryTypeIndex=i;check(vkAllocateMemory(d,&a,nullptr,&m));check(vkBindBufferMemory(d,b,m,0));
 }catch(...){if(b)vkDestroyBuffer(d,b,nullptr);if(m)vkFreeMemory(d,m,nullptr);throw;} }
 ~Buffer(){vkDestroyBuffer(d,b,nullptr);vkFreeMemory(d,m,nullptr);}
 Buffer(const Buffer&)=delete; Buffer& operator=(const Buffer&)=delete;
 void write(const void* x){void* p;check(vkMapMemory(d,m,0,n,0,&p));memcpy(p,x,n);vkUnmapMemory(d,m);}
 void read(void* x){void* p;check(vkMapMemory(d,m,0,n,0,&p));memcpy(x,p,n);vkUnmapMemory(d,m);}
};
void barrier(VkCommandBuffer c,VkPipelineStageFlags a,VkPipelineStageFlags b,VkAccessFlags x,VkAccessFlags y){VkMemoryBarrier m{VK_STRUCTURE_TYPE_MEMORY_BARRIER};m.srcAccessMask=x;m.dstAccessMask=y;vkCmdPipelineBarrier(c,a,b,0,1,&m,0,nullptr,0,nullptr);}

static void load(const std::filesystem::path& path, std::vector<char>& data){
 std::ifstream in(path,std::ios::binary|std::ios::ate);
 if(!in||in.tellg()!=static_cast<std::streamoff>(data.size()))throw std::runtime_error("invalid file length: "+path.string());
 in.seekg(0);if(!in.read(data.data(),static_cast<std::streamsize>(data.size())))throw std::runtime_error("read: "+path.string());
}




BufferRegion whole(BufferView v){return {v,0,v.bytes};}
struct Harness {
 VkDevice d;VkPhysicalDevice phys;VkQueue q;VkCommandBuffer cmd;
 std::vector<std::unique_ptr<Buffer>> owners,staging;
 ResidentGraph graph;
 Harness(VkDevice dev,VkPhysicalDevice p,VkQueue queue,VkCommandBuffer c,const std::filesystem::path& path):d(dev),phys(p),q(queue),cmd(c),graph(p,dev,c,path){
  VkCommandBufferBeginInfo begin{VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO};check(vkBeginCommandBuffer(cmd,&begin));
 }
 BufferView input(const char* x,size_t bytes){
  staging.push_back(std::make_unique<Buffer>(d,phys,bytes));
  auto* u=staging.back().get();u->write(x);
  owners.push_back(std::make_unique<Buffer>(d,phys,bytes,true));auto* b=owners.back().get();
  barrier(cmd,VK_PIPELINE_STAGE_HOST_BIT,VK_PIPELINE_STAGE_TRANSFER_BIT,VK_ACCESS_HOST_WRITE_BIT,VK_ACCESS_TRANSFER_READ_BIT);
  VkBufferCopy cp{0,0,bytes};vkCmdCopyBuffer(cmd,u->b,b->b,1,&cp);return {b->b,bytes};
 }
 BufferView inputFile(const std::filesystem::path& path,size_t bytes){std::vector<char> data(bytes);load(path,data);return input(data.data(),bytes);}
 std::vector<char> finish(std::vector<BufferRegion> regions){
  size_t total=0;for(auto&r:regions)total+=r.bytes;Buffer down(d,phys,total);
  graph.computeToTransfer();
  VkDeviceSize offset=0;
  for(auto&r:regions){graph.copy(r,{down.b,down.n},offset);offset+=r.bytes;}
  barrier(cmd,VK_PIPELINE_STAGE_TRANSFER_BIT,VK_PIPELINE_STAGE_HOST_BIT,VK_ACCESS_TRANSFER_WRITE_BIT,VK_ACCESS_HOST_READ_BIT);
  check(vkEndCommandBuffer(cmd));VkSubmitInfo sub{VK_STRUCTURE_TYPE_SUBMIT_INFO};sub.commandBufferCount=1;sub.pCommandBuffers=&cmd;check(vkQueueSubmit(q,1,&sub,VK_NULL_HANDLE));check(vkQueueWaitIdle(q));
  std::vector<char> output(total);down.read(output.data());return output;
 }
};

template<class T> void checkFinite(const std::vector<char>& raw) {
    if(raw.size()%sizeof(T))throw std::runtime_error("Invalid final layout");
    for(size_t i=0;i<raw.size();i+=sizeof(T)){
        T v;std::memcpy(&v,raw.data()+i,sizeof(v));
        if(!std::isfinite(v))throw std::runtime_error("Non-finite final output");
    }
}
}
int IQM::Bin::run_hdrvdp12_cli(const Args& a) {
    namespace fs=std::filesystem;
    if((IQM_HDRVDP12_CLI_METRIC==1&&a.method!=IQM::Method::HDRVDP1)||(IQM_HDRVDP12_CLI_METRIC==2&&a.method!=IQM::Method::HDRVDP2))throw std::invalid_argument("Requested HDR-VDP metric is not compiled in this worktree");
    const auto value=[&](const std::string& k)->std::string {
        auto i=a.options.find(k);
        if(i==a.options.end()||i->second.empty())throw std::invalid_argument("Missing "+k);
        return i->second;
    };
    for(const auto& [key,v]:a.options)
        if(key!="--hdrvdp12-runtime"&&key!="--hdrvdp12-model"&&key!="--hdrvdp12-device"&&key!="--hdrvdp12-profile")
            throw std::invalid_argument("Unsupported HDRVDP1/2 option: "+key);
    if(!a.outputPath||a.outputPath->empty()||a.colorize||a.hdrvdp3Quality)
        throw std::invalid_argument("HDRVDP1/2 requires --output fresh-file.bin and no colorize/HDRVDP3 options");
    fs::path runtime=value("--hdrvdp12-runtime"),model=value("--hdrvdp12-model"),dest=*a.outputPath;
    if(fs::exists(dest)||!fs::is_directory(runtime)||!fs::is_directory(model))
        throw std::invalid_argument("Output already exists or missing runtime/model directory");
    const auto profile=value("--hdrvdp12-profile");
    const std::string device=a.options.contains("--hdrvdp12-device")?value("--hdrvdp12-device"):"";
    auto test=readPFM(a.inputPath),ref=readPFM(a.refPath);
    const uint32_t w=test.w,h=test.h,c=test.channels;const size_t n=size_t(w)*h;
    if(w>512||h>512)throw std::invalid_argument("Initial HDRVDP1/2 CLI supports at most 512x512");
    if(w!=ref.w||h!=ref.h||c!=ref.channels)throw std::invalid_argument("Image dimensions/channels must match");
#if IQM_HDRVDP12_CLI_METRIC == 1
    if(a.method!=IQM::Method::HDRVDP1||profile!="experimental"||c!=1||w%2||h%2)
        throw std::invalid_argument("HDRVDP1 requires experimental profile, even geometry and Pf luminance");
    for(const auto* im:{&test,&ref})for(float v:im->samples)
        if(v<=0)throw std::invalid_argument("HDRVDP1 requires positive luminance");
#else
    if(a.method!=IQM::Method::HDRVDP2||profile!="corrected")
        throw std::invalid_argument("HDRVDP2 requires corrected profile");
#endif
    VulkanInstance instance(a.enableValidation,device,true);
    if(a.enableValidation&&(static_cast<VkDebugUtilsMessengerEXT>(*instance.debugMessenger)==VK_NULL_HANDLE||!instance.syncValidationEnabled))
        throw std::runtime_error("Validation requested but sync validation unavailable; set IQM_VULKAN_SYNC_VALIDATION=1");
    VkDevice d=static_cast<VkDevice>(**instance.device());VkPhysicalDevice phys=static_cast<VkPhysicalDevice>(**instance.physicalDevice());
    VkQueue q=static_cast<VkQueue>(**instance.queue());VkCommandBuffer cmd=static_cast<VkCommandBuffer>(**instance.cmdBuf());
    VkCommandPool cp=static_cast<VkCommandPool>(**instance.cmdPool());vk::raii::Fence fence(*instance.device(),vk::FenceCreateInfo{});VkFence f=static_cast<VkFence>(*fence);
    std::vector<char> output;
    {
        Harness t(d,phys,q,cmd,runtime);
#if IQM_HDRVDP12_CLI_METRIC == 1
        auto x=t.input(reinterpret_cast<const char*>(test.samples.data()),4*n);
        auto y=t.input(reinterpret_cast<const char*>(ref.samples.data()),4*n);
        auto lut=t.inputFile(model/"hdr1_lut.bin",8192ull*4);
        auto out=recordHDR1Full(t.graph,phys,d,q,cp,f,cmd,w,h,x,y,lut);
        output=t.finish({whole(out.finalMap)});
        checkFinite<float>(output);
        std::cout<<"PROFILE=experimental\nORIGINAL_REFERENCE_PARITY=NOT_ACCEPTED\nCHANNELS=31\n";
#else
        HDR2FullInput in;auto& di=in.display;di.width=w;di.height=h;di.channels=c;
        di.encoding=c==1?HDR2Encoding::Luminance:HDR2Encoding::Generic;
        std::vector<double> pair(2*n*c);
        for(size_t i=0;i<n*c;++i){pair[2*i]=test.samples[i];pair[2*i+1]=ref.samples[i];}
        di.decodedPair=t.input(reinterpret_cast<const char*>(pair.data()),pair.size()*sizeof(double));
        di.explicitSurround=t.inputFile(model/"surround.bin",8ull*c);
        std::vector<char> settings(72);load(model/"mtf_settings.bin",settings);
        std::memcpy(&in.pixelsPerDegree,settings.data(),sizeof(double));
        if(!std::isfinite(in.pixelsPerDegree)||in.pixelsPerDegree<=0)throw std::invalid_argument("Invalid model PPD");
        in.mtfSettings=t.input(settings.data(),settings.size());
        in.spectralMatrix=t.inputFile(model/"spectral.bin",32ull*c);
        in.jndTable=t.inputFile(model/"jnd_model.bin",8192ull*8);
        in.csfModel=t.inputFile(model/"csf_model.bin",286ull*8);
        in.maskConstants=t.inputFile(model/"constants.bin",40);
        std::vector<char> quality(168);load(model/"quality.bin",quality);std::memcpy(in.quality.data(),quality.data(),quality.size());
        const char* names[]={"hi0","lo0","lo","b0","b1","b2","b3"};uint32_t ks[]={15,9,17,9,9,9,9};
        for(int k=0;k<7;++k)in.filters[k]=t.inputFile(runtime/"sp3"/(std::string(names[k])+".bin"),8ull*ks[k]*ks[k]);
        auto out=recordHDR2Final(t.graph,phys,d,q,cp,f,cmd,in);
        output=t.finish(std::vector<BufferRegion>(out.regions.begin(),out.regions.end()));
        checkFinite<double>(output);
        double scores[3];std::memcpy(scores,output.data(),sizeof scores);
        std::cout<<std::setprecision(17)<<"Q="<<scores[0]<<"\nP_det="<<scores[1]<<"\nC_max="<<scores[2]<<"\nPROFILE=corrected\nAUTO_PYRAMID_LEVELS="<<out.levels<<"\n";
#endif
    }
    std::cout<<"FINAL_ONLY=1\nFULL_RESIDENT=1\nGPU_SUBMITS=1\nFINAL_OUTPUT_BYTES="<<output.size()<<"\nDEVICE="<<instance.selectedDevice<<"\nSYNC_VALIDATION="<<(instance.syncValidationEnabled?1:0)<<"\nVALIDATION_ERRORS="<<instance.validationErrorCount()<<"\nVALIDATION_WARNINGS="<<instance.validationWarningCount()<<"\n";
    if(instance.validationErrorCount()||instance.validationWarningCount())return 2;
    std::ofstream out(dest,std::ios::binary);
    if(!out.write(output.data(),std::streamsize(output.size())))throw std::runtime_error("Cannot write final output");
    out.close();if(!out)throw std::runtime_error("Cannot close final output");
    return 0;
}
