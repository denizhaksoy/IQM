#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Input {float v[];} src;
layout(std430,binding=1) readonly buffer Table {float v[];} lut;
layout(std430,binding=2) writeonly buffer Output {float v[];} dst;
layout(push_constant) uniform Params {uint n; float peak; uint unused;} p;
// Round each division to FP32, not a device reciprocal approximation.
float div32(float x,float y){return float(double(x)/double(y));}
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=p.n)return;
float y=src.v[i]; precise float psi;
if(y<lut.v[0])psi=0.0;else if(y>lut.v[8191])psi=div32(8191.0,5.0);else{int l=0,r=8191;while(l+1<r){int m=(l+r)/2;if(y<lut.v[m])r=m;else l=m;}precise float a=y-lut.v[l];precise float b=lut.v[r]-lut.v[l];precise float t=div32(a,b);psi=div32(float(l)+t,5.0);}precise float scale=div32(p.peak,0.01);precise float response=div32(psi,scale);dst.v[i]=response;}
