#pragma once
#include <filesystem>
#include <fstream>
#include <sstream>
#include <stdexcept>
#include <cstdint>
#include <vector>
#include <cmath>
#include <bit>
#include <algorithm>
#include <limits>
namespace IQM::HDRVDP {
struct PFM { uint32_t w{},h{},channels{}; std::vector<float> samples; };
// Canonical PFM, unit scale, little endian, bottom-to-top on disk.
inline PFM readPFM(const std::filesystem::path& path) {
    static_assert(std::endian::native==std::endian::little);
    std::ifstream f(path,std::ios::binary);
    if(!f)throw std::runtime_error("Cannot open PFM: "+path.string());
    std::string magic,dims,scale,extra;
    auto line=[&](std::string& s){
        if(!std::getline(f,s)||s.size()>1024)throw std::runtime_error("Invalid PFM header");
        if(!s.empty()&&s.back()=='\r')s.pop_back();
    };
    line(magic);line(dims);line(scale);
    PFM img;img.channels=magic=="Pf"?1:magic=="PF"?3:0;
    uint64_t w=0,h=0;std::istringstream ds(dims),ss(scale);double sc=0;
    if(!img.channels||!(ds>>w>>h)||(ds>>extra)||!(ss>>sc)||(ss>>extra)||sc!=-1.0||
       w<2||h<2||w>4096||h>4096||w*h>16776960ull)
        throw std::runtime_error("Expected unit-scale little-endian Pf/PF (2..4096), no comments");
    img.w=uint32_t(w);img.h=uint32_t(h);
    const size_t row=size_t(w)*img.channels;
    img.samples.resize(row*h);
    for(size_t y=h;y>0;--y){
        auto* p=img.samples.data()+(y-1)*row;
        if(!f.read(reinterpret_cast<char*>(p),std::streamsize(row*sizeof(float))))throw std::runtime_error("Truncated PFM");
        if(!std::all_of(p,p+row,[](float v){return std::isfinite(v);}))throw std::runtime_error("Non-finite PFM input");
    }
    if(f.peek()!=std::char_traits<char>::eof())throw std::runtime_error("Trailing PFM bytes");
    return img;
}
}
