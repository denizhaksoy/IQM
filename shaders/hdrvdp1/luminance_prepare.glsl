#version 450

layout(local_size_x = 256) in;

layout(std430, binding = 0) readonly buffer Input {
    float values[];
} src;

layout(std430, binding = 1) readonly buffer Statistics {
    float minPositive;
    float maxNonInf;
} stats;

layout(std430, binding = 2) writeonly buffer Output {
    float values[];
} dst;

layout(push_constant) uniform Parameters {
    uint count;
    float multiplyLum;
} params;

void main() {
    uint i = gl_GlobalInvocationID.x;

    if (i >= params.count)
        return;

    float v = src.values[i];

    if (isnan(v) || v <= 0.0) {
        v = stats.minPositive;
    }
    else if (isinf(v)) {
        v = stats.maxNonInf;
    }

    if (params.multiplyLum != 1.0)
        v *= params.multiplyLum;

    dst.values[i] = v;
}