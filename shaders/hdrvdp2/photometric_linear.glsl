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
    uint pixels;
    uint channels;
    uint encoding;
} params;

// encoding 0: absolute luminance
// encoding 1: linear RGB BT.709
// encoding 2: absolute XYZ -> RGB
// encoding 3: generic spectral channels

void main() {
    uint i = gl_GlobalInvocationID.x;

    if (i >= params.pixels)
        return;

    uint base = i * params.channels;

    if (params.encoding == 2u) {
        double X = src.values[base];
        double Y = src.values[base + 1u];
        double Z = src.values[base + 2u];

        precise double R =
            3.240708LF * X -
            1.537259LF * Y -
            0.498570LF * Z;

        precise double G =
            -0.969257LF * X +
            1.875995LF * Y +
            0.041555LF * Z;

        precise double B =
            0.055636LF * X -
            0.203996LF * Y +
            1.057069LF * Z;

        dst.values[base] = R;
        dst.values[base + 1u] = G;
        dst.values[base + 2u] = B;
    }
    else {
        for (uint c = 0; c < params.channels; ++c)
            dst.values[base + c] = src.values[base + c];
    }
}