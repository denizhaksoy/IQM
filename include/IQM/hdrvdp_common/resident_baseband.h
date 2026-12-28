#pragma once
#include <IQM/hdrvdp_common/resident_graph.h>
#include <IQM/hdrvdp_common/resident_pyramid.h>
#include <memory>
namespace IQM::HDRVDP {
struct HDR2BasebandInput {
 uint32_t width{},height{};
 BufferView adaptationPair; // FP64 test/reference L_adapt, interleaved full geometry.
 HDR2PyramidBand baseband; // unfiltered last steerable pyramid band.
 BufferView modelTable; // original CSF table as in HDR2CSFInput.
 BufferView bandParameters; // final band's 23 FP64 parameters.
};
struct HDR2BasebandOutput {
 BufferView means; // separate test/reference adaptation means; common reference BB pad.
 BufferView parameters; // two sets of four interpolated CSF parameters.
 BufferView rho; // padded FFT frequency grid.
 BufferView filters; // test then reference, plane-major.
 BufferView rawPair,filteredPair;
 std::shared_ptr<void> fftLifetime;
};
HDR2BasebandOutput recordHDR2Baseband(ResidentGraph&,VkPhysicalDevice,VkDevice,VkQueue,VkCommandPool,VkFence,VkCommandBuffer,const HDR2BasebandInput&);
}
