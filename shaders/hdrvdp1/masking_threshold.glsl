#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Input {float v[];};
layout(std430,binding=1) writeonly buffer Output {float o[];};
layout(push_constant) uniform Push {uint n;float slope;} p;
void main(){uint i=gl_GlobalInvocationID.x+gl_GlobalInvocationID.y*gl_NumWorkGroups.x*256;if(i>=p.n)return;float x=abs(v[i]);float s=p.slope;if(x==0.0){o[i]=1.0;return;}precise float a=pow(392.49798583984375*x,s);precise float b=0.015286702662706375*a;precise float c=pow(b,4.0);o[i]=pow(1.0+c,0.25);}
