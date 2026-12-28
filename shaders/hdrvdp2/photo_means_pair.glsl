#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=1) in;
layout(std430,binding=0) readonly buffer Column {double v[];} cols;
layout(std430,binding=1) writeonly buffer Means {double v[];} avg;
layout(push_constant) uniform Push {uint x,y,z,t;} p;
// Accumulate the low-order error separately, as in an extended sum.
void addSum(inout double hi,inout double lo,double x){
 precise double s=hi+x;
 precise double z=s-hi;
 precise double e=(hi-(s-z))+(x-z);
 precise double l=lo+e;
 hi=s;lo=l;
}
void main(){
 for(uint j=0;j<4;j++){precise double s=0.0LF,l=0.0LF;for(uint x=0;x<p.x;x++)addSum(s,l,cols.v[4u*x+j]);precise double t=s+l;avg.v[j]=t/double(p.x);}
}
