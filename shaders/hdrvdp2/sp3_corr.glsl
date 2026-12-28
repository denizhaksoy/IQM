#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Input {double a[];};
layout(std430,binding=1) readonly buffer Filter {double f[];};
layout(std430,binding=2) writeonly buffer Output {double b[];};
layout(push_constant) uniform Push {uint w,h,k,step,start,ow;} p;
int reflect1(int x,int n){if(n<=1)return 0;while(x<0 || x>=n){if(x<0)x=-x;else x=2*(n-1)-x;}return x;}
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256+gl_LocalInvocationID.x;uint oh=(p.h-p.start+p.step-1)/p.step;if(i>=p.ow*oh)return;int x=int((i%p.ow)*p.step+p.start),y=int((i/p.ow)*p.step+p.start),r=int(p.k/2);precise double sum=0.0LF;for(int j=0;j<int(p.k);j++)for(int l=0;l<int(p.k);l++){int yy=reflect1(y+j-r,int(p.h)),xx=reflect1(x+l-r,int(p.w));sum+=a[yy*int(p.w)+xx]*f[j*int(p.k)+l];}b[i]=sum;}
