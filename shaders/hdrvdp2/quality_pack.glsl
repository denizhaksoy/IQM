#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer D {double v[];} d;
layout(set=0,binding=1,std430) readonly buffer Mask {double v[];} mask;
layout(set=0,binding=2,std430) writeonly buffer Packed {double v[];} dst;
layout(push_constant) uniform Push {uint n;uint unused1;uint unused2;uint unused3;} p;
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 if(i>=p.n)return;
 dst.v[2u*i]=d.v[i];dst.v[2u*i+1u]=mask.v[i];
}
