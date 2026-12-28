#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Partial { double v[]; } partial;
layout(set=0,binding=1,std430) readonly buffer Params { double v[]; } param;
layout(set=0,binding=2,std430) buffer Output { double v[]; } dst;
layout(push_constant) uniform Push { uint n; uint channels; uint groups; uint reserved; } pc;
shared double sums[256];
double log64(double x){int e; double m=frexp(x,e); if(m<0.7071067811865475244LF){m*=2.0LF;e--; } precise double t=(m-1.0LF)/(m+1.0LF); precise double t2=t*t; precise double a=t; precise double s=t; for(int k=3;k<=41;k+=2){a=a*t2;s=s+a/double(k);} return 2.0LF*s+double(e)*0.693147180559945309417232121458LF;}

void main(){
 uint lane=gl_LocalInvocationID.x;
 precise double sum=0.0LF;
 for(uint g=lane;g<pc.groups;g+=256u)sum=sum+partial.v[g];
 sums[lane]=sum;barrier();
 for(uint stride=128u;stride>0u;stride>>=1u){
  if(lane<stride){precise double v=sums[lane]+sums[lane+stride];sums[lane]=v;}
  barrier();
 }
 if(lane==0u){
  precise double msre=sqrt(sums[0])/double(pc.n);
  double f=clamp(param.v[2],param.v[12],param.v[3]);
  double weight=param.v[22];
  for(uint j=0u;j<9u;++j){
   double hi=param.v[3u+j], lo=param.v[4u+j];
   if(f>=lo&&f<=hi){
    precise double t=(f-lo)/(hi-lo);
    precise double w=param.v[14u+j]+t*(param.v[13u+j]-param.v[14u+j]);
    weight=w;break;
   }
  }
  precise double q=(log64(msre+1e-12LF)-log64(1e-12LF))*weight;
  dst.v[2u*pc.n]=msre;dst.v[2u*pc.n+1u]=weight;dst.v[2u*pc.n+2u]=q;
 }
}
