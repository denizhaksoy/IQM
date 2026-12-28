#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input { double v[]; } src;
layout(set=0,binding=1,std430) readonly buffer Params { double v[]; } param;
layout(set=0,binding=2,std430) writeonly buffer Output { double v[]; } dst;
layout(set=0,binding=3,std430) writeonly buffer Partial { double v[]; } partial;
layout(push_constant) uniform Push { uint n; uint channels; uint groups; uint reserved; } pc;
shared double sums[256];
double log64(double x){int e; double m=frexp(x,e); if(m<0.7071067811865475244LF){m*=2.0LF;e--; } precise double t=(m-1.0LF)/(m+1.0LF); precise double t2=t*t; precise double a=t; precise double s=t; for(int k=3;k<=41;k+=2){a=a*t2;s=s+a/double(k);} return 2.0LF*s+double(e)*0.693147180559945309417232121458LF;}
double exp64(double x){int k=int(roundEven(x/0.693147180559945309417232121458LF)); precise double r=x-double(k)*0.693147180559945309417232121458LF; precise double a=1.0LF; precise double sum=1.0LF; for(int j=1;j<=24;j++){a=a*r/double(j);sum=sum+a;}return ldexp(sum,k);}

double pow64(double x,double y){
 if(x==0.0LF)return 0.0LF;
 precise double dy=y-1.0LF;
 // x^y = x + x*expm1((y-1)*log(x)). The model's pf is close to 1.
 // Evaluate the tiny correction directly rather than rounding log(x)*y
 // and exp(log(x)*y) at the scale of log(x) and x.
 if(abs(dy)<=0.0001LF){
  precise double t=dy*log64(x);
  if(abs(t)<=0.01LF){
   precise double a=t;
   precise double s=t;
   for(int j=2;j<=12;j++){a=a*t/double(j);s=s+a;}
   precise double corr=x*s;
   precise double ans=x+corr;
   return ans;
  }
 }
 return exp64(y*log64(x));
}
void main(){
 uint lane=gl_LocalInvocationID.x;
 uint g=gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x;
 uint i=g*256u+lane;
 double square=0.0LF;
 if(i<pc.n){
  double d=src.v[2u*i],mask=src.v[2u*i+1u],norm=param.v[0],pf=param.v[1];
  precise double detection=sign(d)*pow64(abs(d/norm),pf)*norm;
  precise double dp=d*mask;
  dst.v[2u*i]=detection;dst.v[2u*i+1u]=dp;
  square=dp*dp;
 }
 sums[lane]=square;barrier();
 for(uint stride=128u;stride>0u;stride>>=1u){
  if(lane<stride){precise double v=sums[lane]+sums[lane+stride];sums[lane]=v;}
  barrier();
 }
 if(lane==0u&&g<pc.groups)partial.v[g]=sums[0];
}
