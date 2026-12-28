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
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=pc.n)return;double x=src.v[2*i]; double rho=src.v[2*i+1];precise double y=log64(clamp(x,0.002LF,150.0LF))/2.302585092994045684017991454684LF;y=clamp(y,lut.v[0],lut.v[5]);uint j=0;while(j<4 && y>lut.v[j+1])j++;precise double f=(y-lut.v[j])/(lut.v[j+1]-lut.v[j]);double pars[4];for(uint k=0;k<4;k++){double a=lut.v[6+j*4+k],b=lut.v[6+(j+1)*4+k];precise double v=a+f*(b-a);pars[k]=v;dst.v[i*4+k]=v;} precise double t=rho/7.0LF; precise double z=-(t*t); precise double ex=(abs(z)<0.00000001490116119384765625LF ? 1.0LF+z : (z>=-0.5LF?expNearZero(z):exp64(z))); precise double u=(t>9.0LF?1.0LF:1.0LF-ex); double result=0.0LF; if(u>0.0LF){precise double a=1.0LF+pow64(pars[0]*rho,pars[1]);precise double b=pow64(u,pars[2]);result=pars[3]/sqrt(a/b);} dst.v[i*4]=result; dst.v[i*4+1]=ex; dst.v[i*4+2]=u; dst.v[i*4+3]=z;}
