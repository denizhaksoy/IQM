#version 450

layout(local_size_x = 256) in;

layout(std430, binding = 0) readonly buffer Input {
    float values[];
} src;

layout(std430, binding = 1) writeonly buffer PartialMin {
    float values[];
} dstMin;

layout(std430, binding = 2) writeonly buffer PartialMax {
    float values[];
} dstMax;

layout(push_constant) uniform Parameters {
    uint count;
} params;

shared float minimums[256];
shared float maximums[256];

void main() {
    uint lid = gl_LocalInvocationID.x;
    uint i = gl_GlobalInvocationID.x;

    float lo = 1e12;
    float hi = -1.0;

    if (i < params.count) {
        float v = src.values[i];

        if (!isnan(v) && !isinf(v)) {
            if (v > 0.0)
                lo = min(lo, v);

            hi = max(hi, v);
        }
    }

    minimums[lid] = lo;
    maximums[lid] = hi;

    barrier();

    for (uint stride = 128; stride > 0; stride >>= 1) {
        if (lid < stride) {
            minimums[lid] = min(
                minimums[lid], minimums[lid + stride]);

            maximums[lid] = max(
                maximums[lid], maximums[lid + stride]);
        }

        barrier();
    }

    if (lid == 0) {
        dstMin.values[gl_WorkGroupID.x] = minimums[0];
        dstMax.values[gl_WorkGroupID.x] = maximums[0];
    }
}