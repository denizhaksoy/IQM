# HDR-VDP-3 final delivery handoff

<!-- HDRVDP3_FINAL_HANDOFF_20261209 -->

Date: 2026-12-09

Status: QUALITY_SCORE_PARITY_PASS_WITH_DOCUMENTED_C_MAP_EXCEPTION.

## Completed

- 513/513 selected frame pairs evaluated.
- 512/513 cases passed every recorded criterion.
- Q and Q_JOD: 513/513 bitwise exact.
- Consolidated numerical and execution audit completed.
- Video-level correlation parity established.
- Clean production build completed.
- Runtime parity: 83/83 exact.
- Regression: 3/3 cases and 21/21 fields passed.

## Known exception

4k_6M_football1_frame0150: C_map has 560 tolerance violations.
Maximum absolute error: 2.4586357949551996e-10.
Q and Q_JOD remain bitwise exact. Root cause not established.

## Remaining

- Complete build and usage documentation.
- Verify independent fresh-checkout reproduction.
- Review delivery files and prepare Git integration.
- Obtain supervisor acceptance.

## Historical handoff

The previous handoff follows for provenance.

---

# SESSION_HANDOFF

## Primary objective (paper reproduction)
Reproduce HDR-VDP-3 paper (arxiv:2304.13625, v3.0.7, Section 6) results using LIVE HDR dataset, official reference implementation, preprocessing, parameters and evaluation protocol.

