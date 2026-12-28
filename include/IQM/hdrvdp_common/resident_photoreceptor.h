#pragma once
#include <IQM/hdrvdp_common/resident_graph.h>
namespace IQM::HDRVDP {
struct HDR2PhotoreceptorInput {
 uint32_t width{},height{},channels{};
 BufferView opticalPair; // [pixel][channel][test,reference], linear optical input
 BufferView spectralMatrix; // [channel][L,M,S,R]
 BufferView jndTable; // [cone: axis, values][rod: axis, values]
};
struct HDR2PhotoreceptorOutput {
 BufferView lmsr,adaptationPair,jnd,columns,means,centered,responsePair;
};
HDR2PhotoreceptorOutput recordHDR2Photoreceptor(ResidentGraph&,const HDR2PhotoreceptorInput&);
}
