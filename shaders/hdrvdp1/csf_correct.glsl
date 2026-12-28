#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer A {float a[];};
layout(std430,binding=1) readonly buffer B {float b[];};
layout(std430,binding=2) readonly buffer O {float o[];};
layout(std430,binding=3) writeonly buffer D {float v[];};
layout(push_constant) uniform Push {uint w;uint h;float lum;} p;
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256+gl_LocalInvocationID.x;if(i>=p.w*p.h)return;precise float z=float(double(a[i])/double(b[0]));v[i]=min(float(double(z)/double(o[i])),1.0);}
