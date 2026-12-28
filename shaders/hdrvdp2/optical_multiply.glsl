#version 450
#extension GL_ARB_gpu_shader_fp64 : require

layout(local_size_x = 256) in;

layout(std430, binding = 0) buffer Spectrum {
    dvec2 values[];
} spectrum;

layout(std430, binding = 1) readonly buffer Filter {
    double values[];
} mtf;

layout(push_constant) uniform Parameters {
    uint plane;
    uint channels;
} params;

void main() {
    uint i = (gl_GlobalInvocationID.x + gl_GlobalInvocationID.y * gl_NumWorkGroups.x * gl_WorkGroupSize.x);

    if (i >= params.plane * params.channels)
        return;

    double filterValue =
        mtf.values[i % params.plane];

    spectrum.values[i] =
        spectrum.values[i] * filterValue;
}