#version 450

layout(local_size_x = 256) in;

layout(std430, binding = 0) readonly buffer Spectrum {
    dvec2 values[];
} src;

layout(std430, binding = 1) writeonly buffer Output {
    float values[];
} dst;

layout(push_constant) uniform Parameters {
    uint count;
    uint level;
} params;

void main() {
    uint i = (gl_GlobalInvocationID.x + gl_GlobalInvocationID.y * gl_NumWorkGroups.x * gl_WorkGroupSize.x);

    if (i >= params.count)
        return;

    dst.values[params.level*params.count+i] = float(src.values[i].x);
}