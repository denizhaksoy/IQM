#version 450
#extension GL_ARB_gpu_shader_fp64 : require

layout(local_size_x = 256) in;

layout(std430, binding = 0) readonly buffer Spectrum {
    dvec2 values[];
} src;

layout(std430, binding = 1) writeonly buffer Output {
    double values[];
} dst;

layout(push_constant) uniform Parameters {
    uint width;
    uint height;
    uint paddedWidth;
    uint paddedHeight;
    uint channels;
} params;

void main() {
    uint i = (gl_GlobalInvocationID.x + gl_GlobalInvocationID.y * gl_NumWorkGroups.x * gl_WorkGroupSize.x);

    uint count =
        params.width * params.height * params.channels;

    if (i >= count)
        return;

    uint c = i % params.channels;
    uint p = i / params.channels;

    uint x = p % params.width;
    uint y = p / params.width;

    uint plane =
        params.paddedWidth * params.paddedHeight;

    uint j = c * plane + y * params.paddedWidth + x;

    double v = src.values[j].x;

    dst.values[i] =
        clamp(v, 1e-5LF, 1e10LF);
}