#pragma once
#include <IQM/hdrvdp_common/resident_baseband.h>
#include <IQM/hdrvdp_common/resident_csf.h>
#include <IQM/hdrvdp_common/resident_masking.h>
#include <IQM/hdrvdp_common/resident_optics.h>
#include <IQM/hdrvdp_common/resident_photoreceptor.h>
namespace IQM::HDRVDP {
enum class HDR2Encoding : uint32_t { Luminance=0,LumaDisplay=1,SRGBDisplay=2,RGB709=3,XYZ=4,Generic=5 };
struct HDR2DisplayInput {
 uint32_t width{},height{},channels{};
 HDR2Encoding encoding=HDR2Encoding::Luminance;
 BufferView decodedPair; // [pixel][channel][test,reference] double
 bool automaticSurround=false;
 BufferView explicitSurround; // c doubles; caller expands a scalar
};
struct HDR2DisplayOutput {BufferView emittedPair,surround;};
HDR2DisplayOutput recordHDR2Display(ResidentGraph&,const HDR2DisplayInput&);
struct HDR2FullInput {
 HDR2DisplayInput display;
 double pixelsPerDegree=30.0;
 bool mtf=true,masking=true,spatialPooling=true;
 ReconstructionProfile profile=ReconstructionProfile::CorrectedOctave;
 BufferView spectralMatrix,jndTable,csfModel,maskConstants,mtfSettings;
 std::array<BufferView,7> filters;
 // Static quality calibration: pf, 10 frequencies, 10 weights.
 // Derived solely from model parameters, not image values.
 std::array<double,21> quality{};
};
struct HDR2FullOutput {
 HDR2DisplayOutput display;
 HDR2OpticsOutput optics;
 HDR2PhotoreceptorOutput photo;
 HDR2BasebandOutput baseband;
 HDR2CSFOutput csf;
 std::vector<HDR2PyramidBand> pyramid;
 HDR2MaskOutput mask;
 HDR2DownstreamOutput downstream;
 uint32_t levels{};
};
uint32_t hdr2AutoPyramidLevels(uint32_t width,uint32_t height);
HDR2FullOutput recordHDR2Full(ResidentGraph&,VkPhysicalDevice,VkDevice,VkQueue,VkCommandPool,VkFence,VkCommandBuffer,const HDR2FullInput&);
}
