#version 450

layout(local_size_x = 1) in;

layout(std430, binding = 0) readonly buffer Input {
    float values[];
} src;

layout(std430, binding = 1) writeonly buffer Adaptation {
    float luminance;
    float pupilDiameter;
    float pupilRadius;
} dst;

layout(push_constant) uniform Parameters {
    uint count;
} params;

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

void main(){
    precise float sum=0.0;
    for(uint i=0u;i<params.count;++i){
        precise float z=float(log64(double(src.values[i])));
        sum=sum+z;
    }
    precise float meanLog=sum/float(params.count);
    precise float Y=float(exp64(double(meanLog)));
    precise double log10Y=log64(double(Y))/2.302585092994045684017991454684LF;
    precise double p=0.4LF*(log10Y+1.0LF);
    precise double e=exp64(2.0LF*p);
    precise double t=(e-1.0LF)/(e+1.0LF);
    precise float diameter=float((4.9LF-3.0LF*t)*0.001LF);
    dst.luminance=Y;dst.pupilDiameter=diameter;dst.pupilRadius=diameter*0.5;
}
