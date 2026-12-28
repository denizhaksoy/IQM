#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(push_constant) uniform Params {uint w;uint h;uint n;} pc;
layout(local_size_x=1) in;
layout(set=0,binding=0,std430) readonly buffer Columns {double v[];} cols;
layout(set=0,binding=1,std430) writeonly buffer Means {double v[];} avg;
void main(){precise double c=0.0LF;precise double r=0.0LF;for(uint x=0;x<pc.w;x++){c=c+cols.v[2*x];r=r+cols.v[2*x+1];}avg.v[0]=c/double(pc.w);avg.v[1]=r/double(pc.w);}
