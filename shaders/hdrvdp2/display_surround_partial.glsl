#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Pair {double v[];} src;
layout(std430,binding=1) writeonly buffer Partial {double v[];} dst;
layout(push_constant) uniform Push {uint w,h,c,blocks;} p;
dvec2 twoSum(double a,double b){
 precise double s=a+b,z=s-a,t=(a-(s-z))+(b-z);
 return dvec2(s,t);
}
dvec2 ddAdd(dvec2 a,dvec2 b){
 precise dvec2 u=twoSum(a.x,b.x);
 precise double l=(a.y+b.y)+u.y;
 return twoSum(u.x,l);
}
dvec2 ddMul(dvec2 a,dvec2 b){
 precise double h=a.x*b.x;
 precise double e=fma(a.x,b.x,-h),l=(e+a.x*b.y)+a.y*b.x;
 return twoSum(h,l);
}
dvec2 ddDiv(dvec2 a,dvec2 b){
 precise double q=a.x/b.x;
 precise dvec2 r=ddAdd(a,-ddMul(b,dvec2(q,0.0LF)));
 precise double q2=(r.x+r.y)/b.x;
 return twoSum(q,q2);
}
dvec2 ddDivScalar(dvec2 a,double b){
 precise double q=a.x/b,r=fma(-q,b,a.x),q2=(r+a.y)/b;
 return twoSum(q,q2);
}
dvec2 logDD(double x){
 int e;precise double m=frexp(x,e);
 if(m<0.7071067811865475244LF){m*=2.0LF;e--;}
 precise dvec2 t=ddDiv(dvec2(m-1.0LF,0.0LF),twoSum(m,1.0LF));
 precise dvec2 t2=ddMul(t,t),a=t,s=t;
 for(int k=3;k<=39;k+=2){a=ddMul(a,t2);s=ddAdd(s,ddDivScalar(a,double(k)));}
 return ddAdd(ddMul(dvec2(double(e),0.0LF),dvec2(0.6931471805599453LF,2.3190468138462996e-17LF)),ddMul(s,dvec2(2.0LF,0.0LF)));
}
double expDD(dvec2 x){
 if(x.x < -745.1332191019411LF)return 0.0LF;
 if(x.x > 709.782712893384LF)return packDouble2x32(uvec2(0u,0x7ff00000u));
 int k=int(roundEven(x.x/0.6931471805599453LF));
 precise dvec2 r=ddAdd(x,ddMul(dvec2(-double(k),0.0LF),dvec2(0.6931471805599453LF,2.3190468138462996e-17LF)));
 precise dvec2 a=dvec2(1.0LF,0.0LF),s=a;
 for(int j=1;j<=24;j++){a=ddDivScalar(ddMul(a,r),double(j));s=ddAdd(s,a);}
 precise double ans=s.x+s.y;
 return ldexp(ans,k);
}
double pow64(double x,double y){
 if(x==0.0LF)return 0.0LF;
 if(x==1.0LF||y==0.0LF)return 1.0LF;
 return expDD(ddMul(logDD(x),dvec2(y,0.0LF)));
}

void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 if(i>=p.blocks*p.c)return;
 uint ch=i/p.blocks,k=i%p.blocks,n=p.w*p.h;
 precise dvec2 s=dvec2(0.0LF);double zero=0.0LF,invalid=0.0LF;
 // Octave reshapes to column-major n-by-c; each term uses reference only.
 for(uint j=k*256u;j<min(n,(k+1u)*256u);++j){
  uint x=j/p.h,y=j%p.h;
  double v=src.v[2u*((y*p.w+x)*p.c+ch)+1u];
  if(v==0.0LF)zero=1.0LF;
  else if(v<0.0LF||isnan(v)||isinf(v))invalid=1.0LF;
  else s=ddAdd(s,logDD(v));
 }
 dst.v[4u*i]=s.x;dst.v[4u*i+1u]=s.y;dst.v[4u*i+2u]=zero;dst.v[4u*i+3u]=invalid;
}
