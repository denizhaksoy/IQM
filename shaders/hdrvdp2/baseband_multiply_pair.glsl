#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) buffer Spectrum {dvec2 v[];} spec;
layout(std430,binding=1) readonly buffer Filter {double v[];} filt;
layout(push_constant) uniform Push {uint plane,x,y,z;} p;
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 if(i>=2u*p.plane)return;
 precise dvec2 v=spec.v[i]*filt.v[i];spec.v[i]=v;
}
