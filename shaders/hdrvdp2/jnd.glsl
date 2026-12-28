#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input {double v[];} src;
layout(set=0,binding=1,std430) readonly buffer Table {double v[];} lut;
layout(set=0,binding=2,std430) writeonly buffer Output {double v[];} dst;
layout(push_constant) uniform Params {uint n;uint ch;uint reserved;} pc;
double log64(double x){int e; double m=frexp(x,e); if(m<0.7071067811865475244LF){m*=2.0LF;e--; } precise double t=(m-1.0LF)/(m+1.0LF); precise double t2=t*t; precise double a=t; precise double s=t; for(int k=3;k<=41;k+=2){a=a*t2;s=s+a/double(k);} return 2.0LF*s+double(e)*0.693147180559945309417232121458LF;}
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=pc.n)return;for(uint k=0;k<3;k++){uint b=k==2?4096u:0u;uint c=k==2?3u:k;double x=clamp(src.v[i*4+c],1e-5LF,1e5LF);precise double y=log64(x)/2.302585092994045684017991454684LF;precise double t=(y-lut.v[b])/(lut.v[b+1]-lut.v[b]);int j=clamp(int(floor(t)),0,2046);precise double f=t-double(j);double a=lut.v[b+2048+uint(j)];double z=lut.v[b+2049+uint(j)];precise double r=a+f*(z-a);dst.v[i*3+k]=r;}}
