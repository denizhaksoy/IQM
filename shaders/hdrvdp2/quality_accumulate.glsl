#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=1) in;
layout(set=0,binding=0,std430) readonly buffer Contributions {double v[];} src;
layout(set=0,binding=1,std430) writeonly buffer Output {double v[];} dst;
layout(push_constant) uniform Push {uint channels;uint unused1;uint unused2;uint unused3;} p;
void main(){
 precise double total=0.0LF;
 for(uint k=0u;k<p.channels;++k){
  total=total+src.v[3u*k+2u];
  dst.v[k]=total;
 }
 dst.v[p.channels]=100.0LF-total;
}
