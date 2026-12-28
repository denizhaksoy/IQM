#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input {double v[];} src;
layout(set=0,binding=1,std430) readonly buffer Matrix {double v[];} mat;
layout(set=0,binding=2,std430) writeonly buffer Output {double v[];} dst;
layout(push_constant) uniform Params {uint n;uint ch;uint reserved;} pc;
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=pc.n)return; double r[4];for(uint k=0;k<4;k++){precise double x=src.v[i*pc.ch]*mat.v[k];for(uint c=1;c<pc.ch;c++)x=x+src.v[i*pc.ch+c]*mat.v[c*4+k];r[k]=x;dst.v[i*5+k]=x;}dst.v[i*5+4]=r[0]+r[1];}
