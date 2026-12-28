#version 450
#extension GL_ARB_gpu_shader_fp64 : require

layout(local_size_x = 256) in;

layout(std430, binding = 0) readonly buffer Input {
    double values[];
} src;

layout(std430, binding = 1) writeonly buffer Output {
    double values[];
} dst;

layout(push_constant) uniform Parameters {
    uint count;
    uint encoding;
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

void main() {
    uint i = gl_GlobalInvocationID.x;

    if (i >= params.count)
        return;

    double v = src.values[i];
    precise double linearValue;

    // encoding 0: luma-display
    // encoding 1: sRGB-display

    if (params.encoding == 0u) {
        linearValue = pow64(v, 2.2LF);
    }
    else {
        if (v <= 0.04045LF) {
            linearValue = v / 12.92LF;
        }
        else {
            precise double normalized =
                (v + 0.055LF) / 1.055LF;

            linearValue = pow64(normalized, 2.4LF);
        }
    }

    precise double result =
        99.0LF * linearValue + 1.0LF;

    dst.values[i] = result;
}