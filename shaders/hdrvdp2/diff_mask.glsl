#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input {double v[];} src;
layout(set=0,binding=1,std430) writeonly buffer Mask {double v[];} dst;
layout(push_constant) uniform Push {uint n;uint channels;uint unused1;uint unused2;} p;
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 if(i>=p.n)return;
 bool changed=false;
 for(uint c=0u;c<p.channels;++c){
  uint k=2u*(i*p.channels+c);
  double t=src.v[k],r=src.v[k+1u];
  precise double diff=abs(t-r);
  // Match Octave IEEE comparison: 0/0 is NaN, nonzero/+0 is +Inf,
  // nonzero/-0 is -Inf, negative reference gives a nonpositive ratio.
  if(r==0.0LF){
   bool negative=(unpackDouble2x32(r).y & 0x80000000u)!=0u;
   changed=changed||(!negative&&diff>0.0LF);
  }else if(r>0.0LF){
   precise double ratio=diff/r;
   changed=changed||(ratio>0.001LF);
  }
 }
 dst.v[i]=changed?1.0LF:0.0LF;
}
