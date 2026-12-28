#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer T {float t[];};
layout(std430,binding=1) readonly buffer R {float r[];};
layout(std430,binding=2) writeonly buffer O {float o[];};
layout(push_constant) uniform P {uint n;} p;
void main(){uint i=gl_GlobalInvocationID.x;if(i<p.n){o[2*i]=t[i];o[2*i+1]=r[i];}}
