# M3E32 — First Numerical Divergence Audit

Tarih: **2026-11-25, Europe/Prague**. Repository: **IQM-hdrvdp3-wt**,
branch `feature/hdr-vdp3`, HEAD `621b611ead8d9ba69e1039861befd8e0363e1ba5`.
İncelenen koşu: `validation/phaseM3E32_20261125_215206`.
Kaynak/binary incelemesi ve mevcut dosyaların read-only analizi yapıldı.
Build, shader compile, yeni IQM/Octave koşusu, baseline/tolerance değişikliği,
stage/commit/push yapılmadı. Bu rapor ve oturum handoff kaydı dışında repository
dosyası değiştirilmedi. Eski handoff'taki hybrid teslim bilgisi güncel resident
kodun durumunu açıklamaz; aşağıdaki bulgular mevcut worktree'ye dayanır.

## 1. Sonuç ve kanıt sınırı

**En erken kanıtlanmış uyuşmazlık, masking çıkışındaki `rawDifference[b]`
buffer'ıdır. İlk hatalı hesabın masking içinde olduğu henüz kanıtlanmamıştır.**
Quality JND/SP0, mutual, CSF sensitivity/noise ve resized neighbor girdileri için
M3E32 ile eşleştirilmiş official/GPU export seti yoktur. Dolayısıyla mutual,
CSF, quality JND/SP0 veya masking aritmetiği arasından kesin kök neden seçilemez.
Reconstruction ve visibility transform, raw mismatch'in nedeni olamaz: raw
export bunlardan önce yapılır. Bunların ayrıca kendi hataları bulunabilir.

`phaseM3E29.../compare_visibility.py` yalnız raw/band/S_map/P_map sınırlarına
bakarak `FIRST_DIVERGENCE=MASKED_DIFFERENCE` yazıyor. Bu, **ilk karşılaştırılan
hatalı çıkışın etiketi**; masking girdilerinin exact olduğunu gösteren bir test
değildir. M3E32'nin `NUMERICAL_ACCEPTANCE_PASS=0` sonucu geçerlidir.

Ek önemli bulgu: M3E32, üretim runtime'ının birebir koşusu değildir. Korunan
`build-phaseA1/runtime` ile M3E32 runtime arasında iki SPIR-V farklıdır:

| Runtime asset | M3E32 SHA256 | Kaynak eşleşmesi |
|---|---|---|
| `masked_difference_single.spv` | `b130825b8870de661e5e0a207d95d7508fc05824ecc6e2900bda276c7f09ea82` | M3E31 `masked_difference_candidate.spv` ile aynı |
| `visibility_band.spv` | `9f2b7328bf5dbc1b8e971914bb6b06af2ec4f005c97d7d2ba22d45584c3c3374` | M3E31 `visibility_band_candidate.spv` ile aynı |

M3E31 yolu: `validation/phaseM3E31_20261125_215139/`. Candidate kaynakları
`powerSingle` için `nativePower`/float-pair tablo tabanlı hesap ekler; üretim
GLSL'ındaki `float(pow64(double(x),double(y)))` yolundan farklıdır. M3E32 masking
SPIR-V read-only disassembly'sinde `nativePower`, `nativePowerFarPrecise`,
`powerSingle`, FP32 ve FP64 tipleri görülüyor. Bu audit yeniden derlemediği için
yeniden source-to-binary üretim kanıtı sunmaz; mevcut candidate binary eşleşmesi
kesindir. Production source incelemesi tek başına M3E32'nin bu iki shader'ını
açıklamaz. Candidate'ler korunur; üretime taşınmış sayılmaz.

## 2. Gerçek dependency graph

Fonksiyonların kodda bulunma sırası ile veri bağımlılığı ayrıdır. Residual ve
mutual, quality SP0 çıkışından paralel dallanır; probability/Gaussian raw masking
ve reconstruction'dan **sonra** gelir. Public Q yolu probability haritasını tüketmez.

