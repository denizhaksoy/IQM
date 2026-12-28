#include <IQM/hdrvdp_common/resident_optics.h>
#include <IQM/hdrvdp_common/resident_fft2d.h>
#include <stdexcept>
namespace IQM::HDRVDP {
namespace {
void require(BufferView v,VkDeviceSize b){if(!v.buffer||v.bytes!=b)throw std::invalid_argument("optics buffer size");}
void run(ResidentGraph& g,const char* s,std::initializer_list<BufferView> v,uint32_t n,const Push4& p){g.dispatch(s,{v.begin(),v.size()},(n+255)/256,p);}
}
HDR2OpticsOutput recordHDR2Optics(ResidentGraph& g,VkPhysicalDevice phys,VkDevice d,VkQueue q,VkCommandPool cp,VkFence fence,VkCommandBuffer cmd,const HDR2OpticsInput& in){
 const uint32_t w=in.width,h=in.height,c=in.channels;
 if(!w||!h||uint64_t(w)*h>0x01ffffffu||(c!=1&&c!=3))throw std::invalid_argument("optics geometry");
 uint32_t n=w*h,plane=4*n;
 require(in.imagePair,16ull*n*c);require(in.mtfSettings,72);require(in.surround,8ull*c);
 HDR2OpticsOutput out;out.mtf=g.allocate(8ull*plane);
 g.transferToCompute();g.computeBarrier();
 run(g,"optics_mtf_resident",{in.mtfSettings,out.mtf},plane,{2*w,2*h,in.enabled?1u:0u,0});
 if(!in.enabled){out.rawPair=out.opticalPair=in.imagePair;return out;}
 // Reuse a single two-batch C2C scratch allocation and plan for all channels.
 auto spectrum=g.allocate(32ull*plane);
 auto plan=std::make_shared<ResidentFFT2D>(phys,d,q,cp,fence,spectrum.buffer,2*w,2*h,FFTPrecision::Float64,2);
 out.fftLifetime=plan;
 out.rawPair=g.allocate(16ull*n*c);out.opticalPair=g.allocate(16ull*n*c);
 for(uint32_t ch=0;ch<c;++ch){
  run(g,"optics_pad_pair",{in.imagePair,spectrum,in.surround},2*plane,{w,h,c,ch});
  plan->forward(cmd);g.computeBarrier();
  run(g,"optics_multiply_pair",{spectrum,out.mtf},2*plane,{plane,0,0,0});
  plan->inverse(cmd);g.computeBarrier();
  run(g,"optics_crop_pair",{spectrum,out.rawPair,out.opticalPair},2*n,{w,h,c,ch});
 }
 return out;
}
}
