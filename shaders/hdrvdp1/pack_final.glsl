#version 450
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Raw {float v[];} src;
layout(set=0,binding=1,std430) readonly buffer Probability {float v[];} prob;
layout(set=0,binding=2,std430) writeonly buffer Packed {float v[];} dst;
layout(push_constant) uniform Push {uint n;uint channels;uint groups;uint reserved;} pc;
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 if(i>=pc.n)return;
 dst.v[3u*i]=src.v[2u*i];dst.v[3u*i+1u]=src.v[2u*i+1u];dst.v[3u*i+2u]=prob.v[pc.channels*pc.n+i];
}