```mermaid
flowchart TD
 O[GPU optical RGB] --> L[GPU LMSR projection]
 L --> A[GPU L+M and local adaptation]
 L --> J[GPU quality JND]
 A --> J
 J --> B[GPU SP0 reference/test bands]
 B --> M[GPU mutual activity per band]
 B --> R[GPU residual FFT / argmax / frequency]
 A --> C[GPU mean adaptation log / CSF resize / LUT / sample]
 R --> C
 M --> N[GPU neighbor resize / sum]
 B --> D[GPU masked rawDifference]
 M --> D
 N --> D
 C --> D
 D --> V[GPU signed power and 2^b normalization]
 V --> S[GPU reconstruction / abs = C_map]
 S --> IS[GPU zero-padded Gaussian = integrated sensitivity]
 S --> P0[GPU initial probability]
 P0 --> LP[GPU log complement]
 LP --> G[GPU Gaussian FFT]
 G --> P[GPU exp complement = P_map]
 S --> RS[GPU robust Gaussian sensitivity]
 P --> RP[GPU robust Gaussian probability]
 IS --> MAX[GPU maximum reductions / scalar outputs]
 RS --> MAX
 RP --> MAX
 NR[Retained GPU native RGB reference/test] --> CM[GPU comparison mask / Double resize]
 D --> PT[GPU pooling terms]
 CM --> PT
 PT --> PR[GPU ordered per-band reduction]
 PR --> Q[GPU final error / Q / Q_JOD]
 Q --> OUT[12-byte final score readback / public score.json]
 L --> CJ[Separate CIVDM JND / Laplacian / CSF / probability branch]
 A --> CJ
```

`C_map` = reconstructed unintegrated sensitivity. `integratedSensitivityMap`
feeds S_max; it is **not** the C_map export. Robust Gaussian maps feed scalar
maxima; they do not replace exported C_map/P_map.

## 3. Source, descriptors, buffers ve synchronization

Satır referansları audit anındaki working tree'ye aittir. Ana orchestration:
`bin/IQM/main.cpp:131` → `bin/IQM/hdrvdp3_live_quality.cpp:10`
(`run_hdrvdp3_live_quality_cli`) → `bin/shared/hdrvdp3_single_cli.cpp`
(`run_hdrvdp3_single_cli`). `live-hybrid` CLI etiketi environment-gated resident
yolu engellemez; M3E32 `backend=vulkan-resident-quality-score` raporlar.

CSF-family dispatch ABI: `src/hdrvdp3/csf_single_gpu.cpp:25` `Kernel`,
`CSFDispatchSingle::record` dosya sonunda; `CSFKernelSingle` enum'u
`include/IQM/hdrvdp3/csf_single_gpu.h:9`. Region listesindeki sıra binding0..N
olur, storage descriptors `buffer/offset/bytes` ile bağlanır. CLI'nin `csfRegion`
helper'ı offset0/tam buffer bytes kullanır. İlgili tensors row-major'dır;
FFT spectrum column-major/x-major istisnadır.

