#pragma once
#include <IQM/hdrvdp_common/resident_graph.h>
#include <IQM/hdrvdp_common/resident_fft2d.h>
#include <array>
#include <bit>
#include <initializer_list>
#include <memory>
#include <vector>

namespace IQM::HDRVDP {
struct HDR1FullOutput {
    // All FFT applications must remain alive through GPU completion.
    std::vector<std::unique_ptr<ResidentFFT2D>> fftOwners;
    std::array<BufferView,2> optics, photoreceptor, csf;
    BufferView contrastThreshold, finalMap;
    BufferRegion channelProbabilities, probabilityBeforeFix;
};
inline HDR1FullOutput recordHDR1Full(
    ResidentGraph& g,VkPhysicalDevice physical,VkDevice device,VkQueue queue,
    VkCommandPool pool,VkFence fence,VkCommandBuffer cmd,uint32_t w,uint32_t h,
    BufferView target,BufferView reference,BufferView lut) {
    const uint32_t n=w*h, ng=(n+255)/256, fw=w/2+1, fh=h/2+1;
    const uint32_t fg=(fw*fh+255)/256, cg=(fw*h+255)/256;
    const VkDeviceSize bytes=4ull*n;
    const auto bits=[](float v){return std::bit_cast<uint32_t>(v);};
    constexpr float ppd=29.787708282470703f;
    constexpr float peak=.006f,maskSlope=1.f,psychometricSlope=3.5f;
    HDR1FullOutput out{};
    auto run=[&](const char* name,std::initializer_list<BufferView> buffers,uint32_t groups,Push4 push){
        g.dispatch(name,{buffers.begin(),buffers.size()},groups,push);
    };
    auto alloc=[&](uint64_t size){return g.allocate(size);};
    auto plan=[&](BufferView b,FFTPrecision p)->ResidentFFT2D& {
        out.fftOwners.push_back(std::make_unique<ResidentFFT2D>(physical,device,queue,pool,fence,b.buffer,w,h,p,1));
        return *out.fftOwners.back();
    };
    auto forward=[&](ResidentFFT2D& f){g.computeBarrier();f.forward(cmd);g.computeBarrier();};
    auto inverse=[&](ResidentFFT2D& f){g.computeBarrier();f.inverse(cmd);g.computeBarrier();};
    // FP64 FFT workspace for optics and six CSF responses, two retained
    // cortex spectra plus inverse workspace; FP64 phase uncertainty workspace.
    auto scratch=alloc(4*bytes),cortexT=alloc(4*bytes),cortexR=alloc(4*bytes),
         cortexWork=alloc(4*bytes),maskSpec=alloc(4*bytes),maskWork=alloc(4*bytes);
    auto& fft=plan(scratch,FFTPrecision::Float64);
    auto& fftT=plan(cortexT,FFTPrecision::Float64);
    auto& fftR=plan(cortexR,FFTPrecision::Float64);
    auto& invC=plan(cortexWork,FFTPrecision::Float64);
    auto& fftM=plan(maskSpec,FFTPrecision::Float64);
    auto& invM=plan(maskWork,FFTPrecision::Float64);
    const auto count=Push4{n,0,0,0}, dims=Push4{w,h,0,0};
    auto mins=alloc(4ull*ng),maxs=alloc(4ull*ng),stats=alloc(8);
    std::array<BufferView,2> prepared={alloc(bytes),alloc(bytes)}, raw={target,reference};
    auto rawPair=alloc(2*bytes),adapt=alloc(12),otf=alloc(4ull*fw*fh);
    g.transferToCompute();
    for(unsigned i=0;i<2;++i){
        run("luminance_reduce",{raw[i],mins,maxs},ng,count);
        run("luminance_reduce_final",{mins,maxs,stats},1,{ng,0,0,0});
        run("luminance_prepare",{raw[i],stats,prepared[i]},ng,{n,bits(1.f),0,0});
    }
    run("pair_pack",{prepared[0],prepared[1],rawPair},ng,count);
    run("global_adaptation",{prepared[1],adapt},1,count);
    auto opticalCoords=alloc(4ull*(fw+fh));
    run("otf_coords",{opticalCoords},1,{fw,fh,0,0});
    run("otf_deeley",{adapt,otf,opticalCoords},fg,{w,h,bits(ppd),0});
    for(unsigned i=0;i<2;++i){
        out.optics[i]=alloc(bytes);
        run("optical_pack",{prepared[i],scratch},ng,count);
        forward(fft);run("optical_multiply",{scratch,otf},ng,dims);inverse(fft);
        run("optical_extract",{scratch,out.optics[i]},ng,count);
        out.photoreceptor[i]=alloc(bytes);
        run("photoreceptor",{out.optics[i],lut,out.photoreceptor[i]},ng,{n,bits(peak),0,0});
    }
    // Reference's original OTF is also used to correct the CSF. Adaptation
    // interpolation uses the post-optics reference, never the target.
    auto csfCoords=alloc(4ull*(fw+fh)),csfRaw=alloc(4ull*fw*fh),
         csfCols=alloc(4ull*fw),csfMax=alloc(4),csfCorrected=alloc(4ull*fw*fh),
         csfStack=alloc(7*bytes);
    run("csf_coords",{csfCoords},1,{fw,fh,0,0});
    run("csf_adaptation_pack",{out.optics[1],csfStack},ng,count);
    constexpr float levels[]={.001f,.01f,.1f,1.f,10.f,100.f};
    for(unsigned i=0;i<2;++i){
        out.csf[i]=alloc(bytes);
        for(unsigned k=0;k<6;++k){
            const auto p=Push4{fw,fh,bits(levels[k]),0};
            run("csf_daly",{csfCoords,csfRaw},fg,p);
            run("csf_maxcols",{csfRaw,csfCols},(fw+255)/256,p);
            run("csf_maxfinal",{csfCols,csfMax},1,p);
            run("csf_correct",{csfRaw,csfMax,otf,csfCorrected},fg,p);
            run("csf_pack",{out.photoreceptor[i],scratch},ng,count);
            forward(fft);run("csf_multiply",{scratch,csfCorrected},ng,dims);inverse(fft);
            run("csf_extract",{scratch,csfStack},ng,{n,k,0,0});
        }
        run("csf_interpolate",{csfStack,out.csf[i]},ng,count);
    }
    // Watson cortex: one low-pass and six orientations on five bands,
    // processed in the exact reference accumulation order.
    auto coords=alloc(4ull*(fw+h)),dom=alloc(8ull*fw*h),fan=alloc(8ull*fw*h);
    auto bandT=alloc(bytes),bandR=alloc(bytes),threshold=alloc(bytes),maskStack=alloc(3*bytes);
    out.contrastThreshold=alloc(62*bytes);
    run("cortex_coords",{coords},1,{fw,h,0,0});
    run("cortex_pack",{out.csf[0],cortexT},ng,count);forward(fftT);
    run("cortex_pack",{out.csf[1],cortexR},ng,count);forward(fftR);
    uint32_t idx=0;
    for(int band=6;band>=1;--band){
        run("cortex_filters",{coords,dom},cg,{fw,h,bits(float(band)),0});
        for(int orient=1;orient<=(band==6?1:6);++orient){
            const uint32_t useFan=band!=6;
            // Bind an initialized filter even for the low pass.
            if(useFan)run("cortex_filters",{coords,fan},cg,{fw,h,bits(float(orient+6)),0});
            const auto angular=useFan?fan:dom;
            run("cortex_multiply",{cortexT,dom,angular,cortexWork},ng,{w,h,useFan,0});inverse(invC);
            run("cortex_extract",{cortexWork,bandT},ng,count);
            run("cortex_multiply",{cortexR,dom,angular,cortexWork},ng,{w,h,useFan,0});inverse(invC);
            run("cortex_extract",{cortexWork,bandR},ng,count);
            // Raw masking threshold, then mesa (radial only) phase
            // uncertainty smoothing, followed by mutual minimum.
            for(unsigned k=0;k<2;++k){
                run("masking_threshold",{k==0?bandT:bandR,threshold},ng,{n,bits(maskSlope),0,0});
                run("masking_pack",{threshold,maskSpec},ng,count);forward(fftM);
                run("masking_multiply",{maskSpec,dom,dom,maskWork},ng,dims);inverse(invM);
                run("masking_extract",{maskWork,maskStack},ng,{n,k,0,0});
            }
            run("masking_mutual",{maskStack},ng,count);
            run("band_pack",{bandT,bandR,maskStack,out.contrastThreshold},ng,{n,idx++,0,0});
        }
    }
    const auto slope=g.upload({reinterpret_cast<const char*>(&psychometricSlope),sizeof(float)});
    auto downstream=recordHDR1Downstream(g,{n,idx,true,out.contrastThreshold,slope,rawPair});
    out.finalMap=downstream.finalMap;
    out.probabilityBeforeFix=downstream.probabilityBeforeFix;
    out.channelProbabilities={downstream.probabilityBeforeFix.view,0,31*bytes};
    return out;
}
}
