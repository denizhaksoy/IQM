#version 450
#extension GL_ARB_gpu_shader_fp64 : require

layout(local_size_x = 256) in;

layout(std430, binding = 0) readonly buffer Input {
    double values[];
} src;

layout(std430, binding = 1) writeonly buffer Spectrum {
    dvec2 values[];
} dst;

layout(std430, binding = 2) readonly buffer Surround {
    double values[];
} surround;

layout(push_constant) uniform Parameters {
    uint width;
    uint height;
    uint paddedWidth;
    uint paddedHeight;
    uint channels;
} params;

void main() {
    uint i = (gl_GlobalInvocationID.x + gl_GlobalInvocationID.y * gl_NumWorkGroups.x * gl_WorkGroupSize.x);

    uint plane =
        params.paddedWidth * params.paddedHeight;

    if (i >= plane * params.channels)
        return;

    uint c = i / plane;
    uint p = i % plane;

    uint x = p % params.paddedWidth;
    uint y = p / params.paddedWidth;

    double v = surround.values[c];

    if (x < params.width && y < params.height) {
        uint j = (y * params.width + x)
            * params.channels + c;

        v = src.values[j];
    }

    dst.values[i] = dvec2(v, 0.0LF);
}