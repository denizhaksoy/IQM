#version 450

layout(local_size_x = 256) in;

layout(std430, binding = 0) readonly buffer Adaptation {
    float luminance;
    float pupilDiameter;
    float pupilRadius;
} adaptation;

layout(std430, binding = 1) writeonly buffer Filter {
    float values[];
} dst;

layout(push_constant) uniform Parameters {
    uint width;
    uint height;
    float pixelsPerDegree;
} params;

float deeley(float frequency, float pupilMM) {
    precise float scale = 20.9 - 2.1 * pupilMM;
    precise float exponent = 1.3 - 0.07 * pupilMM;

    return exp(-pow(frequency / scale, exponent));
}

void main() {
    uint fw = params.width / 2u + 1u;
    uint fh = params.height / 2u + 1u;

    uint i = (gl_GlobalInvocationID.x + gl_GlobalInvocationID.y * gl_NumWorkGroups.x * gl_WorkGroupSize.x);

    if (i >= fw * fh)
        return;

    uint x = i % fw;
    uint y = i / fw;

    precise float sx = 0.5 / float(fw);
    precise float sy = 0.5 / float(fh);

    precise float dx = float(x) * sx;
    precise float dy = float(y) * sy;

    precise float rho =
        params.pixelsPerDegree *
        sqrt(dx * dx + dy * dy);

    precise float pupilMM =
        adaptation.pupilDiameter * 1000.0;

    // The reference replaces DC with the larger
    // of the two adjacent axial frequencies.

    precise float normalization = max(
        deeley(params.pixelsPerDegree * sx, pupilMM),
        deeley(params.pixelsPerDegree * sy, pupilMM)
    );

    if (i == 0u) {
        dst.values[i] = 1.0;
    }
    else {
        dst.values[i] =
            deeley(rho, pupilMM) / normalization;
    }
}