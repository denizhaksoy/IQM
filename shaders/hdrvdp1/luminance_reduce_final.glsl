#version 450

layout(local_size_x = 256) in;

layout(std430, binding = 0) readonly buffer PartialMin {
    float values[];
} srcMin;

layout(std430, binding = 1) readonly buffer PartialMax {
    float values[];
} srcMax;

layout(std430, binding = 2) writeonly buffer Statistics {
    float minPositive;
    float maxNonInf;
} stats;

layout(push_constant) uniform Parameters {
    uint count;
} params;

shared float minimums[256];
shared float maximums[256];

void main() {
    uint lid = gl_LocalInvocationID.x;

    float lo = 1e12;
    float hi = -1.0;

    for (uint i = lid; i < params.count; i += 256) {
        lo = min(lo, srcMin.values[i]);
        hi = max(hi, srcMax.values[i]);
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
        stats.minPositive = minimums[0];
        stats.maxNonInf = maximums[0];
    }
}