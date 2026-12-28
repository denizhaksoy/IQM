#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Coords {float c[];};
layout(std430,binding=1) writeonly buffer Output {float v[];};
layout(push_constant) uniform Push {uint w;uint h;float lum;} p;
float sensitivity(float r,float A,float B){precise float b1=B*0.9*r;if(b1>50.0)return 0.0;return pow(pow(3.23*pow(r*r,-0.3),5.0)+1.0,-0.2)*A*0.9*r*exp(-b1)*sqrt(1.0+0.06*exp(b1));}
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256+gl_LocalInvocationID.x;if(i>=p.w*p.h)return;if(i==0){v[i]=0;return;}float dx=c[i%p.w],dy=c[p.w+i/p.w];precise float r=29.787708282470703*sqrt(dx*dx+dy*dy);float A=0.801*pow(1.0+0.7/p.lum,-0.20);float B=0.3*pow(1.0+100.0/p.lum,0.15);precise float xx=dx*dx; precise float yy=dy*dy; precise float sum=xx+yy; precise float q=(xx-yy)/sum; precise float cos4=2.0*q*q-1.0; const float ob=0.78; precise float rt=(1.0-ob)/2.0*cos4+(1.0+ob)/2.0;float ra=0.856*pow(0.5,0.14);v[i]=250.0*min(sensitivity(r,A,B),sensitivity(r/(ra*rt),A,B));}
