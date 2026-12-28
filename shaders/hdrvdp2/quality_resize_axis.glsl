#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(set=0,binding=0,std430) readonly buffer Input {double v[];};
layout(set=0,binding=1,std430) writeonly buffer Output {double o[];};
layout(push_constant) uniform Push {uint w;uint h;uint dw;uint dh;} p;
int sym(int x,int n){while(x<0||x>=n){if(x<0)x=-x-1;else x=2*n-1-x;}return x;}
double weight(double delta,double a){precise double x=abs(delta*a);precise double x2=x*x;precise double x3=x2*x;precise double lo=1.5LF*x3-2.5LF*x2+1.0LF;precise double hi=-0.5LF*x3+2.5LF*x2-4.0LF*x+2.0LF;precise double w=lo*(x<=1.0LF?1.0LF:0.0LF)+hi*((x>1.0LF&&x<=2.0LF)?1.0LF:0.0LF);return a*w;}

void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 if(i>=p.dw*p.dh)return;
 if(p.w==p.dw&&p.h==p.dh){o[i]=v[i];return;}
 uint col=i%p.dw,row=i/p.dw;
 bool hor=p.w!=p.dw;
 uint n=hor?p.w:p.h, dn=hor?p.dw:p.dh, coord=hor?col:row;
 precise double s=double(dn)/double(n);
 precise double a=min(s,1.0LF);
 precise double q=(0.5LF+(1.0LF/s)/2.0LF)+double(coord)/s;
 int base=int(floor(q));precise double dz=q-double(base);
 int pad=int(ceil(2.0LF/a))+2;
 precise double sum=0.0LF,sw=0.0LF;
 for(int j=1-pad;j<=pad;j++){
  precise double w=weight(double(j)-dz,a);
  uint k=uint(sym(base+j-1,int(n)));
  precise double value=hor?v[row*p.w+k]:v[k*p.w+col];
  sw=sw+w;sum=sum+value*w;
 }
 o[i]=sum/(sw==0.0LF?1.0LF:sw);
}