| Transition | Production source/function ve binding sırası | Format / dispatch / sync |
|---|---|---|
| Optical → LMSR → L+M → adaptation | CLI:1358–1380; `filter_optical_rgb_resident_gpu`, `src/hdrvdp3/optical_mtf_gpu.cpp:40`; `project_rgb_single_gpu_device`; `adaptation_input_single_gpu_device`; `local_adaptation_resident_gpu`, `src/hdrvdp3/local_adapt_single_gpu.cpp:29` → `ResidentLocalAdaptation::record` | Planar FP32 RGB/LMSR; linear clamped inputs. Native resident FFT/narrowing reused. Wrappers submit/fence, tensors stay device-side. Static matrices/Gaussian coefficients still CPU-prepared. |
| Quality JND → SP0 | CLI:1415–1423; `rgb_to_jnd_response_single_gpu_device`, `src/hdrvdp3/jnd_single_gpu.cpp:501`; `build_sp0_pyramid_single_gpu`, `src/hdrvdp3/sp0_single_gpu.cpp:44`; `ResidentSP0Pyramid::record`, `sp0_resident_gpu.cpp:120` | FP32 six bands:3840×2160 twice,1920×1080,960×540,480×270,240×135; 11 SP0 dispatch/side =22. Filter upload is Double→Single. Internal compute read/write barriers between correlations. |
| SP0 → mutual | CLI:1696–1730; `ResidentMutualMaskSingle`, `src/hdrvdp3/mutual_mask_resident_gpu.cpp:19,52,78`; `hdrvdp3_mutual_single.comp` | bindings `[referenceBand,testBand,mutual]` FP32.6 dispatch. Compute→compute producer barrier before job; shader-read/write barrier after. Zero-padding3×3 activity convolution; canonical transpose/subnormal/FMA-tail handling in shader. |
| SP0 residual → frequency | CLI:1769ff; `ResidentResidualSingle::record`, `src/hdrvdp3/residual_single_gpu.cpp:87` | `[refResidual,testResidual,spectrum]`→`[spectrum,selection]`→`[selection,frequency]`.240×135 C2C VkFFT FP32 forward, DC ignored, first-tie selection; FP64 frequency. GPU barriers between prepare/FFT/argmax/frequency.20-byte metadata readback remains; CSF also receives retained GPU frequency buffer. |
| Adaptation → CSF | CLI:2046 `dispatchCsf`,2111 `resizeAxisCsf`,2172 Log,2238 Generate,2251 Sample,2265 noise Generate | Log bindings `[refAdapt,testAdapt,fullLog]` FP32; resize `[source,int32indices,f32weights,f32norm,destination]`; generate `[logInput,f64frequency,f32grid,f32LUT,f32slopes,f64noise]`; sample `[logInput,grid,LUT,slopes,sensitivity]`. Actual pure quality CSF work22 dispatch; see count caveat below. |
| Mutual → neighbor | CLI:2938–2989 `resizeNeighbor`/Neighbor | Resizes previous/next mutual with same FP32 resize ABI. Neighbor bindings `[previous,next,out]`; flags previous b>0,next b+2<6. Clamps activity ≥0. Boundaries/dummy regions controlled by flags. |
| Bands +mutual +CSF → raw | CLI:2991–3018; `MaskedDifference` mapping in `csf_single_gpu.cpp:143` | bindings `[refBand,testBand,selfActivity,neighborActivity,sensitivity,f64baseNoise,rawOutput]`; FP32 inputs/output, Double p push constant, Single q/ks/kn. M3E32 uses candidate masking SPIR-V. |
| Raw → visibility | CLI:3038–3104; `hdrvdp3_visibility_band.comp:101` and M3E31 candidate `main:428` | bindings `[raw,visibility]`; FP32 signed power, pf narrowed toSingle and bandNorm=2^b. Optional `IQM_HDRVDP3_VISIBILITY_DIAG` reads raw before transform, transformed bands after. Same raw buffer is retained for pooling. |
| Visibility → C_map | CLI:3138–3262 `reconstruct` lambda; `hdrvdp3_reconstruction.comp:39,53,77` | bindings `[input32,input64,DoubleFilter,DoubleAccumulator,DoubleOutput]`; low/orientation levels4..1, final lo0/hi0, abs.10 dispatch.380 Double coefficients; reflect1, stride2 expanded lattice, fx-outer/fy-inner sum. Coefficient count alone is not parity proof. |
| C_map → Gaussian / probability | CLI:3334 `gaussianConvolve`,3462 `probabilityTransform`; `ResidentGaussianFFT64`, `src/hdrvdp3/gaussian_fft_gpu.cpp:40,130` | Gaussian bindings `[f64input,dvec2spectrum,f64output]`.7680×4320 C2C Double VkFFT, size[0]=4320,size[1]=7680,normalize=1. Mode0zero-pad,1DoubleGaussian multiply,2crop. Probability `[f64input,f64output]`, modes0/1/2.4Gaussian calls incl robust/S_max;3probability dispatch. |
| Map → scalar maxima/export | CLI:3535 `reduceMaximum`,3598 `readFinalScalar`,3670ff `exportVisibilityMap` | Double hierarchical max scratch;9dispatch total.24byte scalar readback. P_map and C_map final export2×66,355,200bytes. Transfer barriers and host-read barrier around staging; no CPU map math. |
| Native RGB → comparison mask | CLI:3955,3976 `resizeComparisonAxis` | `[refNative,testNative,DoubleMask]`; resized mask `[DoubleSource,packedDoublePlan,DoubleDestination]`;9dispatch,4resized masks,2identity aliases. This mask is different from visibility `C_map`. |
| Raw +mask → pooling | CLI:4093–4190 | PoolingTerms `[same rawDifference[b],DoubleComparisonMask,SingleTerms]`; PoolingReduce `[terms,SingleBandError]`.12dispatch. Division per term before sequential column-major accumulation, powers0.8/1.25. |
| Band errors → public score | CLI:4219–4273 then4503–4581 | FinalScore bindings0..5=6SingleBandErrors,binding6=3SingleOutputs.1dispatch. Ordered error/6 accumulation then Q/Q_JOD mapping. `readback(*residentQualityScores)` → `result.scores={values[0],values[1],values[2]}`. No CPU evaluator in this branch. |

