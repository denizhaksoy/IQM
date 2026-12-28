#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer A {dvec2 a[];};
layout(std430,binding=1) readonly buffer D {float d[];};
layout(std430,binding=2) readonly buffer F {float f[];};
layout(std430,binding=3) writeonly buffer B {dvec2 b[];};
layout(push_constant) uniform P {uint w;uint h;uint orient;} p;
void main(){uint i=gl_GlobalInvocationID.x+gl_GlobalInvocationID.y*gl_NumWorkGroups.x*256;if(i>=p.w*p.h)return;uint x=i%p.w,y=i/p.w;bool neg=x>p.w/2;uint fx=neg?p.w-x:x,fy=neg?(p.h-y)%p.h:y;uint j=2*(fy*(p.w/2+1)+fx);float v=d[j+1];if(p.orient!=0)v*=f[j];b[i]=a[i]*double(v);}
