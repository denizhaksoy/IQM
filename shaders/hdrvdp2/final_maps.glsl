#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Absolute {double v[];} src;
layout(set=0,binding=1,std430) readonly buffer Stats {double v[];} stats;
layout(set=0,binding=2,std430) writeonly buffer Maps {double v[];} dst;
layout(set=0,binding=3,std430) writeonly buffer Partial {double v[];} part;
layout(push_constant) uniform Push {uint n;uint enabled;uint groups;uint reserved;} pc;
shared double maxC[256];shared double maxP[256];
double exp64(double x){int k=int(roundEven(x/0.693147180559945309417232121458LF)); precise double r=x-double(k)*0.693147180559945309417232121458LF; precise double a=1.0LF; precise double sum=1.0LF; for(int j=1;j<=24;j++){a=a*r/double(j);sum=sum+a;}return ldexp(sum,k);}


void main(){
 uint lane=gl_LocalInvocationID.x;
 uint g=gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x;
 uint i=g*256u+lane;
 double c=0.0LF,p=0.0LF;
 if(i<pc.n){
  precise double s=src.v[i]*stats.v[2];c=s;
  // At C >= 64, exp(log(.5)*C) is below half-ULP of 1 in FP64,
  // so subtraction rounds to exactly 1; avoid unnecessarily large exponents.
  precise double prob=c>=64.0LF?1.0LF:1.0LF-exp64(-0.693147180559945309417232121458LF*c);
  p=prob;dst.v[2u*i]=c;dst.v[2u*i+1u]=p;
 }
 maxC[lane]=c;maxP[lane]=p;barrier();
 for(uint stride=128u;stride>0u;stride>>=1u){
  if(lane<stride){maxC[lane]=max(maxC[lane],maxC[lane+stride]);maxP[lane]=max(maxP[lane],maxP[lane+stride]);}
  barrier();
 }
 if(lane==0u&&g<pc.groups){part.v[2u*g]=maxC[0];part.v[2u*g+1u]=maxP[0];}
}
