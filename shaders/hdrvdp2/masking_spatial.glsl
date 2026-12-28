#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Input {double x[];};
layout(push_constant) uniform Push {uint w;uint h;uint nw;uint nh;} p;
layout(std430,binding=1) writeonly buffer Self {double s[];};
layout(std430,binding=2) writeonly buffer Other {double o[];};
layout(std430,binding=3) writeonly buffer Neighbor {double v[];};
double spatial(uint i,uint w,uint h,uint offset){int a=int(i%w),b=int(i/w);precise double sum=0.0LF;for(int dy=-1;dy<=1;dy++)for(int dx=-1;dx<=1;dx++){int xx=a+dx,yy=b+dy;if(xx>=0&&yy>=0&&xx<int(w)&&yy<int(h)){uint j=offset+2*(uint(yy)*w+uint(xx));sum+=min(abs(x[j]),abs(x[j+1]))*(1.0LF/9.0LF);}}return sum;}
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256+gl_LocalInvocationID.x;uint n=p.w*p.h;if(i<n){double a=spatial(i,p.w,p.h,0);s[i]=a;precise double b=a;for(uint k=1;k<4;k++)b+=spatial(i,p.w,p.h,2*k*n);o[i]=b;}if(i<p.nw*p.nh)v[i]=spatial(i,p.nw,p.nh,10*n);}
