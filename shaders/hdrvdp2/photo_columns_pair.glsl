#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer JND {double v[];} src;
layout(std430,binding=1) writeonly buffer Column {double v[];} cols;
layout(push_constant) uniform Push {uint x,y,z,t;} p;
// Accumulate the low-order error separately, as in an extended sum.
void addSum(inout double hi,inout double lo,double x){
 precise double s=hi+x;
 precise double z=s-hi;
 precise double e=(hi-(s-z))+(x-z);
 precise double l=lo+e;
 hi=s;lo=l;
}
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=p.x)return;
 for(uint j=0;j<2;j++){
  precise double c=0.0LF,r=0.0LF,cl=0.0LF,rl=0.0LF;
  for(uint y=0;y<p.y;y++){uint k=6u*(y*p.x+i)+j;precise double cr=src.v[k]+src.v[k+2];addSum(c,cl,cr);addSum(r,rl,src.v[k+4]);}
  precise double cs=c+cl,rs=r+rl;cols.v[4u*i+j]=cs/double(p.y);cols.v[4u*i+2u+j]=rs/double(p.y);
 }
}
