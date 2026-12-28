#include <IQM/hdrvdp_common/resident_baseband.h>
#include <IQM/hdrvdp_common/resident_fft2d.h>
#include <algorithm>
#include <stdexcept>
namespace IQM::HDRVDP {
namespace {
uint32_t count(uint32_t w,uint32_t h){if(!w||!h||uint64_t(w)*h>0x01ffffffu)throw std::invalid_argument("baseband geometry");return w*h;}
void req(BufferView v,VkDeviceSize b){if(!v.buffer||v.bytes!=b)throw std::invalid_argument("baseband buffer size");}
void run(ResidentGraph& g,const char* s,std::initializer_list<BufferView> v,uint32_t n,const Push4& p){g.dispatch(s,{v.begin(),v.size()},(n+255)/256,p);}
void one(ResidentGraph& g,const char* s,std::initializer_list<BufferView> v,const Push4& p){g.dispatch(s,{v.begin(),v.size()},1,p);}
}
HDR2BasebandOutput recordHDR2Baseband(ResidentGraph& g,VkPhysicalDevice phys,VkDevice d,VkQueue q,VkCommandPool cp,VkFence fence,VkCommandBuffer cmd,const HDR2BasebandInput& in){
 const uint32_t n=count(in.width,in.height),w=in.baseband.width,h=in.baseband.height,m=count(w,h),plane=4*m;
 if(w>in.width||h>in.height)throw std::invalid_argument("baseband shape");
 req(in.adaptationPair,16ull*n);req(in.baseband.pair,16ull*m);req(in.modelTable,8ull*286);req(in.bandParameters,184);
 HDR2BasebandOutput out;
 out.rawPair=in.baseband.pair;out.means=g.allocate(24);out.parameters=g.allocate(64);out.rho=g.allocate(8ull*plane);out.filters=g.allocate(16ull*plane);out.filteredPair=g.allocate(16ull*m);
 uint32_t na=(n+255)/256,nb=(m+255)/256;
 auto partial=g.allocate(8ull*(2*na+nb));
 g.transferToCompute();g.computeBarrier();
 run(g,"baseband_means_partial",{in.adaptationPair,in.baseband.pair,partial},std::max(na,nb),{in.width,in.height,w,h});
 one(g,"baseband_means_final",{partial,out.means},{n,m,na,nb});
 one(g,"baseband_parameters",{out.means,in.modelTable,out.parameters},{0,0,0,0});
 run(g,"baseband_csf_filter",{out.parameters,in.bandParameters,out.rho,out.filters},plane,{2*w,2*h,0,0});
 auto spectrum=g.allocate(32ull*plane);
 auto plan=std::make_shared<ResidentFFT2D>(phys,d,q,cp,fence,spectrum.buffer,2*w,2*h,FFTPrecision::Float64,2);
 out.fftLifetime=plan;
 run(g,"baseband_pad_pair",{in.baseband.pair,out.means,spectrum},2*plane,{w,h,0,0});
 plan->forward(cmd);g.computeBarrier();
 run(g,"baseband_multiply_pair",{spectrum,out.filters},2*plane,{plane,0,0,0});
 plan->inverse(cmd);g.computeBarrier();
 run(g,"baseband_crop_pair",{spectrum,out.filteredPair},2*m,{w,h,0,0});
 return out;
}
}
