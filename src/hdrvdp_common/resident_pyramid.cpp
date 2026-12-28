#include <IQM/hdrvdp_common/resident_pyramid.h>
#include <stdexcept>
namespace IQM::HDRVDP {
namespace {
uint32_t count(uint32_t w,uint32_t h){
    if(!w||!h||uint64_t(w)*h>0x0fffffffu)throw std::invalid_argument("pyramid geometry");
    return w*h;
}
void require(BufferView v,VkDeviceSize bytes){if(!v.buffer||v.bytes!=bytes)throw std::invalid_argument("pyramid buffer size");}
}
std::vector<HDR2PyramidBand> recordHDR2Pyramid(ResidentGraph& g,const HDR2PyramidInput& in){
    uint32_t w=in.width,h=in.height;
    if(w<15||h<15||in.levels>16)throw std::invalid_argument("unsupported sp3 geometry");
    // Match maxPyrHt: reference checks floor-halving of the input dimensions.
    uint32_t fw=w,fh=h;
    for(uint32_t l=0;l<in.levels;++l){
        if(fw<17||fh<17)throw std::invalid_argument("pyramid height exceeds reference");
        fw/=2;fh/=2;
    }
    require(in.responsePair,16ull*count(w,h));
    const uint32_t ks[]={15,9,17,9,9,9,9};
    for(uint32_t k=0;k<7;++k)require(in.filters[k],8ull*ks[k]*ks[k]);
    g.transferToCompute();g.computeBarrier();
    auto corr=[&](BufferView src,uint32_t sw,uint32_t sh,uint32_t f,uint32_t step){
        uint32_t ow=(sw+step-1)/step,oh=(sh+step-1)/step,n=count(ow,oh);
        auto dst=g.allocate(16ull*n);std::array<BufferView,3> bindings{src,in.filters[f],dst};
        g.dispatch("sp3_corr_resident",bindings,(n+255)/256,{sw,sh,ks[f],step});
        return HDR2PyramidBand{ow,oh,dst};
    };
    std::vector<HDR2PyramidBand> bands;bands.reserve(4*in.levels+2);
    bands.push_back(corr(in.responsePair,w,h,0,1));
    auto lo=corr(in.responsePair,w,h,1,1);
    for(uint32_t l=0;l<in.levels;++l){
        for(uint32_t f=3;f<7;++f)bands.push_back(corr(lo.pair,lo.width,lo.height,f,1));
        lo=corr(lo.pair,lo.width,lo.height,2,2);
    }
    bands.push_back(lo);return bands;
}
}