`dispatchCsf` constructs job, records, submits, waits a fence and resets the command
buffer for **each dispatch** (CLI:2046–2083). GPU residency is not absence of CPU
submission/wait orchestration. `CSFDispatchSingle::record` inserts AllCommands
MemoryWrite→MemoryRead|MemoryWrite barriers before/after dispatch. Gaussian
`recordForward/recordInverse` use corresponding FFT barriers; CLI submits/waits
each FFT call separately. There is no observed synchronization validation error
or warning in existing M3E32 `gpu.log`; this audit did not rerun validation.

### Dispatch/readback counters must be interpreted by code scope

- `csf_dispatches=51` counts22qualityCSF +14CIVDMCSF +15CIVDMmap dispatches;
  counter increments through shared `dispatchCsf`, report written after CIVDM.
  It is not51purequalityCSF kernels.
- `masking_dispatches=66` includes26masking/neighbor/resize +40visibility pipeline
  dispatches. `visibility_dispatches=40` includes6band +10reconstruction
  +12Gaussian IO/multiply/crop +3probability +9max dispatches.
- VkFFT-generated internal dispatches are not counted by that C++ helper counter.
  Gaussian3compute dispatch plus1forward/1inverse are separate report fields.
- `raw_difference_readbacks=0` describes the production consumer path. This
  M3E32 run **does** read six raw and six visibility tensors for diagnostic
  export:19,342,800Float32 values per group =77,371,200bytes each. These reads
  are not fed back into computation. Do not claim zero total diagnostic readback.
- Other final outputs: residual20bytes, quality12bytes, visibility scalars24bytes,
  C/Pmaps132,710,400bytes and CIVDMmaps132,710,400bytes. Compute-stage metadata
  does not form a complete accounting of the run's host traffic.

## 4. Consumer flags: why 0 and 1 coexist

These flags are hard-coded output strings, not connectivity queries:

| File / field | Exact CLI write site | Actual consumer connection |
|---|---|---|
| `resident_csf_compute.txt`:quality_consumer_connected=0 |2857| Sensitivity/noise bound to masking at2995–3004. |
| `resident_masking_compute.txt`:quality_consumer_connected=0 |3901| Raw buffers consumed by PoolingTerms at4164. |
| `resident_comparison_compute.txt`:pooling_consumer_connected=0 |4304| Selected mask bound to PoolingTerms at4164. |
| `resident_pooling_compute.txt`:final_score_consumer_connected=0 |4212| Band errors bound to FinalScore at4230–4253. |
| `resident_final_score_compute.txt`:public_score_consumer_connected=0 |4272| Final score output read at4511. |
| `resident_final_score_consumer.txt`:public_score_consumer_connected=1 |4580| Records actual public consumer branch's final values. |

Several producer reports are emitted before a downstream stage, but comparison
report is emitted **after** pooling/final dispatch and still writes0. Therefore
time ordering alone does not explain this; these are stale checkpoint literals.
`full_gpu=0`/`numerical_parity_verified=0` remain conservative scope statements,
not evidence that these buffer edges are disconnected. Fixing report literals
would not fix numerical differences. No report literals were modified here.

## 5. Official/reference exports and evidence table

