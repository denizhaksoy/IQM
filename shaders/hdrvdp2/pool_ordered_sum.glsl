#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=1) in;
layout(set=0,binding=0,std430) readonly buffer Input {double v[];} src;
layout(set=0,binding=1,std430) buffer Stats {double v[];} stats;
layout(push_constant) uniform Push {uint n;uint offset;uint count;uint enabled;} pc;
void main(){
 precise double s=pc.offset==0u?0.0LF:stats.v[0];
 uint end=pc.offset+pc.count,i=pc.offset;
 // Several independent loads but deliberately sequential rounded additions.
 for(;i+7u<end;i+=8u){
  double a=src.v[i],b=src.v[i+1u],c=src.v[i+2u],d=src.v[i+3u];
  double e=src.v[i+4u],f=src.v[i+5u],g=src.v[i+6u],h=src.v[i+7u];
  s=s+a;s=s+b;s=s+c;s=s+d;s=s+e;s=s+f;s=s+g;s=s+h;
 }
 for(;i<end;++i)s=s+src.v[i];
 stats.v[0]=s;
 if(end==pc.n){
  precise double factor=pc.enabled!=0u?s/(stats.v[1]+1e-12LF):1.0LF;
  stats.v[2]=factor;
 }
}
