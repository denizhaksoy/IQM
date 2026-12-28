#version 450

layout(local_size_x = 256) in;

layout(std430, binding = 0) buffer Spectrum {
    dvec2 values[];
} spectrum;

layout(std430, binding = 1) readonly buffer Filter {
    float values[];
} otf;

layout(push_constant) uniform Parameters {
    uint width;
    uint height;
} params;

void main() {
    uint i = (gl_GlobalInvocationID.x + gl_GlobalInvocationID.y * gl_NumWorkGroups.x * gl_WorkGroupSize.x);

    if (i >= params.width * params.height)
        return;

    uint x = i % params.width;
    uint y = i / params.width;

    uint fx = min(x, params.width - x);
    uint fy = min(y, params.height - y);

    uint fw = params.width / 2u + 1u;

    float filterValue = otf.values[fy * fw + fx];

    spectrum.values[i] =
        spectrum.values[i] * double(filterValue);
}