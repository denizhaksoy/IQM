#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=1) in;
layout(std430,binding=0) readonly buffer Partial {double v[];} src;
layout(std430,binding=1) writeonly buffer Means {double v[];} dst;
layout(push_constant) uniform Push {uint n,m,na,nb;} p;
void addSum(inout double hi,inout double lo,double x){
 precise double s=hi+x,z=s-hi,e=(hi-(s-z))+(x-z),l=lo+e;hi=s;lo=l;
}
void main(){
 precise double st=0.0LF,lt=0.0LF,sr=0.0LF,lr=0.0LF,s=0.0LF,l=0.0LF;
 for(uint i=0u;i<p.na;++i){addSum(st,lt,src.v[2u*i]);addSum(sr,lr,src.v[2u*i+1u]);}
 for(uint i=0u;i<p.nb;++i)addSum(s,l,src.v[2u*p.na+i]);
 dst.v[0]=(st+lt)/double(p.n);dst.v[1]=(sr+lr)/double(p.n);dst.v[2]=(s+l)/double(p.m);
}
