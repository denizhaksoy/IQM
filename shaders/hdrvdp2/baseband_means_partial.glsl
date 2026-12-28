#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Adapt {double v[];} la;
layout(std430,binding=1) readonly buffer Base {double v[];} bb;
layout(std430,binding=2) writeonly buffer Partial {double v[];} dst;
layout(push_constant) uniform Push {uint w,h,bw,bh;} p;
void addSum(inout double hi,inout double lo,double x){
 precise double s=hi+x,z=s-hi,e=(hi-(s-z))+(x-z),l=lo+e;hi=s;lo=l;
}
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 uint n=p.w*p.h,m=p.bw*p.bh,na=(n+255u)/256u,nb=(m+255u)/256u;
 if(i<na){
  precise double st=0.0LF,lt=0.0LF,sr=0.0LF,lr=0.0LF;
  for(uint j=i*256u;j<min(n,(i+1u)*256u);++j){
   uint x=j/p.h,y=j%p.h,k=y*p.w+x;
   addSum(st,lt,la.v[2u*k]);addSum(sr,lr,la.v[2u*k+1u]);
  }
  dst.v[2u*i]=st+lt;dst.v[2u*i+1u]=sr+lr;
 }
 if(i<nb){
  precise double s=0.0LF,l=0.0LF;
  for(uint j=i*256u;j<min(m,(i+1u)*256u);++j){
   uint x=j/p.bh,y=j%p.bh,k=y*p.bw+x;
   addSum(s,l,bb.v[2u*k+1u]);
  }
  dst.v[2u*na+i]=s+l;
 }
}
