#version 450
layout(local_size_x=1) in;
layout(std430,binding=0) buffer Coords {float c[];};
layout(push_constant) uniform Push {uint w;uint h;float lum;} p;
void main(){precise float dx=0.0;precise float dy=0.0;float sx=0.5/float(p.w-1);float sy=0.5/float(p.h-1);for(uint x=0;x<p.w;x++){c[x]=dx;dx+=sx;}for(uint y=0;y<p.h;y++){c[p.w+y]=dy;dy+=sy;}}
