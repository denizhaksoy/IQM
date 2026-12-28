#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Input {double v[];} src;
layout(std430,binding=1) readonly buffer Filter {double v[];} filt;
layout(std430,binding=2) writeonly buffer Output {double v[];} dst;
layout(push_constant) uniform Push {uint w,h,k,step;} p;
int reflect1(int x,int n){if(n<=1)return 0;while(x<0||x>=n){if(x<0)x=-x;else x=2*(n-1)-x;}return x;}
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 uint ow=(p.w+p.step-1u)/p.step,oh=(p.h+p.step-1u)/p.step;if(i>=ow*oh)return;
 int x=int((i%ow)*p.step),y=int((i/ow)*p.step),r=int(p.k/2u);
 // corrDn reverses filter taps and calls rconv2 before downsampling.
 // Match the geometry-dependent Octave conv2 valid accumulation measured in
 // 13BR4, including contiguous FMA blocks in the FULL (pre-decimation) grid.
 bool transposed=p.w>p.h;
 uint contiguous=transposed?p.w:p.h,coordinate=transposed?uint(x):uint(y);
 bool fused=coordinate<(contiguous/16u)*16u;
 precise double st=0.0LF,sr=0.0LF;
 for(int outer=0;outer<int(p.k);outer++)for(int inner=0;inner<int(p.k);inner++){
  int j=transposed?outer:inner,l=transposed?inner:outer;
  int xx=reflect1(x+r-l,int(p.w)),yy=reflect1(y+r-j,int(p.h));
  uint offset=2u*(uint(yy)*p.w+uint(xx));
  double f=filt.v[(p.k-1u-uint(j))*p.k+(p.k-1u-uint(l))];
  double t=src.v[offset],v=src.v[offset+1u];
  if(fused){st=fma(t,f,st);sr=fma(v,f,sr);}
  else {precise double a=t*f,b=v*f;st=st+a;sr=sr+b;}
 }
 dst.v[2u*i]=st;dst.v[2u*i+1u]=sr;
}
