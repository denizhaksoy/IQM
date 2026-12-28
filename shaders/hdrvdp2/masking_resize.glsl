#version 450
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Input {double v[];};
layout(std430,binding=1) writeonly buffer Output {double o[];};
layout(push_constant) uniform Push {uint w;uint h;uint dw;uint dh;} p;
int sym(int x,int n){while(x<0||x>=n){if(x<0)x=-x-1;else x=2*n-1-x;}return x;}
double weight(double delta,double a){precise double x=abs(delta*a);precise double x2=x*x;precise double x3=x2*x;precise double lo=1.5LF*x3-2.5LF*x2+1.0LF;precise double hi=-0.5LF*x3+2.5LF*x2-4.0LF*x+2.0LF;precise double w=lo*(x<=1.0LF?1.0LF:0.0LF)+hi*((x>1.0LF&&x<=2.0LF)?1.0LF:0.0LF);return a*w;}
double horizontal(uint row,uint col){if(p.w==p.dw)return v[row*p.w+col];precise double s=double(p.dw)/double(p.w);precise double a=min(s,1.0LF);precise double q=(0.5LF+(1.0LF/s)/2.0LF)+double(col)/s;int base=int(floor(q));precise double dz=q-double(base);int pad=int(ceil(2.0LF/a))+2;precise double sum=0.0LF,sw=0.0LF;for(int j=1-pad;j<=pad;j++){precise double w=weight(double(j)-dz,a);sw+=w;sum+=v[row*p.w+uint(sym(base+j-1,int(p.w)))]*w;}return sum/(sw==0.0LF?1.0LF:sw);}
void main(){uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256+gl_LocalInvocationID.x;if(i>=p.dw*p.dh)return;uint col=i%p.dw,row=i/p.dw;if(p.h==p.dh){o[i]=horizontal(row,col);return;}precise double s=double(p.dh)/double(p.h);precise double a=min(s,1.0LF);precise double q=(0.5LF+(1.0LF/s)/2.0LF)+double(row)/s;int base=int(floor(q));precise double dz=q-double(base);int pad=int(ceil(2.0LF/a))+2;precise double sum=0.0LF,sw=0.0LF;for(int j=1-pad;j<=pad;j++){precise double w=weight(double(j)-dz,a);sw+=w;precise double val=horizontal(uint(sym(base+j-1,int(p.h))),col);sum+=val*w;}o[i]=sum/(sw==0.0LF?1.0LF:sw);}
