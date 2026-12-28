#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Input {double v[];} src;
layout(std430,binding=1) writeonly buffer Spectrum {dvec2 v[];} dst;
layout(std430,binding=2) readonly buffer Surround {double v[];} surround;
layout(push_constant) uniform Push {uint w,h,c,ch;} p;
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 uint pw=2u*p.w,ph=2u*p.h,plane=pw*ph;
 if(i>=2u*plane)return;
 uint j=i/plane,k=i%plane,x=k%pw,y=k/pw;
 double v=surround.v[p.ch];
 if(x<p.w && y<p.h)v=src.v[2u*((y*p.w+x)*p.c+p.ch)+j];
 dst.v[i]=dvec2(v,0.0LF);
}
