#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Partial {double v[];} part;
layout(set=0,binding=1,std430) writeonly buffer Stats {double v[];} stats;
layout(push_constant) uniform Push {uint n;uint enabled;uint groups;uint reserved;} pc;
shared double sums[256];shared double maxima[256];
void main(){
 uint lane=gl_LocalInvocationID.x;precise double sum=0.0LF;double mx=0.0LF;
 for(uint g=lane;g<pc.groups;g+=256u){sum=sum+part.v[2u*g];mx=max(mx,part.v[2u*g+1u]);}
 sums[lane]=sum;maxima[lane]=mx;barrier();
 for(uint stride=128u;stride>0u;stride>>=1u){
  if(lane<stride){precise double v=sums[lane]+sums[lane+stride];sums[lane]=v;maxima[lane]=max(maxima[lane],maxima[lane+stride]);}
  barrier();
 }
 if(lane==0u){
  stats.v[0]=sums[0];stats.v[1]=maxima[0];
  precise double factor=pc.enabled!=0u?sums[0]/(maxima[0]+1e-12LF):1.0LF;
  stats.v[2]=factor;
 }
}
