# HDR-VDP 1/2 — integration and validation handoff

This is one of two separate feature branches, based on IQM
`20a162bf8fd7db2a93f9603c97e133c4ff6caf83`. This is not a combined
HDR-VDP-1/2 executable or a finalized paper reproduction.

## Pinned VkFFT dependency

The parent Gitlink stays at `539be29f30ef40384f3ccd24d7884166f82cbef8`.
The two-header Bluestein descriptor fix used by the validated GPU path is
tracked as `patches/vkfft/vkfft-bluestein-descriptors.patch`, with SHA-256
manifest. It defers descriptor writes until the phase vectors exist and
marks the affected descriptor sets for the first append. Do not commit the
dirty submodule or change its Gitlink just to capture this local patch.

After cloning the branch, initialize the original pinned submodules. Then
apply/verify the exact patch **before** configuring CMake:

```powershell
git submodule update --init --recursive
python tools/prepare_hdrvdp12_vkfft.py
```

This step intentionally modifies the two local submodule headers, not
the Gitlink. It refuses to overwrite a different tracked modification.
The untracked `lib/VkFFT/glslang-main/` directory is excluded; the
16B configuration logs show VkFFT's FetchContent fallback for glslang.
It is an external dependency, not an HDR-VDP source file. Do not add it.
A clean clone can still require the original IQM build prerequisites,
network access to acquire external dependencies, and legacy shader
headers/model assets. The fresh-clone build has not yet been tested.

## Windows build

Use an x64 MSVC developer environment, Vulkan SDK with glslc and
glslangValidator, CMake/Ninja, and an NVIDIA GPU with shaderFloat64.
16B used MSVC 19.51, Vulkan SDK 1.4.363.0, and a newly created build
directory outside OneDrive. Existing LPIPS weights and ordinary IQM
dependencies must be available; don't substitute dummy assets.

```powershell
$build = "$env:LOCALAPPDATA\IQM_HDRVDP2\delivery-build"
cmake -S . -B $build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_SUPPRESS_REGENERATION=ON -DIQM_HDRVDP12_RESIDENT=ON -DIQM_HDRVDP12_CLI_ONLY=OFF -DIQM_HDRVDP12_RESIDENT_ONLY=OFF -DIQM_HDRVDP3_DELIVERY_ONLY=OFF -DSSIM=ON -DSVD=ON -DFSIM=ON -DFLIP=ON -DPSNR=ON -DHDRVDP3=ON -DLPIPS=ON
cmake --build $build --target IQM --parallel 2
```

Use a different build directory for each branch. The current CLI accepts
same-sized little-endian unit-scale PFM inputs up to 512 x 512 pixels.

## Running the metric

```powershell
$env:IQM_VULKAN_SYNC_VALIDATION = "1"
& "$build/bin/IQM.exe" --method HDRVDP2 --input "$test" --ref "$ref" --output "$out" --hdrvdp12-runtime "$build/runtime/hdrvdp2" --hdrvdp12-profile corrected --hdrvdp12-model ".\assets\hdrvdp2\cli_profiles\blackwell_01" --hdrvdp12-device NVIDIA --enable-validation
```

Output: three float64 scalars Q, P_det, C_max, then float64 C_map and P_map. The nine captured CLI profiles are case-specific; see DELIVERY_PROFILES.json.

Use a fresh output filename. The external runtime directory contains compiled
shader modules. Preserve the matching model/viewing conditions; the
model assets are not interchangeable with arbitrary display calibrations.

## Evidence and limitations

- 16B: full normal IQM target (including LPIPS) built on both branches.
- 16C: packaged models reproduced all 15 prior final GPU results bitwise
  (9 HDR-VDP-2 and 6 HDR-VDP-1), with sync validation and zero Vulkan
  validation warnings/errors.
- HDR-VDP-2: 9/9 strict original-reference smoke cases in normal CLI;
  the earlier 293-pair suite was not repeated by 16B/16C on the normal CLI.
- HDR-VDP-1: experimental profile only; 6/6 archived-filter diagnostic,
  but **1/6** strict original-reference cases. Do not claim original
  HDR-VDP-1.7.1 numerical equivalence.
- Historical-paper calibration, legacy-metric numerical regression, clean
  clone build, and a single merged executable remain unverified.

Model/asset provenance and licenses must be reviewed before public
redistribution. The local delivery candidate contains reference-derived
model assets but no original case-image dataset, LPIPS weights or binaries.
