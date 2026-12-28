#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer T {float t[];};
layout(std430,binding=1) readonly buffer R {float r[];};
layout(std430,binding=2) readonly buffer S {float s[];};
layout(std430,binding=3) writeonly buffer O {float o[];};
layout(push_constant) uniform P {uint n;uint band;} p;
void main(){uint i=gl_GlobalInvocationID.x;if(i<p.n){uint k=2*(p.band*p.n+i);precise float diff=t[i]-r[i];o[k]=diff;o[k+1]=s[2*p.n+i];}}
