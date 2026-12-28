#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input {double v[];} src;
layout(set=0,binding=1,std430) writeonly buffer Output {double v[];} dst;
layout(push_constant) uniform Params {uint n;uint ch;uint reserved;} pc;
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=pc.n)return;for(uint k=0;k<4;k++)dst.v[4*i+k]=src.v[5*i+k];}
