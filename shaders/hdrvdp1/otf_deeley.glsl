#version 450

layout(local_size_x = 256) in;

layout(std430, binding = 0) readonly buffer Adaptation {
    float luminance;
    float pupilDiameter;
    float pupilRadius;
} adaptation;

layout(std430, binding = 1) writeonly buffer Filter {
    float values[];
} dst;

layout(push_constant) uniform Parameters {
    uint width;
    uint height;
    float pixelsPerDegree;
} params;

layout(std430,binding=2) readonly buffer C {float v[];} coords;
const double LN2 =
    0.693147180559945309417232121458176568LF;

const double SQRT_HALF =
    0.707106781186547524400844362104849039LF;

double log64(double x) {
    int exponent;
    precise double m = frexp(x, exponent);

    if (m < SQRT_HALF) {
        m = m * 2.0LF;
        exponent -= 1;
    }

    precise double z =
        (m - 1.0LF) / (m + 1.0LF);

    precise double z2 = z * z;
    precise double term = z;
    precise double sum = z;

    for (int k = 3; k <= 41; k += 2) {
        term = term * z2;
        sum = sum + term / double(k);
    }

    precise double result =
        2.0LF * sum + double(exponent) * LN2;

    return result;
}

double exp64(double x) {
    if (x < -745.1332191019411LF)
        return 0.0LF;

    if (x > 709.782712893384LF)
        return packDouble2x32(uvec2(0u, 0x7ff00000u));

    int exponent = int(roundEven(x / LN2));

    precise double r =
        x - double(exponent) * LN2;

    precise double term = 1.0LF;
    precise double sum = 1.0LF;

    for (int k = 1; k <= 24; ++k) {
        term = term * r / double(k);
        sum = sum + term;
    }

    return ldexp(sum, exponent);
}

double pow64(double x, double exponent) {
    if (x == 0.0LF)
        return 0.0LF;

    if (x < 0.0LF)
        return packDouble2x32(
            uvec2(0u, 0x7ff80000u)
        );

    precise double argument =
        exponent * log64(x);

    return exp64(argument);
}

float deeley(float freq,float pupilMM){
    precise double scale=20.9LF-2.1LF*double(pupilMM);
    precise double exponent=1.3LF-0.07LF*double(pupilMM);
    return float(exp64(-pow64(double(freq)/scale,exponent)));
}
void main(){
 uint fw=params.width/2u+1u,fh=params.height/2u+1u;
 uint i=gl_GlobalInvocationID.x+gl_GlobalInvocationID.y*gl_NumWorkGroups.x*gl_WorkGroupSize.x;
 if(i>=fw*fh)return;
 uint x=i%fw,y=i/fw;
 precise float dx=coords.v[x],dy=coords.v[fw+y];
 precise float r=params.pixelsPerDegree*sqrt(dx*dx+dy*dy);
 precise float pupilMM=adaptation.pupilDiameter*1000.0;
 precise float normalization=max(deeley(params.pixelsPerDegree*coords.v[1],pupilMM),deeley(params.pixelsPerDegree*coords.v[fw+1],pupilMM));
 dst.values[i]=i==0u?1.0:float(double(deeley(r,pupilMM))/double(normalization));
}
