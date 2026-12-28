#include <IQM/hdrvdp_common/resident_masking.h>
#include <algorithm>
#include <stdexcept>
namespace IQM::HDRVDP {
namespace {
uint32_t count(uint32_t w,uint32_t h){
    if(!w||!h||uint64_t(w)*h>0x0fffffffu)throw std::invalid_argument("mask geometry");
    return w*h;
}
uint32_t groups(uint32_t n){return (n+255)/256;}
void require(BufferView v,VkDeviceSize bytes){if(!v.buffer||v.bytes!=bytes)throw std::invalid_argument("mask input size");}
void run(ResidentGraph& g,const char* s,std::initializer_list<BufferView> v,uint32_t n,Push4 p){g.dispatch(s,{v.begin(),v.size()},groups(n),p);}
}
HDR2MaskOutput recordHDR2Masking(ResidentGraph& g,const HDR2MaskInput& in){
    const auto c=uint32_t(in.bands.size());
    if(c<2||c>66||(c-2)%4)throw std::invalid_argument("mask pyramid");
    require(in.constants,40);
    std::vector<uint32_t> starts{0},sizes{1};
    uint32_t w=in.width,h=in.height;
    auto verify=[&](uint32_t k){
        const auto& b=in.bands[k];const uint32_t n=count(w,h);
        if(b.width!=w||b.height!=h)throw std::invalid_argument("mask band geometry");
        require(b.pair,16ull*n);require(b.noise,8ull*n);require(b.parameters,184);
    };
    verify(0);
    for(uint32_t l=0;l<(c-2)/4;++l){
        if(w<17||h<17)throw std::invalid_argument("mask pyramid height");
        starts.push_back(1+4*l);sizes.push_back(4);
        for(uint32_t o=0;o<4;++o)verify(1+4*l+o);
        w=(w+1)/2;h=(h+1)/2;
    }
    starts.push_back(c-1);sizes.push_back(1);verify(c-1);
    HDR2MaskOutput out;out.mutual.resize(c);out.orientationSum.resize(c);out.details.resize(c);out.downstream.resize(c);
    g.transferToCompute();g.computeBarrier();
    for(uint32_t k=0;k<c;++k){
        const auto& b=in.bands[k];auto n=count(b.width,b.height);
        out.mutual[k]=g.allocate(8ull*n);
        run(g,"masking_mutual_full",{b.pair,out.mutual[k]},n,{b.width,b.height,0,0});
    }
    auto resize=[&](uint32_t src,uint32_t dst){
        const auto& a=in.bands[src];const auto& b=in.bands[dst];
        if(a.width==b.width&&a.height==b.height)return out.mutual[src];
        auto mid=g.allocate(8ull*count(b.width,a.height));auto r=g.allocate(8ull*count(b.width,b.height));
        run(g,"quality_resize_axis",{out.mutual[src],mid},count(b.width,a.height),{a.width,a.height,b.width,a.height});
        run(g,"quality_resize_axis",{mid,r},count(b.width,b.height),{b.width,a.height,b.width,b.height});
        return r;
    };
    for(uint32_t band=0;band<starts.size();++band){
        const uint32_t start=starts[band],num=sizes[band];
        const auto& b0=in.bands[start];const uint32_t n=count(b0.width,b0.height);
        BufferView sum=out.mutual[start];
        if(num==4){
            sum=g.allocate(8ull*n);
            run(g,"masking_orientation_full",{out.mutual[start],out.mutual[start+1],out.mutual[start+2],out.mutual[start+3],sum},n,{n,0,0,0});
        }
        for(uint32_t o=0;o<num;++o){
            const auto idx=start+o;const auto& b=in.bands[idx];
            out.orientationSum[idx]=sum;
            const bool prev=band>0,next=band+2<starts.size(),base=band+1==starts.size();
            auto prevBuf=prev?resize(starts[band-1]+std::min(o,sizes[band-1]-1),idx):out.mutual[idx];
            auto nextBuf=next?resize(starts[band+1]+std::min(o,sizes[band+1]-1),idx):out.mutual[idx];
            out.details[idx]=g.allocate(40ull*n);
            auto d=g.allocate(8ull*n);
            uint32_t flags=(prev?1u:0u)|(next?2u:0u)|(base?4u:0u)|(in.enabled?8u:0u);
            run(g,"masking_apply_full",{b.pair,out.mutual[idx],sum,prevBuf,nextBuf,b.noise,in.constants,out.details[idx]},n,{n,band,flags,0});
            run(g,"masking_extract_full",{out.details[idx],d},n,{n,0,0,0});
            out.downstream[idx]={b.width,b.height,d,b.parameters};
        }
    }
    return out;
}
}