Official source tree used by historical runs:
`../IQM/validation/general_quality_639290762115433659/official_clean/hdrvdp-3.0.7/`.
Version target3.0.7; old logs indicate Octave/FFTW reference. M3E29 entrypoint is
an **instrumented shadow copy**, not the clean tree's `hdrvdp3.m`:
`validation/phaseM3E29_20261125_214803/official/hdrvdp3.m`.
Read-only diff against clean source shows export/fprintf insertions after D/set_band,
S_map export, plus appended `iqm_visibility_export`; no original numerical
statement replacement. `official_visibility.m` asserts the shadow entrypoint;
export helper transposes to row-major and writes Single and Double versions.
This existing instrumentation was not created or modified by this audit.

Reference numeric sites in that M3E29 copy: visual pathway506–507; CSF513–521;
residual576–592; mutual746–768; raw masking630–640; Minkowski668–672;
reconstruction682; probability696,708; C_map731; Q733–739. Clean source has
earlier line numbers because it lacks diagnostic insertions. `hdrvdp_spyr.m:42–50`
implements band get/set normalization by2^(band-1). M3E29 `band_b*.f32` exports
stored/reconstruction-normalized bands, matching the intended GPU band domain.

| Stage | Existing official export(s) | Corresponding GPU export / evidence | What is proven |
|---|---|---|---|
| Native/optical/LMSR/adaptation | `validation/phaseM3E16D3A_20261125_200904/{reference,test}_{optical_input,optical_output,lmsr_before_clamp,lmsr_before_pupil,local_adaptation}.{f32,f64}` | M3E16H4 `gpu/diag_{reference,test}_{native,optical,lmsr,adapt}.f32`; M3E16H5 comparison15/15 historical | Historical exact upstream checks; M3E32 lacks these exports/input provenance receipt, so not a fresh first-divergence gate. |
| Pupil/LUT/photoreceptor/JND | Same D3A prefix with `pupil_scalars`, `lmsr_after_pupil`, `grid_cone`, `grid_rod`, `cone_lut`, `rod_lut`, `photoreceptor_lmr`, `jnd_response`, `spectral_matrix`; `official_jnd_call1/2.f32` | Historical JND diagnostic exports, H4 `diag_*_civdm_jnd.f32` | D3A runner is `official_civdm.m`, task=civdm. CIVDM correction0.2501039518897 differs from quality correction0.203943775672. This does not establish quality JND/SP0 parity. |
| Older related exports | `phaseM3E16C3_20261125_200210` (same pupil/JND/adaptation subset); `phaseM3E15F_20261125_195208/official_jnd_call1/2.f32`; M3E16E2C8C2,F3F,G1,G2B,G2C3R5 scalar/math replay files | Different historical diagnostics/replays | Input/profile/implementation hashes must match before reuse; a scalar replay is not an official quality band export. |
| Quality SP0 input bands | No official quality reference/test SP0 band tensors located in M3E29/M3E32 pair; older GPU/hybrid SP0 dumps exist | M3E32 retains r/t GPU buffers but exports neither | Missing. Hybrid dumps are not independent official intermediates. |
| Residual FFT/index/frequency | No paired official raw spectrum/index/frequency in M3E29 export set | `gpu/resident_residual.txt`:index270,frequency0.032671421907864179 | GPU metadata only; equal reported frequency elsewhere is not full-spectrum parity. |
| Mutual / logLa / CSF / neighbors | No paired numeric official files located in inspected worktree exports | No such M3E32 output tensors; only metadata | Critical missing comparison frontier. |
| Masked raw | `phaseM3E29.../official/raw_b0..5.{f32,f64}` | M3E32 `gpu/diag_visibility_raw_b0..5.f32` | **0/6 exact**. Earliest observed divergent boundary. |
| Signed power / stored visibility | Same official `power_b0..5.{f32,f64}` and `band_b0..5.{f32,f64}` | M3E32 `diag_visibility_band_b*.f32`; no separate GPU unnormalized power export | **0/6 exact**. Receives already divergent raw; independent transform error unisolated. |
| Reconstruction | Same official `S_map.{f32,f64}`, `C_map.f64` | M3E32 `C_map.f64` |8,294,400/8,294,400 Double words differ. Official S_map and C_map checked identical. |
| Probability/Gaussian | Official final `P_map.f64` only; older final maps also under M3E20 and M2B1 official | M3E32 `P_map.f64` |8,294,378mismatches; no initial P/log/complement/filter/spectrum/normalized convolution exports. Independent cause unisolated. |
| Quality scalar | M3E29 `official_scores.f64` (exported from Single Q/Q_JOD) | M3E32 `score.json`, final consumer file |2/2Float32 exact:Q40826c85,Q_JOD409d6d04. No official per-term/per-band error exports in this run. |
| CIVDM | D3A and C3 `{loss,ampl,rev}.f64`; historical H5 comparison | M3E32 `{loss.f32,ampl.f32,rev.f64}` | M3E32 compare.py verifies3/3 against a previous GPU production result, not a fresh official comparison. Historical official checks are distinct. Reversal disabled/zero, not general reversal validation. |

