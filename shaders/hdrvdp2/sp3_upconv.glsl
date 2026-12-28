#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input {double v[];} src;
layout(set=0,binding=1,std430) readonly buffer Filter {double v[];} filt;
layout(set=0,binding=2,std430) readonly buffer Base {double v[];} accum;
layout(set=0,binding=3,std430) writeonly buffer Output {double v[];} dst;
layout(push_constant) uniform Push {uint w;uint h;uint k;uint flags;} p;
int reflect1(int x,int n){if(n<=1)return 0;while(x<0||x>=n){if(x<0)x=-x;else x=2*(n-1)-x;}return x;}
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 if(i>=p.w*p.h)return;
 uint step=p.flags&255u;
 bool add=(p.flags&256u)!=0u;
 int x=int(i%p.w),y=int(i/p.w),r=int(p.k/2u);
 uint iw=(p.w+step-1u)/step;
 precise double sum=0.0LF;
 // rconv2 pads both axes by the same amount; conv2 permutes the
 // padded dimensions in descending order before its valid convolution.
 // The measured OpenBLAS Haswell DAXPY kernel uses FMA for 16-element
 // blocks of the contiguous (longer) output axis, scalar at the tail.
 bool transposed=p.w>p.h;
 uint contiguous=transposed?p.w:p.h;
 uint coordinate=transposed?uint(x):uint(y);
 bool fused=coordinate<(contiguous/16u)*16u;
 for(int outer=0;outer<int(p.k);outer++){
  for(int inner=0;inner<int(p.k);inner++){
   int j=transposed?outer:inner;
   int l=transposed?inner:outer;
   int xx=reflect1(x+r-l,int(p.w));
   int yy=reflect1(y+r-j,int(p.h));
   if(uint(xx)%step!=0u || uint(yy)%step!=0u)continue;
   double vv=src.v[uint(yy)/step*iw+uint(xx)/step];
   double ff=filt.v[uint(j)*p.k+uint(l)];
   if(fused)sum=fma(vv,ff,sum);
   else {precise double term=vv*ff;sum=sum+term;}
  }
 }
 if(add)sum=sum+accum.v[i];
 dst.v[i]=sum;
}
