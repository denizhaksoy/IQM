#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) buffer Stack {float v[];};
layout(push_constant) uniform P {uint n;uint base;} p;
void main(){uint i=gl_GlobalInvocationID.x+gl_GlobalInvocationID.y*gl_NumWorkGroups.x*256;if(i>=p.n)return;v[(p.base+2)*p.n+i]=max(1.0,min(v[p.base*p.n+i],v[(p.base+1)*p.n+i]));}