Additional old visibility exports:
`validation/phaseM2E4_20261125_162924/official/diag_visibility_{raw,band}_b0..5.f32`;
runner uses `side-by-side`. Old map pair
`validation/phaseM2B1_20261125_100728/official/{C_map,P_map}.f64`;
`validation/phaseM3E20_20261125_214202/{C_map,P_map,official_scores}.f64`.
M3E29 quality exports are the directly used reference cohort for M3E32 comparison.
No old map/cohort is silently substituted as M3E32's oracle.

M3E32 directory has `compare.py`, logs, protection CSV and outputs, but no saved
full command/environment/input-hash manifest. The script takes baseline and prior
production directories as arguments; it does not save those arguments. Actual
official files were located at M3E29. Matching profile/geometry/scores is not a
substitute for exact decoded-input hashes. Future replay must freeze this provenance.

## 6. Measured differences and separate map investigation

Existing `comparison.log` numbers, not new acceptance criteria:

| Band | Raw mismatches | Visibility mismatches | Raw max abs | Visibility max abs |
|---:|---:|---:|---:|---:|
|0|4,356,423|4,229,692|0.00146484375|0.0009765625|
|1|3,879,372|3,778,282|0.001953125|0.00390625|
|2|1,031,168|1,013,034|0.0078125|0.03125|
|3|225,038|221,276|0.0078125|0.0625|
|4|56,750|55,956|0.0029296875|0.046875|
|5|11,344|11,046|1.1920928955078125e-7|3.814697265625e-6|

Read-only Node buffer inspection during audit:

- Raw0 first differing row-major pixel:x1,y0,index1;
  official `b8726453`=-0.00005779073035228066;
  GPU `b8726452`=-0.000057790726714301854.
- Raw5 first differing pixel:x0,y0,index0;
  official `3c9bff19`=0.019042538478970528;
  GPU `3c9bff18`=0.01904253661632538.
- These are one-ULP examples, not bounds for all differences. First mismatch at
  an edge does not prove boundary handling is the cause.

### C_map

Producer is reconstruction/abs, not Gaussian or probability. GPU holds
`residentSensitivityMap`; final export uses that exact buffer. Official
`S_map.f64` and `C_map.f64` have0bitdifferences. GPU C_map vs official:
maxabs0.0072924086998682469,MAE4.9335570965787013e-6; all Double words differ.
Even after both maps are diagnostically cast toFloat32,4,049,294numeric values
still differ. Therefore this is not merely harmless last-bit Double map encoding.
That cast is diagnostic only and does not change the exact acceptance criterion.
Raw/visibility inputs already differ, so native upConv/reconstruction arithmetic,
filter precision or edge reflection cannot be blamed or exonerated independently.

### P_map

Separate chain: C_map → `1-exp(log(.5)*C)` → `log(1-P+1e-4)` → zero-padded
Gaussian(sigma19.7328...) → `1-exp(...)`. GPU probability uses custom FP64
log/exp series; Gaussian uses its own custom exp for coefficients and FP64 VkFFT
with inverse normalization. These are additional unverified numerical boundaries,
different from C_map's reconstruction stage. maxabs3.4647282820543523e-8,
MAE9.9473788710437747e-10,22exactDoublepixels. Small errors are not an exact pass.
Without same-C_map-input replay and intermediate probability/Gaussian exports,
cannot distinguish propagated C_map error from independent log/exp/kernel/FFT error.
P_map/C_map do not have to share a single numerical cause.

## 7. Precision, order, indexing and boundary risks

