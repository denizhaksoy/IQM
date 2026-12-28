#version 450

layout(local_size_x = 1) in;

layout(std430, binding = 0) readonly buffer Input {
    float values[];
} src;

layout(std430, binding = 1) writeonly buffer Adaptation {
    float luminance;
    float pupilDiameter;
    float pupilRadius;
} dst;

layout(push_constant) uniform Parameters {
    uint count;
} params;

void main() {
    precise float sum = 0.0;

    // Preserve the reference accumulation order.
    for (uint i = 0; i < params.count; ++i) {
        sum = sum + log(src.values[i]);
    }

    precise float meanLog = sum / float(params.count);
    precise float Y = exp(meanLog);

    precise float log10Y =
        log(Y) / 2.302585092994046;

    precise float argument =
        0.4 * (log10Y + 1.0);

    // Evaluate the final diameter expression in FP64
    // only where supported in a future precision profile.
    // Current HDR-VDP-1 profile uses FP32.

    precise float diameter =
        (4.9 - 3.0 * tanh(argument)) * 0.001;

    dst.luminance = Y;
    dst.pupilDiameter = diameter;
    dst.pupilRadius = diameter * 0.5;
}