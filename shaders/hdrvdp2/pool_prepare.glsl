#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input {double v[];} src;
layout(set=0,binding=1,std430) writeonly buffer Absolute {double v[];} dst;
layout(set=0,binding=2,std430) writeonly buffer Partial {double v[];} part;
layout(push_constant) uniform Push {uint n;uint enabled;uint groups;uint reserved;} pc;
shared double sums[256];shared double maxima[256];
void main(){
 uint lane=gl_LocalInvocationID.x;
 uint g=gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x;
 uint i=g*256u+lane;
 double s=0.0LF;if(i<pc.n){s=abs(src.v[i]);dst.v[i]=s;}
 sums[lane]=s;maxima[lane]=s;barrier();
 for(uint stride=128u;stride>0u;stride>>=1u){
  if(lane<stride){precise double v=sums[lane]+sums[lane+stride];sums[lane]=v;maxima[lane]=max(maxima[lane],maxima[lane+stride]);}
  barrier();
 }
 if(lane==0u&&g<pc.groups){part.v[2u*g]=sums[0];part.v[2u*g+1u]=maxima[0];}
}
