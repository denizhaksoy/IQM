#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Resized {double v[];} src;
layout(std430,binding=1) readonly buffer Model {double v[];} model;
layout(std430,binding=2) readonly buffer LUT {double v[];} lut;
layout(std430,binding=3) writeonly buffer Log {double v[];} logband;
layout(std430,binding=4) writeonly buffer Sensitivity {double v[];} csf;
layout(std430,binding=5) writeonly buffer Noise {double v[];} noise;
layout(push_constant) uniform Push {uint n,base,x,y;} p;
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=p.n)return;
 double x=clamp(src.v[i],model.v[30],model.v[285]);uint lo=0u,hi=255u;
 while(hi-lo>1u){uint mid=(lo+hi)/2u;if(x<model.v[30u+mid])hi=mid;else lo=mid;}
 precise double slope=(lut.v[hi]-lut.v[lo])/(model.v[30u+hi]-model.v[30u+lo]);
 precise double s=slope*(x-model.v[30u+lo])+lut.v[lo];
 logband.v[i]=x;csf.v[i]=s;noise.v[i]=p.base!=0u?1.0LF:1.0LF/s;
}
