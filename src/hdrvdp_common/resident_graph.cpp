#include <IQM/hdrvdp_common/resident_graph.h>
#include <IQM/hdrvdp_common/dispatch_linear_2d.h>
#include <algorithm>
#include <cstring>
#include <fstream>
#include <limits>
#include <stdexcept>
#include <utility>

namespace IQM::HDRVDP {
namespace {
void check(VkResult r,const char* op){if(r!=VK_SUCCESS)throw std::runtime_error(std::string(op)+": "+std::to_string(int(r)));}
struct Allocation {
    VkDevice d;
    VkBuffer b{};
    VkDeviceMemory m{};
    VkDeviceSize bytes;
    Allocation(VkDevice dev,VkPhysicalDevice phys,VkDeviceSize size,bool local):d(dev),bytes(size){
        try {
            if(!size)throw std::invalid_argument("zero buffer");
            VkBufferCreateInfo c{VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO};
            c.size=size;c.usage=VK_BUFFER_USAGE_STORAGE_BUFFER_BIT|VK_BUFFER_USAGE_TRANSFER_SRC_BIT|VK_BUFFER_USAGE_TRANSFER_DST_BIT;c.sharingMode=VK_SHARING_MODE_EXCLUSIVE;
            check(vkCreateBuffer(d,&c,nullptr,&b),"vkCreateBuffer");
            VkMemoryRequirements r{};vkGetBufferMemoryRequirements(d,b,&r);
            VkPhysicalDeviceMemoryProperties p{};vkGetPhysicalDeviceMemoryProperties(phys,&p);
            VkMemoryPropertyFlags flags=local?VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT:(VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT|VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);
            uint32_t i=0;
            for(;i<p.memoryTypeCount;++i)if((r.memoryTypeBits&(1u<<i))&&(p.memoryTypes[i].propertyFlags&flags)==flags)break;
            if(i==p.memoryTypeCount)throw std::runtime_error("memory type unavailable");
            VkMemoryAllocateInfo a{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};a.allocationSize=r.size;a.memoryTypeIndex=i;
            check(vkAllocateMemory(d,&a,nullptr,&m),"vkAllocateMemory");
            check(vkBindBufferMemory(d,b,m,0),"vkBindBufferMemory");
        } catch(...) { release();throw; }
    }
    void release() noexcept {if(b)vkDestroyBuffer(d,b,nullptr);if(m)vkFreeMemory(d,m,nullptr);}
    ~Allocation(){release();}
    BufferView view() const{return {b,bytes};}
    void write(std::span<const char> src){void* p=nullptr;check(vkMapMemory(d,m,0,bytes,0,&p),"vkMapMemory");std::memcpy(p,src.data(),src.size());vkUnmapMemory(d,m);}
};
void barrier(VkCommandBuffer c,VkPipelineStageFlags a,VkPipelineStageFlags b,VkAccessFlags x,VkAccessFlags y){
    VkMemoryBarrier m{VK_STRUCTURE_TYPE_MEMORY_BARRIER};m.srcAccessMask=x;m.dstAccessMask=y;
    vkCmdPipelineBarrier(c,a,b,0,1,&m,0,nullptr,0,nullptr);
}
struct Pipeline {
    VkDevice d;
    VkDescriptorSetLayout sl{};
    VkPipelineLayout pl{};
    VkPipeline pipe{};
    VkDescriptorPool pool{};
    VkDescriptorSet set{};
    Pipeline(VkDevice dev,const std::filesystem::path& path,std::span<const BufferView> buffers):d(dev){
        VkShaderModule module{};
        try{
            std::ifstream in(path,std::ios::binary|std::ios::ate);
            if(!in)throw std::runtime_error("SPIR-V missing: "+path.string());
            auto len=in.tellg();if(len<=0||static_cast<std::streamoff>(len)%4)throw std::runtime_error("invalid SPIR-V size");
            std::vector<uint32_t> code(static_cast<size_t>(len)/4);
            in.seekg(0);if(!in.read(reinterpret_cast<char*>(code.data()),len))throw std::runtime_error("SPIR-V read");
            VkShaderModuleCreateInfo sm{VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO};sm.codeSize=code.size()*4;sm.pCode=code.data();
            check(vkCreateShaderModule(d,&sm,nullptr,&module),"vkCreateShaderModule");
            std::vector<VkDescriptorSetLayoutBinding> bindings;
            for(uint32_t i=0;i<buffers.size();++i)bindings.push_back({i,VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,1,VK_SHADER_STAGE_COMPUTE_BIT,nullptr});
            VkDescriptorSetLayoutCreateInfo sc{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO};sc.bindingCount=uint32_t(bindings.size());sc.pBindings=bindings.data();
            check(vkCreateDescriptorSetLayout(d,&sc,nullptr,&sl),"vkCreateDescriptorSetLayout");
            VkPushConstantRange range{VK_SHADER_STAGE_COMPUTE_BIT,0,16};
            VkPipelineLayoutCreateInfo lc{VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO};lc.setLayoutCount=1;lc.pSetLayouts=&sl;lc.pushConstantRangeCount=1;lc.pPushConstantRanges=&range;
            check(vkCreatePipelineLayout(d,&lc,nullptr,&pl),"vkCreatePipelineLayout");
            VkComputePipelineCreateInfo pc{VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO};pc.layout=pl;pc.stage.sType=VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO;pc.stage.stage=VK_SHADER_STAGE_COMPUTE_BIT;pc.stage.module=module;pc.stage.pName="main";
            check(vkCreateComputePipelines(d,VK_NULL_HANDLE,1,&pc,nullptr,&pipe),"vkCreateComputePipelines");
            vkDestroyShaderModule(d,module,nullptr);module=VK_NULL_HANDLE;
            VkDescriptorPoolSize ps{VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,uint32_t(buffers.size())};
            VkDescriptorPoolCreateInfo dc{VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO};dc.maxSets=1;dc.poolSizeCount=1;dc.pPoolSizes=&ps;
            check(vkCreateDescriptorPool(d,&dc,nullptr,&pool),"vkCreateDescriptorPool");
            VkDescriptorSetAllocateInfo da{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO};da.descriptorPool=pool;da.descriptorSetCount=1;da.pSetLayouts=&sl;
            check(vkAllocateDescriptorSets(d,&da,&set),"vkAllocateDescriptorSets");
            for(uint32_t i=0;i<buffers.size();++i){
                VkDescriptorBufferInfo bi{buffers[i].buffer,0,buffers[i].bytes};
                VkWriteDescriptorSet wr{VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET};wr.dstSet=set;wr.dstBinding=i;wr.descriptorCount=1;wr.descriptorType=VK_DESCRIPTOR_TYPE_STORAGE_BUFFER;wr.pBufferInfo=&bi;vkUpdateDescriptorSets(d,1,&wr,0,nullptr);
            }
        }catch(...){if(module)vkDestroyShaderModule(d,module,nullptr);release();throw;}
    }
    void release() noexcept{if(pipe)vkDestroyPipeline(d,pipe,nullptr);if(pool)vkDestroyDescriptorPool(d,pool,nullptr);if(pl)vkDestroyPipelineLayout(d,pl,nullptr);if(sl)vkDestroyDescriptorSetLayout(d,sl,nullptr);}
    ~Pipeline(){release();}
    void run(VkCommandBuffer cmd,uint32_t groups,const Push4& push){
        vkCmdBindPipeline(cmd,VK_PIPELINE_BIND_POINT_COMPUTE,pipe);vkCmdBindDescriptorSets(cmd,VK_PIPELINE_BIND_POINT_COMPUTE,pl,0,1,&set,0,nullptr);
        vkCmdPushConstants(cmd,pl,VK_SHADER_STAGE_COMPUTE_BIT,0,16,push.data());dispatchLinear2D(cmd,groups);
    }
};
void require(BufferView v,VkDeviceSize bytes){if(!v.buffer||v.bytes!=bytes)throw std::invalid_argument("resident buffer size mismatch");}
uint32_t pixels(uint32_t w,uint32_t h){uint64_t n=uint64_t(w)*h;if(!n||n>0x0fffffffu)throw std::invalid_argument("unsupported image geometry");return uint32_t(n);}
uint32_t groups(uint32_t n){return (n+255)/256;}
BufferRegion whole(BufferView v){return {v,0,v.bytes};}
void run(ResidentGraph& g,const char* shader,std::initializer_list<BufferView> buffers,uint32_t n,const Push4& p){g.dispatch(shader,{buffers.begin(),buffers.size()},n,p);}
} // namespace

struct ResidentGraph::Impl{
    VkPhysicalDevice phys; VkDevice d; VkCommandBuffer cmd;std::filesystem::path sp;
    VkPhysicalDeviceProperties props{};
    std::vector<std::unique_ptr<Allocation>> buffers,uploads;
    std::vector<std::unique_ptr<Pipeline>> stages;
    Impl(VkPhysicalDevice p,VkDevice dev,VkCommandBuffer c,std::filesystem::path dir):phys(p),d(dev),cmd(c),sp(std::move(dir)){
        if(!p||!dev||!c)throw std::invalid_argument("null Vulkan context");
        vkGetPhysicalDeviceProperties(p,&props);
    }
};
ResidentGraph::ResidentGraph(VkPhysicalDevice p,VkDevice d,VkCommandBuffer c,std::filesystem::path dir):impl_(std::make_unique<Impl>(p,d,c,std::move(dir))){}
ResidentGraph::~ResidentGraph()=default;
BufferView ResidentGraph::allocate(VkDeviceSize bytes){
    if(!bytes||bytes>impl_->props.limits.maxStorageBufferRange)throw std::invalid_argument("buffer exceeds maxStorageBufferRange");
    impl_->buffers.push_back(std::make_unique<Allocation>(impl_->d,impl_->phys,bytes,true));return impl_->buffers.back()->view();
}
BufferView ResidentGraph::upload(std::span<const char> bytes){
    auto b=allocate(bytes.size());
    impl_->uploads.push_back(std::make_unique<Allocation>(impl_->d,impl_->phys,bytes.size(),false));
    auto& u=*impl_->uploads.back();u.write(bytes);
    barrier(impl_->cmd,VK_PIPELINE_STAGE_HOST_BIT,VK_PIPELINE_STAGE_TRANSFER_BIT,VK_ACCESS_HOST_WRITE_BIT,VK_ACCESS_TRANSFER_READ_BIT);
    copy(whole(u.view()),b,0);return b;
}
void ResidentGraph::transferToCompute(){barrier(impl_->cmd,VK_PIPELINE_STAGE_TRANSFER_BIT,VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT,VK_ACCESS_TRANSFER_WRITE_BIT,VK_ACCESS_SHADER_READ_BIT|VK_ACCESS_SHADER_WRITE_BIT);}
void ResidentGraph::computeToTransfer(){barrier(impl_->cmd,VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT|VK_PIPELINE_STAGE_TRANSFER_BIT,VK_PIPELINE_STAGE_TRANSFER_BIT,VK_ACCESS_SHADER_WRITE_BIT|VK_ACCESS_TRANSFER_WRITE_BIT,VK_ACCESS_TRANSFER_READ_BIT|VK_ACCESS_TRANSFER_WRITE_BIT);}
void ResidentGraph::computeBarrier(){barrier(impl_->cmd,VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT,VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT,VK_ACCESS_SHADER_WRITE_BIT,VK_ACCESS_SHADER_READ_BIT|VK_ACCESS_SHADER_WRITE_BIT);}
void ResidentGraph::dispatch(const std::string& shader,std::span<const BufferView> buffers,uint32_t count,const Push4& push){
    if(!count||buffers.empty())throw std::invalid_argument("empty dispatch");
    for(auto b:buffers)if(!b.buffer||!b.bytes||b.bytes>impl_->props.limits.maxStorageBufferRange)throw std::invalid_argument("invalid descriptor");
    impl_->stages.push_back(std::make_unique<Pipeline>(impl_->d,impl_->sp/(shader+".spv"),buffers));
    impl_->stages.back()->run(impl_->cmd,count,push);computeBarrier();
}
void ResidentGraph::copy(BufferRegion a,BufferView b,VkDeviceSize offset){
    if(!a.view.buffer||!b.buffer||!a.bytes||a.offset>a.view.bytes||a.bytes>a.view.bytes-a.offset||offset>b.bytes||a.bytes>b.bytes-offset)throw std::invalid_argument("copy region");
    VkBufferCopy c{a.offset,offset,a.bytes};vkCmdCopyBuffer(impl_->cmd,a.view.buffer,b.buffer,1,&c);
}

HDR1DownstreamOutput recordHDR1Downstream(ResidentGraph& g,const HDR1DownstreamInput& in){
    const auto n=in.pixels,c=in.bands;
    if(!n||n>0x0fffffffu||!c||c>31||uint64_t(n)*c>0x7fffffffu)throw std::invalid_argument("HDR1 geometry");
    require(in.contrastThreshold,8ull*n*c);require(in.slope,4);require(in.rawPair,8ull*n);
    auto det=g.allocate(4ull*n*(c+1));auto packed=g.allocate(12ull*n);auto output=g.allocate(4ull*n);
    g.transferToCompute();g.computeBarrier();
    const auto k=groups(n);
    run(g,"detection",{in.contrastThreshold,in.slope,det},k,{n,c,k,0});
    run(g,"pack_final",{in.rawPair,det,packed},k,{n,c,k,0});
    run(g,"abs_fix",{packed,output},k,{n,in.absoluteFix?1u:0u,k,0});
    return {{det,4ull*n*c,4ull*n},output};
}

HDR2DownstreamOutput recordHDR2Downstream(ResidentGraph& g,const HDR2DownstreamInput& in){
    const uint32_t w=in.width,h=in.height,c=in.channels,n=pixels(w,h),ng=groups(n);
    if(c!=1&&c!=3)throw std::invalid_argument("HDR2 channels");
    require(in.imagePair,16ull*n*c);
    if(in.bands.size()<2||in.bands.size()>66||(in.bands.size()-2)%4)throw std::invalid_argument("HDR2 band count");
    const auto count=uint32_t(in.bands.size()),ht=(count-2)/4;
    uint32_t bw=w,bh=h;
    auto verify=[&](uint32_t i,uint32_t x,uint32_t y){
        const auto& b=in.bands[i];if(b.width!=x||b.height!=y)throw std::invalid_argument("HDR2 pyramid geometry");
        require(b.difference,8ull*pixels(x,y));require(b.parameters,23*8);
    };
    verify(0,w,h);
    for(uint32_t l=0;l<ht;++l){if(bw<17||bh<17)throw std::invalid_argument("HDR2 pyramid height");for(uint32_t o=0;o<4;++o)verify(1+4*l+o,bw,bh);bw=(bw+1)/2;bh=(bh+1)/2;}
    verify(count-1,bw,bh);
    const uint32_t ks[]={15,9,17,9,9,9,9};
    for(size_t k=0;k<7;++k)require(in.filters[k],8ull*ks[k]*ks[k]);
    if(in.profile!=ReconstructionProfile::LegacyOctave&&in.profile!=ReconstructionProfile::CorrectedOctave)throw std::invalid_argument("HDR2 profile");
    const bool legacy=in.profile==ReconstructionProfile::LegacyOctave;
    const uint32_t pool=in.spatialPooling?1u:0u;
    struct Scratch {BufferView out,detection;};
    std::vector<Scratch> bands(count);
    auto fullMask=g.allocate(8ull*n);
    auto dummy=g.allocate(8),contributions=g.allocate(24ull*count),qscore=g.allocate(8ull*(count+1));
    g.transferToCompute();g.computeBarrier();
    run(g,"diff_mask",{in.imagePair,fullMask},ng,{n,c,0,0});
    for(uint32_t i=0;i<count;++i){
        auto& b=in.bands[i];auto& s=bands[i];
        const uint32_t bn=pixels(b.width,b.height),mid=pixels(b.width,h),k=groups(bn);
        auto xmask=g.allocate(8ull*mid),mask=g.allocate(8ull*bn),packed=g.allocate(16ull*bn),partial=g.allocate(8ull*k);
        s.out=g.allocate(8ull*(2ull*bn+3));s.detection=g.allocate(8ull*bn);
        run(g,"quality_resize_axis",{fullMask,xmask},groups(mid),{w,h,b.width,h});
        run(g,"quality_resize_axis",{xmask,mask},k,{b.width,h,b.width,b.height});
        run(g,"quality_pack",{b.difference,mask,packed},k,{bn,0,k,0});
        run(g,"detection_quality",{packed,b.parameters,s.out,partial},k,{bn,0,k,0});
        run(g,"quality_reduce",{partial,b.parameters,s.out},1,{bn,0,k,0});
        run(g,"extract_detection",{s.out,s.detection},k,{bn,0,k,0});
    }
    g.computeToTransfer();
    for(uint32_t i=0;i<count;++i)g.copy({bands[i].out,16ull*in.bands[i].width*in.bands[i].height,24},contributions,24ull*i);
    g.transferToCompute();
    run(g,"quality_accumulate",{contributions,qscore},1,{count,0,0,0});
    auto conv=[&](BufferView band,uint32_t ow,uint32_t oh,int filter,uint32_t step,BufferView base){
        auto dst=g.allocate(8ull*pixels(ow,oh));
        run(g,"sp3_upconv",{band,in.filters[filter],base.buffer?base:dummy,dst},groups(pixels(ow,oh)),{ow,oh,ks[filter],step|(base.buffer?256u:0u)});
        return dst;
    };
    BufferView res=bands.back().detection;
    for(int l=int(ht)-1;l>=0;--l){
        const auto& b=in.bands[1+4*l];res=conv(res,b.width,b.height,2,2,{});
        if(!legacy)for(int o=0;o<4;++o)res=conv(bands[1+4*l+o].detection,b.width,b.height,3+o,1,res);
    }
    res=conv(res,w,h,1,1,{});if(!legacy)res=conv(bands[0].detection,w,h,0,1,res);
    auto absMap=g.allocate(8ull*n),partial=g.allocate(16ull*ng),stats=g.allocate(24);
    auto ordered=g.allocate(8ull*n),maps=g.allocate(16ull*n),maxPartial=g.allocate(16ull*ng),scalars=g.allocate(16);
    const Push4 pm{n,pool,ng,0};
    run(g,"pool_prepare",{res,absMap,partial},ng,pm);
    run(g,"pool_reduce",{partial,stats},1,pm);
    run(g,"pool_ordered_layout",{absMap,ordered},ng,{w,h,n,0});
    constexpr uint32_t chunk=65536;
    for(uint32_t offset=0;offset<n;){uint32_t size=std::min(chunk,n-offset);run(g,"pool_ordered_sum",{ordered,stats},1,{n,offset,size,pool});offset+=size;}
    run(g,"final_maps",{absMap,stats,maps,maxPartial},ng,pm);
    run(g,"map_reduce",{maxPartial,scalars},1,pm);
    return {contributions,qscore,res,maps,stats,scalars};
}
} // namespace IQM::HDRVDP
