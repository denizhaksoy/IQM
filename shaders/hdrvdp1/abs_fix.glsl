#version 450
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input {float v[];} src;
layout(set=0,binding=1,std430) writeonly buffer Output {float v[];} dst;
layout(push_constant) uniform Push {uint n;uint enabled;uint groups;uint reserved;} pc;
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 if(i>=pc.n)return;
 float t=src.v[3u*i],r=src.v[3u*i+1u],p=src.v[3u*i+2u];
 precise float d=abs(t-r);
 // C++ promotes float d to double for d < 0.0001.
 // The adjacent representable float immediately below the double constant
 // is 0x38d1b717. <= this value reproduces the strict double comparison.
 dst.v[i]=(pc.enabled!=0u&&d<=uintBitsToFloat(0x38d1b717u))?0.0:p;
}
