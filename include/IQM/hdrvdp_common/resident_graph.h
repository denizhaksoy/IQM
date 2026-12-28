#pragma once
#include <vulkan/vulkan.h>
#include <array>
#include <cstdint>
#include <filesystem>
#include <memory>
#include <span>
#include <string>
#include <vector>

namespace IQM::HDRVDP {

// Device-resident buffer with a descriptor range starting at offset zero.
// A caller-owned buffer must remain alive through GPU completion.
struct BufferView { VkBuffer buffer{}; VkDeviceSize bytes{}; };
struct BufferRegion { BufferView view; VkDeviceSize offset{}, bytes{}; };
using Push4 = std::array<uint32_t,4>;

class ResidentGraph final {
public:
    // The caller begins/ends/submits the command buffer. Graph owns scratch,
    // descriptors and pipelines; keep it alive until GPU completion.
    ResidentGraph(VkPhysicalDevice, VkDevice, VkCommandBuffer,
                  std::filesystem::path shaderDirectory);
    ~ResidentGraph();
    ResidentGraph(const ResidentGraph&) = delete;
    ResidentGraph& operator=(const ResidentGraph&) = delete;
    BufferView allocate(VkDeviceSize bytes);
    // Initial parameters/decoded input only. Resident stage chaining uses
    // BufferView directly, never maps device memory.
    BufferView upload(std::span<const char> bytes);
    void transferToCompute();
    void computeToTransfer();
    void computeBarrier();
    void dispatch(const std::string& shader, std::span<const BufferView>,
                  uint32_t groups, const Push4&);
    void copy(BufferRegion source, BufferView destination, VkDeviceSize destOffset);
private:
    struct Impl;
    std::unique_ptr<Impl> impl_;
};

struct HDR1DownstreamInput {
    uint32_t pixels{}, bands{};
    bool absoluteFix = true;
    BufferView contrastThreshold; // [band][pixel][contrast,threshold] fp32
    BufferView slope;             // one fp32
    BufferView rawPair;           // [pixel][test,reference] fp32
};
struct HDR1DownstreamOutput {
    BufferRegion probabilityBeforeFix;
    BufferView finalMap;
};
HDR1DownstreamOutput recordHDR1Downstream(ResidentGraph&, const HDR1DownstreamInput&);

enum class ReconstructionProfile { LegacyOctave, CorrectedOctave };
struct HDR2BandInput {
    uint32_t width{}, height{};
    BufferView difference;  // row-major fp64 D
    BufferView parameters;  // 23 fp64: norm, pf, f, ten frequencies, ten weights
};
struct HDR2DownstreamInput {
    uint32_t width{}, height{}, channels{};
    BufferView imagePair; // [pixel][channel][test,reference] fp64
    std::vector<HDR2BandInput> bands; // highpass, four orientations/level, lowpass
    std::array<BufferView,7> filters; // hi0, lo0, lo, b0..b3 fp64
    ReconstructionProfile profile = ReconstructionProfile::LegacyOctave;
    bool spatialPooling = true;
};
struct HDR2DownstreamOutput {
    BufferView qualityContributions; // 3 fp64 per band
    BufferView qualityScores;        // cumulative per band, then final Q
    BufferView signedReconstruction;
    BufferView maps;                 // [pixel][C_map,P_map] fp64
    BufferView poolingStats;         // sum, max, factor
    BufferView finalScalars;         // C_max, P_det
};
HDR2DownstreamOutput recordHDR2Downstream(ResidentGraph&, const HDR2DownstreamInput&);

} // namespace IQM::HDRVDP
