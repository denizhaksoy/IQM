#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer A {double v[];} a;
layout(std430,binding=1) readonly buffer B {double v[];} b;
layout(std430,binding=2) readonly buffer C {double v[];} c;
layout(std430,binding=3) readonly buffer D {double v[];} d;
layout(std430,binding=4) writeonly buffer Out {double v[];} dst;
layout(push_constant) uniform Push {uint n,b,c,d;} p;
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=p.n)return;precise double s=a.v[i]+b.v[i];s=s+c.v[i];s=s+d.v[i];dst.v[i]=s;}
