#version 450
#extension GL_ARB_gpu_shader_fp64 : require

layout(local_size_x = 256) in;

layout(std430, binding = 0) readonly buffer Settings {
    double pixelsPerDegree;
    double a[4];
    double b[4];
} settings;

layout(std430, binding = 1) writeonly buffer Filter {
    double values[];
} dst;

layout(push_constant) uniform Parameters {
    uint width;
    uint height;
    uint enabled;
} params;

const double LN2 =
    0.693147180559945309417232121458176568LF;

double exp64(double x) {
    if (x < -745.1332191019411LF)
        return 0.0LF;

    if (x > 709.782712893384LF)
        return packDouble2x32(
            uvec2(0u, 0x7ff00000u)
        );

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

void main() {
    uint i = (gl_GlobalInvocationID.x + gl_GlobalInvocationID.y * gl_NumWorkGroups.x * gl_WorkGroupSize.x);

    if (i >= params.width * params.height)
        return;

    if (params.enabled == 0u) {
        dst.values[i] = 1.0LF;
        return;
    }

    uint x = i % params.width;
    uint y = i / params.width;

    uint hx = params.width / 2u;
    uint hy = params.height / 2u;

    // Reference FFT frequency ordering.
    uint splitX = hx + params.width % 2u;
    uint splitY = hy + params.height % 2u;

    int kx = x < splitX
        ? int(x)
        : int(x) - int(params.width);

    int ky = y < splitY
        ? int(y)
        : int(y) - int(params.height);

    precise double nyquist =
        0.5LF * settings.pixelsPerDegree;

    precise double fx = hx == 0u
        ? 0.0LF
        : double(kx) * (nyquist / double(hx));

    precise double fy = hy == 0u
        ? 0.0LF
        : double(ky) * (nyquist / double(hy));

    precise double rho =
        sqrt(fx * fx + fy * fy);

    precise double sum = 0.0LF;

    for (uint k = 0u; k < 4u; ++k) {
        precise double argument =
            -settings.b[k] * rho;

        sum = sum +
            settings.a[k] * exp64(argument);
    }

    dst.values[i] = sum;
}