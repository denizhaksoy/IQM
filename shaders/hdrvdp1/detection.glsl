#version 450
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input { float v[]; } src;
layout(set=0,binding=1,std430) readonly buffer Params { float v[]; } param;
layout(set=0,binding=2,std430) writeonly buffer Output { float v[]; } dst;
layout(push_constant) uniform Push { uint n; uint channels; uint groups; uint reserved; } pc;
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 if(i>=pc.n)return;
 precise float survival=1.0;
 for(uint c=0u;c<pc.channels;++c){
  uint k=c*pc.n+i;
  float diff=src.v[2u*k],threshold=src.v[2u*k+1u];
  precise float ratio=abs(diff)/threshold;
  precise float probability=(diff<0.0?-1.0:1.0)*(1.0-exp(-pow(ratio,param.v[0])));
  dst.v[k]=probability;
  survival=survival*(1.0-abs(probability));
 }
 dst.v[pc.channels*pc.n+i]=1.0-survival;
}
