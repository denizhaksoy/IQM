#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input {double v[];} src;
layout(set=0,binding=1,std430) writeonly buffer Output {double v[];} dst;
layout(push_constant) uniform Push {uint w;uint h;uint n;uint reserved;} pc;
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 if(i>=pc.n)return;
 uint x=i/pc.h,y=i%pc.h;
 dst.v[i]=src.v[y*pc.w+x]; // Octave S_map(:) on a 2D matrix, column-major.
}
