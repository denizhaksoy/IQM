# Image Quality Metrics

Full-reference image quality metrics implemented using C++20 and Vulkan.

## Metrics

PSNR, SSIM, FSIM, FLIP, LPIPS, SVD and HDR-VDP-3 (`HDRVDP3`).

## Usage

```bash
IQM --method METHOD --input INPUT --ref REF [--output OUTPUT]
```

Use `--help` for available options. PSNR supports `--psnr-variant` (rgb, luma, yuv). FLIP supports `--flip-width`, `--flip-res` and `--flip-distance`.
Library integration examples are in [bin/shared/wrappers](bin/shared/wrappers).

## HDR-VDP-3 v3.0.7

The current HDR quality production profile is `live-full-gpu`.
Metric computation runs on the GPU; host-side decoding, fixed parameter and geometry preparation, and output readback remain outside GPU metric computation.

| Validation criterion | Result |
| --- | --- |
| HDR frame pairs / distorted videos | 513 / 27 |
| Q and Q_JOD bitwise agreement | 513/513 each |
| All-field numerical acceptance | 512/513 |
| Runtime artifact identity | 83/83 |
| Shader include identity | 91/91 |
| Clean-build regression fields | 21/21 |

Status: `QUALITY_SCORE_PARITY_PASS_WITH_DOCUMENTED_C_MAP_EXCEPTION`.
One localized C_map tolerance exception remains. No tolerance was relaxed.
Validated input: PQ BT.2020 RGB16 PNG, 3840 x 2160 reference geometry, documented LIVE HDR viewing conditions. Exact identity with the publication's private challenge test set and supervisor acceptance remain pending.

- [Final validation report](docs/HDRVDP3_FINAL_VALIDATION_REPORT.md)
- [Dependency manifest](patches/hdrvdp3/dependencies.json)
- [Historical development documentation](docs/HDRVDP3_DEVELOPMENT_HISTORY.md)

## Compatibility and limitations

Validated on Windows 11, MSVC, Vulkan SDK 1.4.363.0 and Intel Arc Pro. The original project documents Linux builds using `compile_shaders.sh`; the updated HDR delivery has not been validated on Linux.

| Existing metric smoke test | Result |
| --- | --- |
| PSNR, SSIM, FLIP | Passed |
| FSIM | Storage-buffer alignment errors; non-finite score |
| LPIPS | Storage-buffer alignment errors; finite score |
| SVD | Descriptor-pool validation issue; finite score |

The upstream runtime comparison could not be completed due to Windows build and dependency-linking incompatibilities. The issues cannot conclusively be classified as pre-existing defects or regressions. Smoke tests are not full numerical acceptance tests.

When LPIPS is enabled, the IQM build copies `lpips.dat` beside the executable. This does not establish equivalent packaging for IQM-profile.


<!-- HDRVDP3_WINDOWS_BUILD_20261209 -->

## HDR-VDP-3: Reproducible Windows build

### Requirements

- Windows 11, x64
- Visual Studio Build Tools with C++20 support
- CMake and Ninja
- Git
- Vulkan SDK 1.4.363.0
- Vulkan 1.2 GPU with shaderFloat64 support

The validated build uses MSVC 14.51.36231 and
glslang 16.6.0 at the pinned source commit.

### 1. Prepare dependencies

Run the following commands from the repository root
in a Visual Studio Developer PowerShell.

    git submodule update --init --recursive

    git -C lib/VkFFT checkout 539be29f30ef40384f3ccd24d7884166f82cbef8

    $patch = (Resolve-Path "patches/hdrvdp3/vkfft-vulkan12.patch").Path

    git -C lib/VkFFT apply --check $patch

    git -C lib/VkFFT apply $patch

Apply the patch once to a clean VkFFT checkout.
Do not apply it again to an already patched checkout.

    git clone https://github.com/KhronosGroup/glslang.git dependencies/glslang

    git -C dependencies/glslang checkout e1b562a8bed273a02f30b59b66a5d499793cede5

Dependency versions and SHA-256 provenance are recorded in:

- patches/hdrvdp3/dependencies.json
- patches/hdrvdp3/glslang-16.6.0-source-hashes.csv

### 2. Prepare shader includes

    powershell -ExecutionPolicy Bypass -File compile_shaders.ps1 -VulkanBin "C:\VulkanSDK\1.4.363.0\Bin"

The Windows shader preparation script compiles GLSL
and compute shaders and copies two pinned corrdn
include artifacts from the repository.

All 91 original include artifacts were reproduced
with identical SHA-256 hashes during delivery validation.

### 3. Configure and build

    $glslang = (Resolve-Path "dependencies/glslang").Path

    cmake -S . -B build-hdrvdp3 -G Ninja -DCMAKE_BUILD_TYPE=Release -DHDRVDP3=ON -DIQM_HDRVDP3_DELIVERY_ONLY=OFF -DENABLE_RENDERDOC=OFF "-DIQM_GLSLANG_SOURCE_DIR=$glslang"

    cmake --build build-hdrvdp3 --target IQM --config Release --parallel 4

Expected executable:

    build-hdrvdp3/bin/IQM.exe

Expected runtime directory:

    build-hdrvdp3/runtime

### 4. Run HDR-VDP-3

Example for a decoded HDR PQ BT.2020 RGB16 image pair:

    $runtime = (Resolve-Path "build-hdrvdp3/runtime").Path

    $exe = (Resolve-Path "build-hdrvdp3/bin/IQM.exe").Path

    $test = (Resolve-Path "test.png").Path

    $reference = (Resolve-Path "reference.png").Path

    $export = Join-Path (Get-Location).Path ("hdrvdp3-results-" + (Get-Date -Format "yyyyMMdd_HHmmss_fff"))


    Push-Location "build-hdrvdp3"

    try {
        & $exe --method HDRVDP3 --input $test --ref $reference --hdrvdp3-profile live-full-gpu --hdrvdp3-encoding pq-bt2020-rgb16 --hdrvdp3-runtime $runtime --hdrvdp3-ppd 62.729130063099447 --hdrvdp3-export $export --enable-validation
    }
    finally {
        Pop-Location
    }

The example assumes the validated LIVE HDR display
geometry and HDR encoding protocol.

The production profile performs the metric computation
on the GPU. Host-side decoding, fixed parameter and
geometry preparation, and output readback remain
outside the GPU metric computation.

### 5. Validation status

- Evaluated HDR frame pairs: 513
- Distorted videos: 27
- Q: 513/513 bitwise identical
- Q_JOD: 513/513 bitwise identical
- All-field numerical acceptance: 512/513
- One localized C_map tolerance exception is documented.
- Independent build runtime artifacts: 83/83 SHA-256 exact.
- Reproduced shader includes: 91/91 SHA-256 exact.

See docs/HDRVDP3_FINAL_VALIDATION_REPORT.md for
the numerical acceptance protocol, provenance,
scope and known limitations.

The public LIVE HDR evaluation subset is not claimed
to be independently verified as the exact private
challenge test set used in the publication.

<!-- END_HDRVDP3_WINDOWS_BUILD_20261209 -->
