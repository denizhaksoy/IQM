#version 450
#extension GL_ARB_gpu_shader_fp64 : require
layout(local_size_x=256) in;
layout(std430,binding=0) readonly buffer Pair {double v[];} pair;
layout(std430,binding=1) readonly buffer Self {double v[];} self;
layout(std430,binding=2) readonly buffer Sum {double v[];} xo;
layout(std430,binding=3) readonly buffer Prev {double v[];} prev;
layout(std430,binding=4) readonly buffer Next {double v[];} next;
layout(std430,binding=5) readonly buffer Noise {double v[];} noise;
layout(std430,binding=6) readonly buffer Table {double v[];} table;
layout(std430,binding=7) writeonly buffer Out {double v[];} dst;
layout(push_constant) uniform Push {uint n,band,flags,reserved;} pc;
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
void main(){
 uint i=(gl_WorkGroupID.y*gl_NumWorkGroups.x+gl_WorkGroupID.x)*256u+gl_LocalInvocationID.x;if(i>=pc.n)return;
 double norm=double(1u<<pc.band);double n=(pc.flags&4u)!=0u?1.0LF:noise.v[i];
 double p=table.v[0],q=table.v[1];
 precise double diff=pair.v[2u*i]-pair.v[2u*i+1u];
 precise double ex=sign(diff)*pow64(abs(diff/norm),p)*norm;
 precise double xn=0.0LF;if((pc.flags&1u)!=0u)xn=max(prev.v[i],0.0LF)/(norm/2.0LF);
 if((pc.flags&2u)!=0u)xn=xn+max(next.v[i],0.0LF)/(norm*2.0LF);
 precise double cross=max(xo.v[i]-self.v[i],0.0LF),mask=0.0LF,D=0.0LF;
 if((pc.flags&8u)!=0u){
  mask=norm*(table.v[2]*pow64(self.v[i]/n/norm,q)+table.v[3]*pow64(cross/n/norm,q)+table.v[4]*pow64(xn/n,q));
  D=ex/sqrt(pow64(n,2.0LF*p)+mask*mask);
 }else D=ex/pow64(n,p);
 dst.v[5u*i]=xn;dst.v[5u*i+1u]=ex;dst.v[5u*i+2u]=cross;dst.v[5u*i+3u]=mask;dst.v[5u*i+4u]=D;
}
