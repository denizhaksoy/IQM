#pragma once
#include <IQM/hdrvdp_common/resident_graph.h>
namespace IQM::HDRVDP {
struct HDR2PyramidInput {
    uint32_t width{},height{},levels{};
    BufferView responsePair; // row-major FP64 test and reference photoreceptor responses interleaved
    std::array<BufferView,7> filters; // hi0, lo0, lo, b0..b3
};
struct HDR2PyramidBand {
    uint32_t width{},height{};
    BufferView pair;
};
std::vector<HDR2PyramidBand> recordHDR2Pyramid(ResidentGraph&,const HDR2PyramidInput&);
}
