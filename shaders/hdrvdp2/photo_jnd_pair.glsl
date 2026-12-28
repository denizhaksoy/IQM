#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer LMSR {double v[];} src;
layout(std430,binding=1) readonly buffer Table {double v[];} lut;
layout(std430,binding=2) writeonly buffer JND {double v[];} dst;
layout(push_constant) uniform Push {uint x,y,z,t;} p;
// FP64 log10 compatible with the measured Octave/UCRT rounding in [1e-5,1e5].
// Range reduction and split constants informed by MIT-licensed AMD win-libm:
// https://github.com/amd/win-libm/blob/master/log10.asm
// The 257-node tables are calculated independently from log10(1+k/256).
/*
Copyright (c) 2002-2019 Advanced Micro Devices, Inc. All rights reserved.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
*/
layout(std430,binding=3) readonly buffer LogParameters { double v[]; } logTable;
double log10compatible(double x){
 const double LE=0.4342944819032518LF;
 const double EH=0.4342937469482422LF,EL=7.349550096401511e-07LF,LH=0.3010299950838089LF,LL=5.801722962879576e-10LF;
 precise double v=x-1.0LF;
 if(abs(v)<0.0625LF){
  precise double denom=2.0LF+v;
  precise double q=v/denom,c=v*q,u=q+q,u2=u*u;
  precise double a=fma(0.012500000003771751LF,u2,0.08333333333333179LF);
  precise double b=fma(0.0004348877777076146LF,u2,0.0022321399879194482LF);
  precise double u3=u2*u,u7=(u3*u3)*u;
  precise double t=(a*u3+b*u7)-c;
  uvec2 bits=unpackDouble2x32(v);
  precise double vh=packDouble2x32(uvec2(0u,bits.y));
  precise double vl=v-vh;t+=vl;
  precise double s=vh*EL+t*EL;s+=t*EH;s+=vh*EH;return s;
 }
 int e;precise double m=frexp(x,e);e--;
 uint k=((unpackDouble2x32(x).y&0x000fffffu)+0x800u)>>12u;
 precise double f=0.5LF+double(k)/512.0LF;
 precise double r=(f-m)*logTable.v[514u+k],r2=r*r,r4=r2*r2;
 precise double a=fma(r,0.16666666666666666LF,0.2LF),b=fma(r,0.3333333333333333LF,0.5LF);
 a=fma(a,r,0.25LF);
 precise double p=fma(r2,b,r);p=fma(a,r4,p);p*=LE;
 precise double low=logTable.v[257u+k]+fma(LL,double(e),-p);
 precise double high=fma(double(e),LH,logTable.v[k]);
 precise double result=high+low;return result;
}
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=p.x)return;
 for(uint j=0;j<2;j++)for(uint k=0;k<3;k++){
  uint b=k==2?4096u:0u;uint c=k==2?3u:k;
  precise double y=log10compatible(clamp(src.v[8u*i+2u*c+j],1e-5LF,1e5LF));
  // Match the original Octave pointOp.m's equidistant interp1 abscissae.
  precise double origin=lut.v[b],step=lut.v[b+1]-origin;
  precise double t=(y-origin)/step;int a=clamp(int(floor(t)),0,2046);
  precise double x0=origin+step*double(a),x1=origin+step*double(a+1);
  if(y<x0&&a>0){a--;x1=x0;x0=origin+step*double(a);}
  else if(y>=x1&&a<2046){a++;x0=x1;x1=origin+step*double(a+1);}
  double l=lut.v[b+2048u+uint(a)],r=lut.v[b+2049u+uint(a)];
  precise double slope=(r-l)/(x1-x0);
  precise double v=slope*(y-x0)+l;dst.v[6u*i+2u*k+j]=v;
 }
}
