#version 450
layout(local_size_x=1) in;
layout(std430,binding=0) writeonly buffer C {float v[];} dst;
layout(push_constant) uniform P {uint w;uint h;} p;
void main(){
 precise float dx=0.0,dy=0.0;precise float sx=0.5/float(p.w),sy=0.5/float(p.h);
 for(uint x=0u;x<p.w;++x){dst.v[x]=dx;dx=dx+sx;}
 for(uint y=0u;y<p.h;++y){dst.v[p.w+y]=dy;dy=dy+sy;}
}
