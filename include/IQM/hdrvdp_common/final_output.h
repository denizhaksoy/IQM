#pragma once
#include <IQM/hdrvdp_common/resident_hdrvdp2.h>
#include <array>
#include <limits>
#include <memory>
#include <stdexcept>

namespace IQM::HDRVDP {

// Views into buffers owned by ResidentGraph, plus ownership of both FFT plans.
// Keep this result, graph and inputs alive until GPU submission completes.
// No CPU metric calculation or readback.
// Serialized as FP64: Q, P_det, C_max, [C_map,p_map] for every row-major pixel.
struct HDR2FinalOutput {
    std::array<BufferRegion, 4> regions;
    uint32_t levels;
    std::array<std::shared_ptr<void>, 2> fftLifetimes{};
};
inline HDR2FinalOutput hdr2FinalRegions(const HDR2DownstreamOutput& out,
                                       uint32_t width, uint32_t height,
                                       uint32_t levels) {
    constexpr VkDeviceSize d = sizeof(double);
    const VkDeviceSize pixels = VkDeviceSize(width) * VkDeviceSize(height);
    if (!pixels || pixels > (std::numeric_limits<VkDeviceSize>::max() - 3*d)/(2*d))
        throw std::invalid_argument("Invalid HDR-VDP-2 output dimensions");
    const auto q = out.qualityScores;
    const auto s = out.finalScalars;
    const auto maps = out.maps;
    if (!q.buffer || q.bytes < d || q.bytes % d ||
        !s.buffer || s.bytes != 2*d ||
        !maps.buffer || maps.bytes != pixels*2*d)
        throw std::runtime_error("Unexpected HDR-VDP-2 final buffer layout");
    return {{{{q, q.bytes-d, d}, {s, d, d}, {s, 0, d},
              {maps, 0, maps.bytes}}}, levels};
}
inline HDR2FinalOutput recordHDR2Final(ResidentGraph& graph, VkPhysicalDevice physical,
                                      VkDevice device, VkQueue queue, VkCommandPool pool,
                                      VkFence fence, VkCommandBuffer cmd,
                                      const HDR2FullInput& input) {
    const auto out = recordHDR2Full(graph, physical, device, queue, pool, fence, cmd, input);
    auto final = hdr2FinalRegions(out.downstream, input.display.width, input.display.height, out.levels);
    final.fftLifetimes = {out.optics.fftLifetime, out.baseband.fftLifetime};
    return final;
}
}
