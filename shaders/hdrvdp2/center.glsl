#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(push_constant) uniform Params {uint w;uint h;uint n;} pc;
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input {double v[];} src;
layout(set=0,binding=1,std430) readonly buffer Means {double v[];} avg;
layout(set=0,binding=2,std430) writeonly buffer Output {double v[];} dst;
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=pc.n)return;precise double c=src.v[3*i]+src.v[3*i+1];precise double a=c-avg.v[0];precise double b=src.v[3*i+2]-avg.v[1];dst.v[3*i]=a;dst.v[3*i+1]=b;dst.v[3*i+2]=a+b;}
