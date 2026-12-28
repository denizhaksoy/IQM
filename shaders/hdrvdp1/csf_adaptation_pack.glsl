#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer A {float a[];};
layout(std430,binding=1) writeonly buffer S {float s[];};
layout(push_constant) uniform P {uint n;} p;
void main(){uint i=gl_GlobalInvocationID.x;if(i<p.n)s[6*p.n+i]=a[i];}
