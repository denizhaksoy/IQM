#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Partial {double v[];} part;
layout(set=0,binding=1,std430) writeonly buffer Scalars {double v[];} dst;
layout(push_constant) uniform Push {uint n;uint enabled;uint groups;uint reserved;} pc;
shared double maxC[256];shared double maxP[256];
void main(){
 uint lane=gl_LocalInvocationID.x;double c=0.0LF,p=0.0LF;
 for(uint g=lane;g<pc.groups;g+=256u){c=max(c,part.v[2u*g]);p=max(p,part.v[2u*g+1u]);}
 maxC[lane]=c;maxP[lane]=p;barrier();
 for(uint stride=128u;stride>0u;stride>>=1u){
  if(lane<stride){maxC[lane]=max(maxC[lane],maxC[lane+stride]);maxP[lane]=max(maxP[lane],maxP[lane+stride]);}
  barrier();
 }
 if(lane==0u){dst.v[0]=maxC[0];dst.v[1]=maxP[0];}
}
