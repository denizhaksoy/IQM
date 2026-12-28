#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer A {float a[];};
layout(std430,binding=1) writeonly buffer B {float b[];};
layout(push_constant) uniform Push {uint w;uint h;float lum;} p;
void main(){uint x=gl_GlobalInvocationID.x;if(x>=p.w)return;float m=-99999.0;for(uint y=0;y<p.h;y++)m=max(m,a[y*p.w+x]);b[x]=m;}
