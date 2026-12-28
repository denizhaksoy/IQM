#pragma once
#include <vulkan/vulkan.h>
#include <cstdint>
#include <stdexcept>
namespace IQM::HDRVDP {
// For shaders flattening X/Y workgroup coordinates; Z is always one.
inline void dispatchLinear2D(VkCommandBuffer cmd, uint32_t groups) {
    if (!groups) return;
    constexpr uint32_t limit = 65535u;
    const uint32_t x = groups < limit ? groups : limit;
    const uint32_t y = 1u + (groups - 1u) / x;
    if (y > limit) throw std::runtime_error("2D dispatch exceeds Vulkan minimum limits");
    vkCmdDispatch(cmd, x, y, 1);
}
}