**Paper Section 6 parameters:**
- Dataset: LIVE HDR (every 30th video frame)
- Task: quality
- Preprocessing: FFmpeg PNG extraction, inverse PQ, absolute linear BT.2020 RGB
- Ambient illumination: 200 lux, Display reflectivity: 0.005, Peak luminance: 2000 cd/m²
- PPD: 62.729130063099447 (64.5" diagonal, 3840x2160, 1.2960m viewing distance)
- Age: 24, Display: OLED
- Video-level prediction: mean frame Q_JOD
- Official example: `C:\HDR-VDP-3_Ref\examples\hdr_video_pq_eotf.m`

---

## Current state (2026-12-05)

### Branch / build
- Branch: `feature/hdr-vdp3` (dirty, many pre-existing changes; do not revert unrelated files).
- Build directory: `validation\MAP108CR2_20261204_101329_093\build`.
- Build tools: `C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\VC\Auxiliary\Build\vcvars64.bat`.
- Frozen baseline: `validation\MAP110A_FROZEN_BASELINE_20261204_105223_143` (5/5 historical cases, 50/50 fields, all EXACT — but side-by-side+civdm only, NOT quality task).

### Build status (BOTH SUCCESSFUL)
| Target | Executable | SHA256 | Status |
|--------|-----------|--------|--------|
| Experimental | `...\build\bin\IQM-hdrvdp3-mutual-experimental.exe` | `4F869EB9C6E5E72BE8134B45D570C84B7CCC10F6CC6AB9F4B5D0C8A918667DD6` | BUILD SUCCESSFUL |
| Production | `...\build\bin\IQM.exe` | rebuilt 2026-12-06 (MAP114 visibility/ev; audit instrumentation) | BUILD SUCCESSFUL |

### MAP114 visibility audit (2026-12-06)
- Root cause identified: visibility post-processing uses custom FP64 `exp64`/`log64` (AMD win-libm adaptation) + VkFFT FP64 Gaussian; the MATLAB reference (hdrvdp3.m 683–718, utils/fast_gauss.m) uses libm `exp`/`log` + FFTW. Verified stage-by-stage: `exp64` matches libm `exp` in 99.74% of pixels (1 ULP in ~0.26%); `log64` differs from libm `log` by ~1 ULP; VkFFT Gaussian differs from MATLAB FFTW by ~1 ULP. No fixable bug (no FP32, correct sigma/padding/frequency-axis/normalization; FP64 throughout; max reduction order-associative).
- Result: Q, Q_JOD, C_map bitwise exact (0 regressions). P_map, P_det, S_max, C_max retain ~1–100 ULP differences (maxabs P_map 1.44e-15; 19/35 fields exact, 16/35 ~1 ULP). **35/35 bitwise exact is unachievable with this stack** — requires replicating MATLAB's exact libm+FFTW. Reported as the precise unresolved operation; no completion claimed.
- Diagnostic (`IQM_HDRVDP3_PROBABILITY_DIAG=1`) fixed: intermediates were released before export; buffer lifetime corrected, `exportVisibilityMap` moved ahead of the probability block. Enables isolated visibility replay.
- Execution instrumentation: `vulkan_validation_errors`/`vulkan_validation_warnings` now measured via debug-messenger counters (both 0 on smoke runs). Residual 20-byte metadata readback classified as diagnostic (selection validated-only; frequency->base_frequency reported only, not on the Q/P_map computation path). CPU fallbacks/intermediate computational readbacks = 0.
- 5/5 smoke GPU executions successful (exit 0, 7/7 fields each), outputs identical to frozen MAP107 baseline.

### Changes made this session (MAP114)
1. `bin/shared/hdrvdp3_single_cli.cpp` — fixed diagnostic buffer lifetime/export ordering (isolated visibility replay); added measured validation-error/warning counters to `quality_execution_scope.txt`.
2. `bin/IQM/vulkan_instance.cpp` — validation error/warning counting in debug callback (`pUserData` counters).
3. `bin/IQM/vulkan_instance.h` — counter members + getter overrides.
4. `bin/shared/vulkan.h` — base-interface `validationErrorCount()`/`validationWarningCount()` (default 0).
5. `MAP114_REPORT.md` (NEW) — full audit report.
6. No numerical/shader source changed; outputs identical to frozen MAP107 baseline.

Shader `hdrvdp3_civdm_probability.comp` encoding fixed: UTF-16 LE with BOM → UTF-8 without BOM. All shader source content and semantics preserved. This unblocked the production `IQM.exe` build.

### Changes made this session (paper reproduction)
1. **`shaders/hdrvdp3/hdrvdp3_civdm_probability.comp`** — Fixed encoding: UTF-16 LE with BOM → UTF-8 without BOM. All shader source content and semantics preserved. Unblocks production `IQM.exe` build.
2. **`bin/shared/hdrvdp3_single_cli.cpp:134`** — Added `"quality"` to accepted task list: `if(task!="side-by-side" && task!="quality" && task!="flicker" && task!="civdm")`
3. **`bin/shared/hdrvdp3_single_cli.cpp:141`** — Added TaskParams for quality (identical to side-by-side per `hdrvdp_parse_options.m`): `TaskParams{0.203943775672, 1.41846291721, 0.136877512403, 0.108934275615, 0.34, -0.502280453708, task=="quality" ? "quality" : "side-by-side"}`
4. **`bin/IQM/hdrvdp3_live_quality.cpp:171`** — Added `--task quality` to production CLI command (was missing, causing production LIVE quality to default to side-by-side).
5. **`validation/export_quality_reference.m`** (NEW) — Official reference exporter for quality task using `hdrvdp3('quality', ...)` with hdr_video_pq_eotf.m preprocessing protocol. Exports Q.f64, Q_JOD.f64, P_map.f64, C_map.f64, P_det.f64, S_max.f64, C_max.f64.
6. **`validation/run_quality_validation.ps1`** (NEW) — Unified validation runner with Smoke and Full modes. Executes GPU implementation via production IQM.exe, generates official reference via Octave, runs comparison, aggregates video-level Q_JOD. Supports resumable execution. DeepJSD guard prevents GPU/CPU-intensive execution when DeepJSD is running.
7. **`validation/compare_quality_results.ps1`** (NEW) — Post-execution comparator. Compares Q, Q_JOD, P_map, C_map, P_det, S_max, C_max per frame with exact FP64 bit comparison for scalars and maxabs/RMSE for maps. Computes video-level mean Q_JOD. Generates consolidated JSON acceptance report.
8. **`HDRVDP3_PAPER_REPRODUCTION_STATUS.md`** (NEW) — Consolidated audit report with PASS/FAIL/NOT VERIFIED for all 9 requirements.

### Algorithm verification (quality vs side-by-side)
Official reference `hdrvdp_parse_options.m` case 'quality' (lines 191-210): "The same parameters as side-by-side" — identical sens, maskSelf, maskXN, maskQ, psychSlope, siSigma. Both tasks go through the same `do_civdm=false` code path in `hdrvdp3.m` (lines 526-744). Existing Vulkan resident quality path already produces Q, Q_JOD, P_map, C_map, P_det, S_max, C_max. No algorithmic changes needed — task name is the only addition.

### Output field mapping (paper Section 6)
| Output | Task(s) producing it | Validation scope |
|--------|---------------------|------------------|
| Q | quality, side-by-side | Primary quality correlate |
| Q_JOD | quality, side-by-side | Primary JOD metric (video-level mean) |
| P_map | quality, side-by-side | Per-pixel probability of detection |
| C_map | quality, side-by-side | Per-pixel threshold-normalized contrast |
| P_det | quality, side-by-side | Scalar detection probability |
| S_max | quality, side-by-side | Scalar max contrast |
| C_max | quality, side-by-side | Scalar max contrast |
| civdm.loss/ampl/rev | civdm only | Separate task, not in quality scope |

### LIVE HDR inventory verification
| Inventory | Pairs | Videos | Status |
|-----------|-------|--------|--------|
| `hdr_pairs.csv` | 219 | 12 | All pair files present under `MAP106D_official_fixtures/` |
| `eligible_pairs.csv` | 165 | 9 | Non-bonfire eligible pairs |
| 513-pair/27-video inventory | N/A | N/A | **Does not exist in repository** — not silently excluded |

Video inventory: 1080p_1M_Bonfire(18), 1080p_1M_CargoBoat(22), 1080p_1M_Daylight1(16), 1080p_1M_football1(17), 4k_3M_Bonfire(18), 4k_3M_CargoBoat(22), 4k_3M_Daylight1(16), 4k_3M_football1(17), 540p_2.2M_Bonfire(18), 540p_2.2M_CargoBoat(22), 540p_2.2M_Daylight1(16), 540p_2.2M_football1(17).

**Dataset coverage discrepancy:** The paper requires processing every 30th frame of every video in the LIVE HDR dataset. The repository contains 219 pairs (every 30th frame across 12 videos). A 27-video/513-pair inventory was requested but does not exist in this repository — it was not found in any validation directory, MAP phase, or source archive. The available inventory covers 12 videos at every-30th-frame sampling.

**Bonfire exclusion:** Bonfire pairs (54 pairs across 3 videos) are present in `hdr_pairs.csv` but excluded from `eligible_pairs.csv`. Evidence: During MAP11R2_bonfire_reference processing, the official Octave reference export failed with `assert (!isempty (capture_dir))` in `fast_conv_fft` at `hdrvdp_visual_pathway` line 92. This is a reference implementation limitation (the `capture_dir` debugging code path was not properly guarded), not a GPU implementation limitation. Bonfire pairs remain available for manual validation but are excluded from the automated eligible set.

### GPU execution path audit (strict resident path)
**CPU work (NOT metric computation fallbacks — I/O and setup only):**
- Image decoding (PNG → memory): `cpu_image_decoding=1`
- Geometry plan preparation: `cpu_geometry_plan_preparation=1`
- Fixed parameter preparation: `cpu_fixed_parameter_preparation=1`
- Final output download (12 bytes): `final_score_readback_bytes=12` = 3 `float` values (`error`, `Q`, `Q_JOD`) — these ARE the final metric results, NOT intermediate computation values
- Residual metadata readback (20 bytes): `residual_metadata_readback_bytes=20` = 5 `float` values — diagnostic metadata about residual computation

**GPU-resident metric computation (zero CPU fallback):**
- PQ→linear, optical MTF, RGB→LMSR, local adaptation, JND, SP0 pyramid, mutual masking, CSF, visibility, pooling, final score — all on GPU shaders.

**Genuine intermediate computational readbacks (diagnostic only, 0 in production):**
- `sp0_host_readbacks=0`, `mutual_host_readbacks=0`, `cpu_quality_evaluator_calls=0`, `cpu_pooling=0`, `cpu_final_score_mapping=0`.

**READBACK ACCOUNTING CORRECTION:**
- 12 bytes = 3 × `float` (4 bytes each) = `error`, `Q`, `Q_JOD` — final score outputs read from GPU resident buffer. NOT used in subsequent metric computation; these are the final outputs.
- 20 bytes = 5 × `float` (4 bytes each) = residual metadata — diagnostic info. NOT used in subsequent metric computation.
- **Correction:** Previously stated "12 bytes represent three doubles" — this was incorrect. Three doubles would be 24 bytes. The actual data type is `float` (4 bytes each), so 3 floats = 12 bytes.

**VERDICT: Strict resident path has ZERO CPU computational fallbacks for metric computation.** CPU work is limited to I/O, geometry plans, parameter setup, and final output downloads.

### Video-level Q_JOD aggregation (paper Section 6)
Official example `hdr_video_pq_eotf.m` computes:
```
Q_JOD_video = mean(Q_JOD_frame) over every 30th frame per video
```
The comparison script (`compare_quality_results.ps1`) implements this:
1. Per-frame Q_JOD extracted from Q_JOD.f64 (scalar, 8 bytes, exact FP64 bit comparison)
2. Group frames by video (from caseId prefix, splitting on `_frame`)
3. Compute mean Q_JOD per video: GPU vs Reference
4. Compare video-level means

### Validation runner (resumable, consolidated report)
- `run_quality_validation.ps1` — Executes complete workflow: GPU via production IQM.exe, reference via Octave, comparison via compare_quality_results.ps1. Supports Smoke/Full modes. Resumable (skips completed cases). DeepJSD guard prevents execution when DeepJSD is running.
- `compare_quality_results.ps1` — Post-execution comparison. Checks Q, Q_JOD, P_map, C_map, P_det, S_max, C_max. Reports dimensions, total elements, exact matches, mismatches, maxabs, RMSE. Generates JSON acceptance report.
- **No FP64→FP32 narrowing:** All comparisons use exact FP64 bit comparison for scalars and FP64 maxabs/RMSE for maps.

### Paper results identification
The paper (arxiv:2304.13625, Section 6) evaluates on LIVE HDR dataset using quality task, every-30th-frame sampling, and reports mean Q_JOD per video. Published tables/figures were not found in the repository — they must be obtained from the paper itself. Our validation regenerates official reference outputs using `hdrvdp3('quality', ...)` and compares against GPU results; these are independently regenerated reference outputs, not paper-published values.

---

## CIVDM work (suspended — preserved, not active)
- CIVDM JND discrepancy at case 02 (297,240): GPU 829.63 vs ref 1568.68 (~1.89x). Root cause unresolved without GPU execution.
- All CIVDM diagnostic files preserved in `validation/_tmp_map113_civdm*/`.
- CIVDM task remains fully implemented in CLI (sens=0.2501039518897).
- No CIVDM source changes made during this session.

---

## Paper reproduction status (from HDRVDP3_PAPER_REPRODUCTION_STATUS.md)
| # | Requirement | Status |
|---|-------------|--------|
| R1 | Dataset identical to paper | NOT VERIFIED |
| R2 | Every-30th-frame sampling | PARTIAL / NOT VERIFIED |
| R3 | Preprocessing and display parameters match | PARTIAL |
| R4 | Quality task used with calibrated params | FIXED (CLI + production CLI) |
| R5 | Q/Q_JOD/P_map/C_map compared under quality task | READY (validation scripts prepared + executable) |
| R6 | Paper's published results reproduced | NOT VERIFIED |
| R7 | 50/50 validation satisfies paper requirements | FAIL (wrong task) |
| R8 | No CPU fallbacks or intermediate readbacks | AUDITED (zero CPU fallbacks in strict path) |
| R9 | Specific incomplete requirements identified | 9 items documented |

---

## Validation commands

### Working directory
```
C:\Users\DenizAksoy\OneDrive - Tieto\Desktop\IQM-hdrvdp3-wt
```

### Required environment variables (strict resident execution)
```
IQM_HDRVDP3_FULL_GPU_STAGE1=1
IQM_HDRVDP3_PQ_FP64=1
IQM_HDRVDP3_STRICT_RESIDENT=1
IQM_HDRVDP3_RESIDENT_MUTUAL=1
IQM_HDRVDP3_RESIDENT_RESIDUAL=1
IQM_HDRVDP3_RESIDENT_CSF=1
IQM_HDRVDP3_RESIDENT_MASKING=1
IQM_HDRVDP3_RESIDENT_COMPARISON=1
IQM_HDRVDP3_RESIDENT_POOLING=1
IQM_HDRVDP3_RESIDENT_FINAL_SCORE=1
IQM_HDRVDP3_RESIDENT_VISIBILITY=1
IQM_HDRVDP3_RESIDENT_JND=1
IQM_HDRVDP3_DIAG_RUN=0
```

### Smoke validation (5 pairs) — executes GPU + reference + comparison
```
pwsh -File validation\run_quality_validation.ps1 -Mode Smoke
```

### Full validation (all 165 eligible pairs) — executes GPU + reference + comparison
```
pwsh -File validation\run_quality_validation.ps1 -Mode Full
```

### Override DeepJSD guard (only if DeepJSD is NOT actually running)
```
pwsh -File validation\run_quality_validation.ps1 -Mode Smoke -SkipDeepJsdGuard
pwsh -File validation\run_quality_validation.ps1 -Mode Full -SkipDeepJsdGuard
```

### Post-execution comparison only (if GPU+ref already generated)
```
pwsh -File validation\compare_quality_results.ps1 -ResultsDir <results_dir> -Mode Smoke|Full
```

### Production IQM.exe GPU CLI command (per case)
```
IQM.exe --method HDRVDP3 --hdrvdp3-profile live-full-gpu --hdrvdp3-encoding pq-bt2020-rgb16 --hdrvdp3-ppd 62.729130063099447 --hdrvdp3-runtime <build>\runtime --hdrvdp3-export <out_dir> --input <test.png> --ref <reference.png>
```

### Reference comparison (Octave, per case)
```
octave-cli --no-gui --no-window-system -q validation\export_quality_reference.m "C:\HDR-VDP-3_Ref" <ref.png> <test.png> <out_dir> 62.729130063099447
```

### Numerical acceptance: MAP116 — EXTENDED VALIDATION COMPLETE (FP64 criterion PASS)
165/165 eligible pairs executed successfully (exit 0, 7/7 fields each).
- Strict bitwise: 678/1,155 field-cases (58.7%). Q/Q_JOD/C_map zero regression (all bitwise exact).
- FP64 equivalence (abs(G-REF) <= 1e-12 + 1e-12*abs(REF)): 7/7 fields, 0 violations / 2,737,152,825 elements — PASS.
- Vulkan validation errors/warnings: 0/0 (measured). CPU FFT/fallback: 0. Intermediate readbacks: 0.
- Video-level Q_JOD: all 9 eligible videos bitwise identical between GPU and reference.
- Bonfire pairs (54): excluded due to reference limitation (capture_dir in fast_conv_fft). Not silently excluded.
- Strict 35/35 bitwise exact unachievable with this stack (inherent exp64/log64 vs libm, VkFFT vs FFTW).
- See MAP116_REPORT.md for full details. Do not set official_reference_parity_verified or full_gpu_acceptance_pending to success.

### Validation commands (MAP116)
```
# Build
cmd /c "call `"C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\VC\Auxiliary\Build\vcvars64.bat`" && ninja -C validation\MAP108CR2_20261204_101329_093\build IQM"

# Extended validation (165 eligible pairs)
pwsh -NoProfile -ExecutionPolicy Bypass -File validation\run_extended_validation.ps1 -Mode Eligible -ResultsDir validation\MAP116_ELIGIBLE_20261206

# Smoke validation (5 cases)
pwsh -NoProfile -ExecutionPolicy Bypass -File validation\run_extended_validation.ps1 -Mode Smoke -ResultsDir validation\MAP116_SMOKE_TEST

# Per-case GPU CLI command
IQM.exe --method HDRVDP3 --input <test.png> --ref <ref.png> --hdrvdp3-profile live-full-gpu --hdrvdp3-encoding pq-bt2020-rgb16 --hdrvdp3-runtime <build>\runtime --hdrvdp3-ppd 62.729130063099447 --hdrvdp3-export <fresh_out> --enable-validation

# Reference comparison (Octave, per case)
octave-cli --no-gui --no-window-system -q validation\export_quality_reference.m "C:\Users\DenizAksoy\OneDrive - Tieto\Desktop\IQM\validation\general_quality_639290762115433659\official_clean\hdrvdp-3.0.7" <ref.png> <test.png> <out_dir> 62.729130063099447
```
```
