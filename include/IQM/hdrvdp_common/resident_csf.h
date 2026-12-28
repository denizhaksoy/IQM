#pragma once
#include <IQM/hdrvdp_common/resident_graph.h>
#include <IQM/hdrvdp_common/resident_pyramid.h>
namespace IQM::HDRVDP {
struct HDR2CSFInput {
    uint32_t width{},height{};
    BufferView adaptationPair; // per-pixel L_adapt test/reference, FP64
    BufferView modelTable; // six log luminance nodes, 6x4 coefficients, 256 exact logspace log-luminance nodes
    std::vector<HDR2PyramidBand> bands;
    std::vector<BufferView> parameters; // 23 FP64 per band, including band frequency
};
struct HDR2CSFOutput {
    BufferView logAdaptation;
    std::vector<BufferView> table,logAdaptationBand,sensitivity,noise;
};
HDR2CSFOutput recordHDR2CSF(ResidentGraph&,const HDR2CSFInput&);
}
