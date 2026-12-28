#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Input {float v[];};
layout(std430,binding=1) writeonly buffer Output {float o[];};
layout(push_constant) uniform Push {uint n;} p;
const float levels[6]=float[6](0.001,0.01,0.1,1,10,100);
void main(){uint i=gl_GlobalInvocationID.x+gl_GlobalInvocationID.y*gl_NumWorkGroups.x*256;if(i>=p.n)return;float a=v[6*p.n+i];if(a<levels[0]){o[i]=v[i];return;}if(a>levels[5]){o[i]=v[5*p.n+i];return;}int l=1;for(;l<5;++l)if(a<=levels[l])break;precise float lo=v[uint(l-1)*p.n+i];precise float hi=v[uint(l)*p.n+i];precise float num=(hi-lo)*(a-levels[l-1]);precise float den=levels[l]-levels[l-1];precise float q=float(double(num)/double(den));precise float r=lo+q;o[i]=r;}
