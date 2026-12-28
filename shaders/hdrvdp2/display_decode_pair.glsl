#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Input {double v[];} src;
layout(std430,binding=1) writeonly buffer Output {double v[];} dst;
layout(push_constant) uniform Push {uint n,c,encoding,z;} p;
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
 if(i>=2u*p.n*p.c)return;
 if(p.encoding==4u){
  uint pix=i/(2u*p.c),channel=(i/2u)%p.c,j=i%2u,k=6u*pix+j;
  precise double X=src.v[k],Y=src.v[k+2u],Z=src.v[k+4u];
  precise double v;
  if(channel==0u){v=3.240708LF*X;v=v-1.537259LF*Y;v=v-0.498570LF*Z;}
  else if(channel==1u){v=-0.969257LF*X;v=v+1.875995LF*Y;v=v+0.041555LF*Z;}
  else {v=0.055636LF*X;v=v-0.203996LF*Y;v=v+1.057069LF*Z;}
  dst.v[i]=v;return;
 }
 precise double v=src.v[i],a=0.0LF;
 if(p.encoding==1u){a=pow64(v,2.2LF);}
 else if(p.encoding==2u){
  if(v<=0.04045LF)a=v/12.92LF;
  else {precise double b=(v+0.055LF)/1.055LF;a=pow64(b,2.4LF);}
 }else{dst.v[i]=v;return;}
 precise double o=99.0LF*a+1.0LF;dst.v[i]=o;
}
