#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Parameters {double v[];} pars;
layout(std430,binding=1) readonly buffer Band {double v[];} band;
layout(std430,binding=2) writeonly buffer Rho {double v[];} rhoOut;
layout(std430,binding=3) writeonly buffer Filter {double v[];} dst;
layout(push_constant) uniform Push {uint w,h,z,t;} p;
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
double linspace64(double a,double b,uint n,uint i){
 if(n==1u)return b;
 precise double step=(b-a)/double(n-1u);
 precise double v=i<(n+1u)/2u?a+double(i)*step:b-double(n-1u-i)*step;
 return v;
}
double axisFrequency(uint i,uint n,double nyquist){
 uint halfN=n/2u;precise double step=nyquist/double(halfN);
 return i<halfN?linspace64(0.0LF,nyquist-step,halfN,i):linspace64(-nyquist,-step,halfN,i-halfN);
}
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;
 uint plane=p.w*p.h;if(i>=plane)return;
 precise double ppd=(band.v[2]*2.0LF)*sqrt(2.0LF);
 precise double nyquist=0.5LF*ppd;
 precise double fx=axisFrequency(i%p.w,p.w,nyquist),fy=axisFrequency(i/p.w,p.h,nyquist);
 precise double rho=sqrt(fx*fx+fy*fy);
 rhoOut.v[i]=rho;
 precise double t=rho/7.0LF,z=-(t*t);
 precise double u=t>9.0LF?1.0LF:1.0LF-expDD(dvec2(z,0.0LF));
 for(uint j=0u;j<2u;++j){
  uint k=4u*j;double result=0.0LF;
  // Match hdrvdp_ncsf expression order, including reciprocal and multiplication.
  if(u>0.0LF){
   precise double a=1.0LF+pow64(pars.v[k]*rho,pars.v[k+1u]);
   precise double den=pow64(u,pars.v[k+2u]);
   precise double root=sqrt(a/den);
   precise double v=pars.v[k+3u]/root;result=v;
  }
  dst.v[j*plane+i]=result;
 }
}
