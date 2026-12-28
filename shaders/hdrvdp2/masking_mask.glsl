#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input {double v[];} src;
layout(set=0,binding=1,std430) readonly buffer Table {double v[];} lut;
layout(set=0,binding=2,std430) writeonly buffer Output {double v[];} dst;
layout(push_constant) uniform Params {uint n;uint ch;uint reserved;} pc;
double log64(double x){int e; double m=frexp(x,e); if(m<0.7071067811865475244LF){m*=2.0LF;e--; } precise double t=(m-1.0LF)/(m+1.0LF); precise double t2=t*t; precise double a=t; precise double s=t; for(int k=3;k<=41;k+=2){a=a*t2;s=s+a/double(k);} return 2.0LF*s+double(e)*0.693147180559945309417232121458LF;}
double exp64(double x){int k=int(roundEven(x/0.693147180559945309417232121458LF)); precise double r=x-double(k)*0.693147180559945309417232121458LF; precise double a=1.0LF; precise double sum=1.0LF; for(int j=1;j<=24;j++){a=a*r/double(j);sum=sum+a;}return ldexp(sum,k);}
// Evaluate exp(x) near zero with a separately accumulated tail.
// A single final addition to 1 avoids repeated rounding at unit magnitude.
double expNearZero(double x){precise double term=x; precise double tail=x; precise double correction=0.0LF; for(int j=2;j<=24;j++){term=term*x/double(j);precise double y=term-correction;precise double next=tail+y;correction=(next-tail)-y;tail=next;}precise double result=1.0LF+tail;return result;}
double pow64(double x,double y){return x==0.0LF?0.0LF:exp64(y*log64(x));}
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=pc.n)return;
uint j=i*6; double diff=src.v[j], self=src.v[j+1], xo=src.v[j+2], xn=src.v[j+3], noise=src.v[j+4], norm=src.v[j+5];
double p=lut.v[0],q=lut.v[1]; precise double ex=(diff>0.0LF?1.0LF:(diff<0.0LF?-1.0LF:0.0LF))*pow64(abs(diff/norm),p)*norm;
precise double cross=max(xo-self,0.0LF); precise double mask=norm*(lut.v[2]*pow64(self/noise/norm,q)+lut.v[3]*pow64(cross/noise/norm,q)+lut.v[4]*pow64(xn/noise,q));
precise double D=ex/sqrt(pow64(noise,2.0LF*p)+mask*mask);
dst.v[4*i]=ex;dst.v[4*i+1]=cross;dst.v[4*i+2]=mask;dst.v[4*i+3]=D;}