These are code-backed suspects, **not diagnosed causes**:

1. Quality JND and SP0 still lack paired official tensors for this run. CIVDM JND
   has different calibration and a separate Laplacian path; CIVDM3/3 cannot certify SP0.
2. `hdrvdp3_csf_log.comp:48` narrows result after customDouble log10, while stock
   executes Single/mixed arithmetic. `csf_generate.comp:235` builds DoubleNCSF
   but stores grid/LUT/slopesSingle; sample uses Single offset/product/add.
   Official CSF.S isDouble before mixed interp1. No proof all narrowing nodes match.
3. `resizeAxisCsf` CLI:2111 narrows Double plan weights/normalization toSingle;
   `hdrvdp3_csf_resize.comp` sumsFloat32 then divides. This also resizes mutual
   neighbor activity. Comparison mask resize instead uses packedDouble plans and
   Double accumulation. `src/hdrvdp3/resize.cpp:16` supplies indices/AA weights;
   do not apply a blanket FP64 conversion to both paths without native reference evidence.
4. Mutual shader explicitly emulates subnormals/transpose/FMA-tail behavior of
   an earlier CPU correlation. Exact CPU helper parity is not automatically
   official Octave conv2 parity. Need identical SP0 inputs and post-mutual exports.
5. Candidate masking still has FP32 differences/sqrt/division and residual
   `pow64(noise,2*p)`; replacing its Single-power function alone cannot prove
   all ex_diff/N_mask/neural nodes match. Stored raw is before psychometric power.
6. Visibility pf is narrowedSingle, sign-zero and2^b storage normalization matter.
   Existing raw mismatches prevent independent verdict on candidate nativePower.
7. Reconstruction widens Single bands toDouble, sums fx thenfy,reflect1 on
   expanded lattice,stride2,and adds accumulator after convolution. Compare with
   actual official `reconSpyr/upConv` outputs at each level, including border
   phase and coefficient words;380coefficients/count is not sufficient.
8. Residual uses forwardC2C VkFFT on240×135, DC exclusion and first-tie column-major
   index. Gaussian uses normalized DoubleC2C on7680×4320. Native FFTW arithmetic
   order and inverse normalization must be checked per transform, not inferred
   from earlier native Single optically filtered FFT success.
9. Quality reductions deliberately use per-termFloat32 division and x-outer/y-inner
   ordered sum, then1.25power, band/6sum and Single score mapping. Different local
   errors can round to the same two final scores. No per-band error equality is shown.

## 8. Do exact public scores use the mismatching raw intermediates?

**Yes in the inspected resident execution path.** No alternate CPU score oracle
or host-corrected raw tensor is found in the active final-score branch:

`residentRawDifferences[b]` exported atCLI:3050 is later passed toPoolingTerms
at4164; visibility bands derive from it at3083. Pooling writes six retained
SingleBandErrors; FinalScore binds those at4235; public branch reads its three
values at4511 and assigns `result.scores` at4526. The CPU evaluator exists only
in alternate branches; `residentFinalScore` selects this GPU output.

Thus public scores and diagnostic visibility share the same upstream raw buffers,
but **Q/Q_JOD do not consume C_map, P_map or reconstructed visibility bands**.
The common raw tensor can be nonexact while ordered pooling/Float32 rounding yields
same Q/Q_JOD. Output agreement cannot establish component parity; no per-band error
trace exists to say exactly where these differences disappear. The recorded output
is Q4.075747013092041 /Q_JOD4.9195575714111328, error6.8317127227783203.

## 9. Minimal next experiment — proposed only, not executed

One fixed3840×2160pair, sameppd/age/display and exact decoded input hashes,
runtime/executable hashes, all environment flags. Preserve M3E32 candidate and
production runtime as separate labeled backends. Use fresh output directories.

1. Add **test-only opt-in snapshots without changing active algorithms**:
   quality JND, ref/testSP0 bands, retained adaptation, residual selection/frequency;
   then band0 mutual, fullLog, CSF grid/LUT/slopes/sensitivity, neighbor, and raw.
   Keep global `IQM_HDRVDP3_DIAG_RUN=0`: at `jnd_single_gpu.cpp:511` a nonzero
   global diagnostic flag bypasses resident JND and calls a different diagnostic
   implementation. Existing global-diag dumps would not prove production parity.
