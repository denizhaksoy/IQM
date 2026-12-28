#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Spectrum {dvec2 v[];} spec;
layout(std430,binding=1) writeonly buffer Output {double v[];} dst;
layout(push_constant) uniform Push {uint w,h,x,y;} p;
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 uint n=p.w*p.h;if(i>=2u*n)return;
 uint j=i/n,k=i%n,x=k%p.w,y=k/p.w;
 dst.v[2u*k+j]=spec.v[j*(4u*n)+y*(2u*p.w)+x].x;
}
