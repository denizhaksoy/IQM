#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Pair {double v[];} src;
layout(std430,binding=1) writeonly buffer Out {double v[];} dst;
layout(push_constant) uniform Push {uint w,h,a,b;} p;
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=p.w*p.h)return;
 int x=int(i%p.w),y=int(i/p.w);bool tr=p.w>p.h;
 uint contiguous=tr?p.w:p.h;uint prefix=(contiguous/16u)*16u;
 precise double sum=0.0LF;
 for(int outer=-1;outer<=1;outer++)for(int inner=1;inner>=-1;inner--){
  int xx=x+(tr?inner:outer),yy=y+(tr?outer:inner);
  if(xx<0||yy<0||xx>=int(p.w)||yy>=int(p.h))continue;
  uint j=2u*(uint(yy)*p.w+uint(xx));
  double value=min(abs(src.v[j]),abs(src.v[j+1u]));
  uint coordinate=tr?uint(xx):uint(yy);
  if(coordinate<prefix)sum=fma(value,1.0LF/9.0LF,sum);
  else {precise double t=value*(1.0LF/9.0LF);sum=sum+t;}
 }
 dst.v[i]=sum;
}
