#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Input {double v[];} src;
layout(std430,binding=1) readonly buffer Matrix {double v[];} mat;
layout(std430,binding=2) writeonly buffer LMSR {double v[];} lmsr;
layout(std430,binding=3) writeonly buffer Adapt {double v[];} adapt;
layout(push_constant) uniform Push {uint x,y,z,t;} p;
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=p.x)return;
 for(uint j=0;j<2;j++){
  double r[4];
  for(uint k=0;k<4;k++){
   precise double x=src.v[2u*i*p.y+j]*mat.v[k];
   for(uint c=1;c<p.y;c++)x=fma(src.v[2u*(i*p.y+c)+j],mat.v[4u*c+k],x);
   r[k]=x;lmsr.v[8u*i+2u*k+j]=x;
  }
  precise double a=r[0]+r[1];adapt.v[2u*i+j]=a;
 }
}
