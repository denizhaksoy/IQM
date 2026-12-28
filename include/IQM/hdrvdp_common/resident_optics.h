#pragma once
#include <IQM/hdrvdp_common/resident_graph.h>
#include <memory>
namespace IQM::HDRVDP {
struct HDR2OpticsInput {
 uint32_t width{},height{},channels{};
 BufferView imagePair; // FP64 [pixel][channel][test,reference], linear emitted light.
 BufferView mtfSettings; // 9 FP64: ppd, four a, four b parameters.
 BufferView surround; // one FP64 per channel, same for test and reference.
 bool enabled=true;
};
struct HDR2OpticsOutput {
 BufferView mtf,rawPair,opticalPair;
 // Owns the FFT plan until GPU completion. Graph owns all buffers.
 std::shared_ptr<void> fftLifetime;
};
HDR2OpticsOutput recordHDR2Optics(ResidentGraph&,VkPhysicalDevice,VkDevice,VkQueue,VkCommandPool,VkFence,VkCommandBuffer,const HDR2OpticsInput&);
}
