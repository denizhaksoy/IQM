#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Coords {float c[];};
layout(std430,binding=1) writeonly buffer Output {float v[];};
layout(push_constant) uniform Push {uint w;uint h;float k;} p;
const float pi=3.141592653589793;
// Polynomial cosine on [0,pi], using reflection to keep the argument small.
float cosAcc(float x){precise float a=abs(x);bool flip=a>1.5707963267948966;precise float t=flip?(3.1415927410125732-a)-0.00000008742278:a;precise float q=t*t;precise float v=1.0+q*(-0.5+q*(0.0416666666667+q*(-0.00138888888889+q*(0.0000248015873016+q*(-0.00000027557319224+q*0.0000000020876757)))));return flip?-v:v;}
float atanAcc(float y,float x){float a=abs(y);if(x==0.0)return y==0.0?0.0:(y<0.0?-pi/2.0:pi/2.0);bool inv=a>x;precise float t=inv?x/a:a/x;bool mid=t>0.41421356237;if(mid)t=(t-1.0)/(t+1.0);precise float q=t*t;precise float r=t*(1.0+q*(-0.333333333333+q*(0.2+q*(-0.142857142857+q*(0.111111111111+q*(-0.090909090909+q*(0.076923076923+q*(-0.066666666667+q*0.058823529412))))))));if(mid)r+=pi/4.0;if(inv)r=pi/2.0-r;return y<0.0?-r:r;}
float mesa(float r,float f){float tw=f*0.66666666;float lo=f-0.5*tw,hi=f+0.5*tw;precise float a=pi*(0.5*tw-f)/tw;precise float b=pi/tw;precise float z=b*r+a;return r<lo?1.0:r>hi?0.0:0.5*(1.0+cosAcc(z));}
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256+gl_LocalInvocationID.x;if(i>=p.w*p.h)return;uint x=i%p.w,y=i/p.w;bool neg=y>p.h/2;float dx=c[x],dy=c[p.w+(neg?p.h-y:y)];int k=int(p.k);float a=0,b=0;if(k<=6){precise float r2=dx*dx+dy*dy;float f=0.03125;float tw=f*0.66666666;float lim=f+0.5*tw;float sig=lim/3.0;sig*=2.0*sig;float g=r2<lim*lim?exp(-r2/sig):0.0;if(k==6){a=g;b=g;}else{float r=sqrt(r2);b=mesa(r,exp2(float(1-k)));float m=k==5?g:mesa(r,exp2(float(-k)));a=max(0.0,b-m);}}else{dy=c[p.w+(neg?p.h-1-y:y)];float tw=pi/6.0;float l=float(k-7)*tw-pi/2.0;float theta=dx==0.0?(dy==0.0?0.0:(neg?-pi/2.0:pi/2.0)):atanAcc(neg?-dy:dy,dx);float delta=abs(theta+l);if(neg&&delta>=pi/2.0)delta=pi-delta;a=(i==0||delta>tw)?0.0:0.5*(1.0+cosAcc(pi*delta/tw));}v[2*i]=a;v[2*i+1]=b;}
