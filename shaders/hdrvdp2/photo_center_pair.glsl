#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer JND {double v[];} src;
layout(std430,binding=1) readonly buffer Means {double v[];} avg;
layout(std430,binding=2) writeonly buffer Centered {double v[];} dst;
layout(std430,binding=3) writeonly buffer Response {double v[];} resp;
layout(push_constant) uniform Push {uint x,y,z,t;} p;
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=p.x)return;
 for(uint j=0;j<2;j++){
  precise double c=src.v[6u*i+j]+src.v[6u*i+2u+j];precise double a=c-avg.v[j],b=src.v[6u*i+4u+j]-avg.v[2u+j];precise double v=a+b;
  dst.v[6u*i+j]=a;dst.v[6u*i+2u+j]=b;dst.v[6u*i+4u+j]=v;resp.v[2u*i+j]=v;
 }
}
