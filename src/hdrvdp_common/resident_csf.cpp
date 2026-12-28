#include <IQM/hdrvdp_common/resident_csf.h>
#include <stdexcept>
namespace IQM::HDRVDP {
namespace {
uint32_t count(uint32_t w,uint32_t h){
    if(!w||!h||uint64_t(w)*h>0x0fffffffu)throw std::invalid_argument("CSF geometry");
    return w*h;
}
void require(BufferView v,VkDeviceSize bytes){if(!v.buffer||v.bytes!=bytes)throw std::invalid_argument("CSF buffer size");}
void run(ResidentGraph& g,const char* s,std::initializer_list<BufferView> v,uint32_t n,Push4 p){g.dispatch(s,{v.begin(),v.size()},(n+255)/256,p);}
}
HDR2CSFOutput recordHDR2CSF(ResidentGraph& g,const HDR2CSFInput& in){
    const auto n=count(in.width,in.height),K=uint32_t(in.bands.size());
    if(K<2||K>66||(K-2)%4||in.parameters.size()!=K)throw std::invalid_argument("CSF pyramid");
    require(in.adaptationPair,16ull*n);require(in.modelTable,8ull*(30+256));
    for(auto p:in.parameters)require(p,184);
    HDR2CSFOutput out;out.logAdaptation=g.allocate(8ull*n);
    out.table.resize(K);out.logAdaptationBand.resize(K);out.sensitivity.resize(K);out.noise.resize(K);
    g.transferToCompute();g.computeBarrier();
    run(g,"csf_log_adaptation",{in.adaptationPair,in.modelTable,out.logAdaptation},n,{n,0,0,0});
    uint32_t idx=0;
    for(uint32_t b=0;b<(K-2)/4+2;++b){
        auto shape=in.bands.at(idx);uint32_t bw=shape.width,bh=shape.height,bn=count(bw,bh);
        uint32_t num=(idx==0||idx==K-1)?1u:4u;
        auto tab=g.allocate(256*8);
        run(g,"csf_lut_resident",{in.modelTable,in.parameters[idx],tab},256,{256,0,0,0});
        BufferView resized=out.logAdaptation;
        if(bw!=in.width||bh!=in.height){
            auto mid=g.allocate(8ull*count(bw,in.height));resized=g.allocate(8ull*bn);
            run(g,"quality_resize_axis",{out.logAdaptation,mid},count(bw,in.height),{in.width,in.height,bw,in.height});
            run(g,"quality_resize_axis",{mid,resized},bn,{bw,in.height,bw,bh});
        }
        auto logband=g.allocate(8ull*bn),sensitivity=g.allocate(8ull*bn),noise=g.allocate(8ull*bn);
        run(g,"csf_interpolate_resident",{resized,in.modelTable,tab,logband,sensitivity,noise},bn,{bn,idx==K-1?1u:0u,0,0});
        for(uint32_t o=0;o<num;++o){
            const auto k=idx+o;
            if(k>=K||in.bands[k].width!=bw||in.bands[k].height!=bh)throw std::invalid_argument("CSF orientation geometry");
            out.table[k]=tab;out.logAdaptationBand[k]=logband;out.sensitivity[k]=sensitivity;out.noise[k]=noise;
        }
        idx+=num;
    }
    if(idx!=K)throw std::invalid_argument("CSF bands");
    return out;
}
}
