#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer A {double v[];} src;
layout(std430,binding=1) writeonly buffer Out {double v[];} dst;
layout(push_constant) uniform Push {uint n,a,b,c;} p;
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i<p.n)dst.v[i]=src.v[5u*i+4u];}
