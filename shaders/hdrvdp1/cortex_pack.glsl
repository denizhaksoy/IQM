#version 450

layout(local_size_x = 256) in;

layout(std430, binding = 0) readonly buffer Input {
    float values[];
} src;

layout(std430, binding = 1) writeonly buffer Spectrum {
    dvec2 values[];
} dst;

layout(push_constant) uniform Parameters {
    uint count;
} params;

void main() {
    uint i = (gl_GlobalInvocationID.x + gl_GlobalInvocationID.y * gl_NumWorkGroups.x * gl_WorkGroupSize.x);

    if (i >= params.count)
        return;

    dst.values[i] = dvec2(src.values[i], 0.0);
}