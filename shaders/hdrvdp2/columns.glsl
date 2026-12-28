#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(push_constant) uniform Params {uint w;uint h;uint n;} pc;
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input {double v[];} src;
layout(set=0,binding=1,std430) writeonly buffer Columns {double v[];} cols;
void main(){uint x=gl_GlobalInvocationID.x;if(x>=pc.w)return;precise double c=0.0LF;precise double r=0.0LF;for(uint y=0;y<pc.h;y++){uint i=3u*(y*pc.w+x);precise double s=src.v[i]+src.v[i+1];c=c+s;r=r+src.v[i+2];}cols.v[2*x]=c/double(pc.h);cols.v[2*x+1]=r/double(pc.h);}