2. Capture the corresponding official quality intermediates in an external
   test harness/copied export wrapper, keeping original official files untouched.
   Preserve Single/Double classes, exact operation sequence, row-major export,
   boundary/resize plans and signed zero; do not use CIVDM JND exports as quality JND.
3. Compare graph topologically atuint32/uint64 level. Band0 first mismatch
   coordinate1,0 is a bounded scalar trace anchor. Once its seven masking inputs
   match, trace difference, self/neighbor powers, N_mask, excitation, neural,
   sqrt input/result and division. If inputs already differ, move upstream to
   the first differing producer. Include band5 only to isolate residual-noise path.
4. Run **isolated test replay** with identical raw input for visibility nativePower;
   identical stored bands for reconstruction; identical C_map for probability
   transform/Gaussian. This separates C_map and P_map causes without compensating errors.
5. Only after that frontier is exact, export comparison mask, per-term pooling,
   six band errors and final three words to locate why scalar agreement survives.
   No tolerance changes, no public score matching used as intermediate pass.

Smallest decisive first job is band0 producer-input/raw capture on one pair;
not another full dataset sweep, not another unconditional power-function rewrite.
The later isolated map replays are separate from that first job.

## 10. Files for a subsequent diagnostic/fix (conditional)

No production fix is justified before the missing inputs are compared.

| Purpose if authorized later | Files likely needing change |
|---|---|
| Correct stale metadata / targeted production-path snapshots | `bin/shared/hdrvdp3_single_cli.cpp`; new test-only capture/compare scripts under `tests/hdrvdp3/`; do not change arithmetic for metadata cleanup. |
| Quality JND/SP0 if first divergent | `src/hdrvdp3/jnd_single_gpu.cpp`, actual `jnd_resident`/pupil shaders; `sp0_single_gpu.cpp`, `sp0_resident_gpu.cpp`, corresponding correlation shader sources. |
| Mutual if first divergent | `src/hdrvdp3/mutual_mask_resident_gpu.cpp`, `shaders/hdrvdp3/hdrvdp3_mutual_single.comp`. |
| CSF/neighbor if first divergent | `shaders/hdrvdp3/hdrvdp3_csf_{log,generate,resize,sample}.comp`, `hdrvdp3_neighbor_single.comp`; `src/hdrvdp3/csf_single_gpu.cpp` only if ABI/recording changes; `resize.cpp` only if the plan itself is proven wrong. |
| Masking / visibility arithmetic if matched inputs still fail | Production `hdrvdp3_masked_difference_single.comp`, `hdrvdp3_visibility_band.comp`; retain M3E31 candidates separately until proven. No wholesale source replacement now. |
| Reconstruction-only mismatch | `hdrvdp3_reconstruction.comp`, reconstruction filter data/integration callsites in CLI. |
| Probability/Gaussian-only mismatch | `hdrvdp3_probability.comp`, `hdrvdp3_gaussian_fft.comp`, `src/hdrvdp3/gaussian_fft_gpu.cpp` if actual transform contract requires change. |
| Residual-only mismatch | `src/hdrvdp3/residual_single_gpu.cpp`, `hdrvdp3_residual_{prepare,argmax,frequency}.comp`. |
| Pooling/final-score if a separately proven defect appears | `hdrvdp3_pooling_terms.comp`, `hdrvdp3_pooling_reduce.comp`, `hdrvdp3_final_score_single.comp`. No evidence currently requiring these to change. |

Runtime SPIR-V, build configuration and baselines were not modified during this
audit. Any future changed shader needs an authorized isolated rebuild and new
hash/validation receipts; old candidates/reference tensors must remain intact.

## 11. Preservation and stop

All82entries in M3E32 `protected_before.csv` rehashed against current files:
**0changed/missing**, including protected executable/base runtime/source entries.
This does not imply candidate runtime equals production runtime; the two deliberate
M3E31 replacements above are outside that claim. Existing dirty working tree
remains intact. Existing M3E32 log has0reportedVulkanerrors/warnings; no new GPU
validation run. Report/handoff are the only requested writes. **STOP after audit.**
