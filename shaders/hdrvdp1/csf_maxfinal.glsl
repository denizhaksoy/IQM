#version 450
layout(local_size_x=1) in;
layout(std430,binding=0) readonly buffer A {float a[];};
layout(std430,binding=1) writeonly buffer B {float b[];};
layout(push_constant) uniform Push {uint w;uint h;float lum;} p;
void main(){float m=-99999.0;for(uint x=0;x<p.w;x++)m=max(m,a[x]);b[0]=m;}
