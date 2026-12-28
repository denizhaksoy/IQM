#include <IQM/hdrvdp_common/resident_hdrvdp2.h>
#include <algorithm>
#include <cmath>
#include <stdexcept>
namespace IQM::HDRVDP {
namespace {
uint32_t pixels(uint32_t w,uint32_t h){if(!w||!h||uint64_t(w)*h>0x01ffffffu)throw std::invalid_argument("HDR2 geometry");return w*h;}
void req(BufferView v,VkDeviceSize b){if(!v.buffer||v.bytes!=b)throw std::invalid_argument("HDR2 input size");}
void run(ResidentGraph&g,const char*s,std::initializer_list<BufferView> v,uint32_t n,const Push4&p){g.dispatch(s,{v.begin(),v.size()},(n+255)/256,p);}
}
HDR2DisplayOutput recordHDR2Display(ResidentGraph&g,const HDR2DisplayInput& in){
 const auto n=pixels(in.width,in.height),c=in.channels,e=uint32_t(in.encoding);
 if(e>5||(c!=1&&c!=3)||((e==0||e==1)&&c!=1)||((e==2||e==3||e==4)&&c!=3))throw std::invalid_argument("HDR2 encoding/channels");
 req(in.decodedPair,16ull*n*c);
 HDR2DisplayOutput out;
 g.transferToCompute();g.computeBarrier();
 if(e==1||e==2||e==4){
  out.emittedPair=g.allocate(16ull*n*c);
  run(g,"display_decode_pair",{in.decodedPair,out.emittedPair},2*n*c,{n,c,e,0});
 }else out.emittedPair=in.decodedPair;
 if(in.automaticSurround){
  const uint32_t blocks=(n+255)/256;
  auto partial=g.allocate(32ull*blocks*c);out.surround=g.allocate(8ull*c);
  run(g,"display_surround_partial",{out.emittedPair,partial},blocks*c,{in.width,in.height,c,blocks});
  const BufferView a[]={partial,out.surround};g.dispatch("display_surround_final",a,1,{n,c,blocks,0});
 }else{req(in.explicitSurround,8ull*c);out.surround=in.explicitSurround;}
 return out;
}
uint32_t hdr2AutoPyramidLevels(uint32_t w,uint32_t h){
 // 2-D sp3Filters auto height follows maxPyrHt: floor subsampling for the
 // height decision, while actual pyramid geometry uses ceil subsampling.
 if(w<2||h<2)throw std::invalid_argument("HDR2 full metric requires 2-D images");
 uint32_t levels=0;
 while(w>=17&&h>=17){++levels;w/=2;h/=2;}
 return levels;
}
HDR2FullOutput recordHDR2Full(ResidentGraph&g,VkPhysicalDevice phys,VkDevice d,VkQueue q,VkCommandPool cp,VkFence f,VkCommandBuffer cmd,const HDR2FullInput&in){
 const auto w=in.display.width,h=in.display.height,c=in.display.channels;
 if(!std::isfinite(in.pixelsPerDegree)||in.pixelsPerDegree<=0)throw std::invalid_argument("pixels per degree");
 HDR2FullOutput out;out.levels=hdr2AutoPyramidLevels(w,h);
 out.display=recordHDR2Display(g,in.display);
 out.optics=recordHDR2Optics(g,phys,d,q,cp,f,cmd,{w,h,c,out.display.emittedPair,in.mtfSettings,out.display.surround,in.mtf});
 out.photo=recordHDR2Photoreceptor(g,{w,h,c,out.optics.opticalPair,in.spectralMatrix,in.jndTable});
 out.pyramid=recordHDR2Pyramid(g,{w,h,out.levels,out.photo.responsePair,in.filters});
 HDR2MaskInput m;m.width=w;m.height=h;m.enabled=in.masking;m.constants=in.maskConstants;m.bands.resize(out.pyramid.size());
 HDR2CSFInput ci;ci.width=w;ci.height=h;ci.adaptationPair=out.photo.adaptationPair;ci.modelTable=in.csfModel;
 const auto K=uint32_t(out.pyramid.size());
 if(K!=4*out.levels+2)throw std::runtime_error("HDR2 auto bands");
 for(uint32_t k=0;k<K;++k){
  const uint32_t b=k==0?1u:(k==K-1?out.levels+2:2u+(k-1)/4u);
  std::array<double,23> p{};
  p[0]=std::ldexp(1.0,int(b)-1);p[1]=in.quality[0];p[2]=std::ldexp(in.pixelsPerDegree,-int(b));
  std::copy(in.quality.begin()+1,in.quality.end(),p.begin()+3);
  auto params=g.upload({reinterpret_cast<const char*>(p.data()),sizeof(p)});
  auto& v=m.bands[k];v.width=out.pyramid[k].width;v.height=out.pyramid[k].height;v.parameters=params;
  ci.parameters.push_back(params);
 }
 out.baseband=recordHDR2Baseband(g,phys,d,q,cp,f,cmd,{w,h,out.photo.adaptationPair,out.pyramid.back(),in.csfModel,m.bands.back().parameters});
 out.pyramid.back().pair=out.baseband.filteredPair;
 ci.bands=out.pyramid;
 out.csf=recordHDR2CSF(g,ci);
 for(uint32_t k=0;k<K;++k){m.bands[k].pair=out.pyramid[k].pair;m.bands[k].noise=out.csf.noise[k];}
 out.mask=recordHDR2Masking(g,m);
 HDR2DownstreamInput ds;ds.width=w;ds.height=h;ds.channels=c;ds.imagePair=out.display.emittedPair;ds.filters=in.filters;ds.bands=out.mask.downstream;ds.profile=in.profile;ds.spatialPooling=in.spatialPooling;
 out.downstream=recordHDR2Downstream(g,ds);return out;
}
}
