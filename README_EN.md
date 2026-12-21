# CTranslate2-LF (CT2-LF translation service, 0.3.0)

CTranslate2-LF wraps a locally built CTranslate2 engine as a standalone LingoFuse service node. The resident process `ct2_lf_service.exe` loads OPUS-MT English-to-Chinese and Chinese-to-English models and exposes raw-text-in / raw-text-out translation APIs on `ipc:ct2` (App name `CT2`). Pascal, C++ or any other LingoFuse client only depends on the LingoFuse runtime; it never links `ctranslate2.dll`, bundles SentencePiece, or carries model weights.

Version 0.3.0 builds on the 0.2.0 CPU/CUDA dual-variant design and adds ModelScope model hosting plus runtime downloading. The CPU/Ruy variant and the CUDA 12.6 GPU variant (which also includes a CPU/Ruy fallback) are selected by command line or Pascal client configuration. On first start the service can automatically fetch missing default models from the public ModelScope repository `PassByYou888/ctranslate2-lf-models`; explicit `python download_models.py` and offline `--check` are also supported. See [`docs/MODEL_DEPLOYMENT.md`](docs/MODEL_DEPLOYMENT.md) for the full backend matrix, model layout, downloader behavior and troubleshooting.

The repository vendors the complete upstream CTranslate2 4.9.4 C++ source under `ctranslate2/` together with SentencePiece 0.2.1 source. The top-level `CMakeLists.txt` builds CTranslate2, the SentencePiece static library and `src/ct2_lf_service.cpp` together into `ct2_lf_service.exe`; no externally prebuilt `ctranslate2.lib` is required. See [`docs/BUILD_CPP.md`](docs/BUILD_CPP.md) for the integrated CMake build, dependencies, LingoFuse runtime deployment and model download directories.

Prebuilt executables and runtime DLLs are published on Gitee Releases: <https://gitee.com/passbyyou888/CTranslate2-LF/releases/tag/v0.3.0> (Releases index: <https://gitee.com/passbyyou888/CTranslate2-LF/releases>).

## Demo screenshots

![Pascal LCL self-test on AIBASE5 with explicit CPU](docs/images/ct2lf_pascal_demo_cpu.png)

The first screenshot shows the Lazarus/FPC LCL demo `_1499_CTranslate2_LCL` on AIBASE5 (Tesla P40, driver 551.78, CUDA 12.6 variant) with `--auto --backend=cpu`, explicitly selecting the `cpu` radio button. `info` reports `backend=cpu`, `device=cpu`, `compute_type=int8`, `cuda_device_count=0`; all 8 checks PASS. Service start took 12,312 ms, English-to-Chinese 406 ms, Chinese-to-English 609 ms and the 3-item batch 406 ms.

![Pascal LCL self-test on AIBASE5 with explicit CUDA](docs/images/ct2lf_pascal_demo_gpu.png)

The second screenshot shows the same demo on AIBASE5 with `--auto --backend=gpu`, explicitly selecting the `gpu` radio button. `info` reports `backend=cuda`, `device=cuda:0`, `available_backends=["cpu","cuda"]`, `cuda_device_count=1` and `compute_type=int8`; all 8 checks PASS. Service start took 12,109 ms, English-to-Chinese 1,203 ms, Chinese-to-English 407 ms and the 3-item batch 407 ms. These two screenshots are separate forced-CPU and forced-CUDA runs, not automatic-fallback captures.

## Quick start

Prebuilt binaries are not kept in the source tree. Official packages are attached to Gitee Releases (<https://gitee.com/passbyyou888/CTranslate2-LF/releases/tag/v0.3.0>), including CPU and GPU packages with runtime scripts; build from source as described below and in [`docs/BUILD_CPP.md`](docs/BUILD_CPP.md). Model weights are never stored in Git. Install Python 3.8+ and fetch or verify the models first (the default model root is `<repo>\deploy\models` in a source checkout and `<package>\models` in an extracted release package; `--dest` overrides both):

```powershell
python download_models.py --check       # offline check of all 16 model files; exit 0 only when READY
python download_models.py               # default: fill deploy\models (or <package>\models) from ModelScope
python download_models.py --dest D:\ct2\models   # explicit model root (optional)
python download_models.py --source hf   # optional: switch back to upstream hf-mirror.com
```

Start the service and run the Pascal self-test:

```powershell
pwsh -File scripts\start_service.ps1 -Backend auto        # auto prefers the GPU variant, falls back to CPU
pwsh -File scripts\run_q_demo.ps1 -Backend auto -TimeoutSec 180
deploy\ct2lf_client.exe --mode info                       # backend/device/compute_type/models_ready ...
deploy\ct2lf_client.exe --mode shutdown                   # graceful stop
```

Service options: `--backend auto|cpu|gpu` (alias `--device`, env `CT2LF_BACKEND`, default `auto`), `--gpu-index 0`, `--compute-type auto`, `--endpoint ipc:ct2`, `--app CT2`, `--models <dir>`, `--auto-download` / `--no-auto-download` (default on, env `CT2LF_AUTO_FETCH=0` disables), `--model-source modelscope|hf` (env `CT2LF_MODEL_SOURCE`), `--inter-threads 2`, `--intra-threads 4`. `--backend gpu` exits with code 7 on the CPU variant or on a machine without a usable CUDA device and explains why on stderr. `--backend auto` prefers CUDA, falls back to CPU when unavailable, and records the reason in `info.backend_note`.

## Service API

Requests and responses are UTF-8 JSON bytes terminated by a single NUL, transported with LingoFuse `LF_ReadStringBytes` / `LF_WriteStringBytes`. The envelope is `{"ok":true,"v":1,"api":"...","data":{...},"meta":{...}}` on success and `{"ok":false,"v":1,"api":"...","error":{"code":"...","message":"..."},"meta":{...}}` on failure. App `CT2` exposes six APIs: `translate` (single text, optional `model` defaults to `auto`, `options` accepts `beam_size`, `max_decoding_length`, `repetition_penalty`), `translate_batch` (up to 256 texts, direction detected per item), `list_models`, `info` (health check and telemetry; reports status only and never triggers downloads), `tokenize`, and `shutdown`. With `model="auto"`, source text containing CJK ideographs is routed to `zh-en`, otherwise `en-zh`; for `en-zh` the service prepends `>>cmn_Hans<<` internally. Explicit `en-zh`, `zh-en` or model directory names are also accepted. Error codes currently produced are `invalid_request`, `model_not_found` and `internal`.

`info` returns `service`, `version`, `ct2`, `backend`, `backend_variant`, `backend_requested`, `backend_note`, `device`, `device_index`, `cuda_device_count`, `available_backends`, `compute_type`, `compute_type_requested`, `endpoint`, `app`, `inter_threads`, `intra_threads`, `max_concurrent`, `models_loaded`, `models_ready`, `auto_fetch`, `auto_fetch_note`, `model_source`, `models_root`, `requests`, `errors`, `uptime_s` and `protocol`.

## Repository layout

```text
src\ct2_lf_service.cpp              # service: LF registration, backends, model loading, auto-fetch, JSON envelope
include\ct2lf_api.h                 # v1 native C API declarations
ctranslate2\                        # complete upstream CTranslate2 4.9.4 C++ source (engine, CLI, third_party deps)
LF\                                 # vendored LingoFuse C/C++ runtime wrapper and nlohmann/json
LF\pascal\                          # lingofuse_import.pas / lingofuse_helper.pas (Pascal bindings copy)
third_party\sentencepiece-0.2.1\    # SentencePiece source (build directory not committed)
clients\pascal\                     # five Pascal client units + README; legacy\ keeps the old CLI client
demos\CTranslate2Pascal_LCL\        # Lazarus/FPC LCL self-test demo source snapshot (_1499)
scripts\download_models.py          # downloader: ModelScope default, HF optional, --check, range resume
scripts\start_service.ps1           # choose cpu/gpu variant and start the service in background
scripts\run_q_demo.ps1              # run the Q-drive Lazarus demo and print its result JSON
scripts\run_pascal_demo.ps1         # legacy ct2lf_client 9-check regression
download_models.py                  # root download entry forwarding to scripts\download_models.py
docs\BUILD_CPP.md                   # integrated C++ build, dependencies, LingoFuse runtime and model download guide
docs\MODEL_DEPLOYMENT.md            # multi-backend, deployment, ModelScope and downloader manual
docs\images\                        # demo screenshots (explicit CPU and explicit CUDA runs)
source-data\                        # evidence: CPU/GPU demos, explicit CPU/CUDA, Delphi compile logs, model SHA-256, legacy runs
LICENSES\ + THIRD_PARTY_NOTICES.md  # third-party licenses and model attribution
README.md / README_EN.md / llms.txt
CMakeLists.txt                      # unified CTranslate2 + SentencePiece + ct2_lf_service build entry
deploy\                             # untracked: local build/runtime tree with exe, DLLs, models and logs
```

## Model hosting and downloading

Both OPUS-MT models are hosted in the public ModelScope repository <https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models> (revision `master`): `opus-mt-en-zh/` and `opus-mt-zh-en/` each contain eight files, plus root `SHA256SUMS.txt` and `README.md`. `scripts\download_models.py` uses only the Python standard library (the optional `certifi` package, when installed, is used for HTTPS CA verification). It defaults to ModelScope and supports `--model en-zh|zh-en|all`, `--dest`, `--source modelscope|hf`, `--check`, and `--force`; the cache root can be overridden with `CT2LF_MODELS` and the source with `CT2LF_MODEL_SOURCE`. Downloads use HTTP Range resume with `.part` files, three attempts per file, and verify size plus embedded SHA-256 before renaming. Locally valid files are skipped without touching the network. `--check` is completely offline and returns 0 only when all 16 files are READY.

On startup the service checks both default model directories for all eight files. When anything is missing or incomplete and auto-download is enabled, it synchronously runs `scripts\download_models.py --source <model_source> --dest <models_root> --target service` before loading models and exposing the LingoFuse endpoint. Disable it with `--no-auto-download` or `CT2LF_AUTO_FETCH=0`; override the script with `CT2LF_DOWNLOAD_SCRIPT` or the interpreter with `CT2LF_PYTHON`. If the models root contains custom models instead of the two default OPUS-MT directories, auto-fetch is skipped. `info` and health probes only report `models_ready`, `auto_fetch` and `model_source`; they never start a download.

## Pascal interface and demo

`clients\pascal\` ships five pure Object Pascal units: `CTranslate2.Types.pas` (constants, model/service info and result records), `CTranslate2.Json.pas` (UTF-8 JSON helpers), `CTranslate2.Protocol.pas` (envelope builders and response parsers), `CTranslate2.Client.pas` (`TCT2Client` with idempotent `Connect`, `Sync` for GUI timers, `CallRaw` as the single low-level entry, hot-path retries and process-wide LingoFuse mesh reference counting), and `CTranslate2.Service.Manager.pas` (`TCT2ServiceConfig` and `TCT2ServiceManager`, resolving `gpu` then `cpu` then single-exe layouts, starting, probing and gracefully stopping the service). The units depend only on the LingoFuse Pascal bindings and runtime DLLs, never on CTranslate2 or SentencePiece; `lingofuse_import.pas` and `lingofuse_helper.pas` are vendored under `LF\pascal\`. Pascal is built with Lazarus `lazbuild` or the FPC command line, **not with PascalMake**; an external Z-core unit directory (`Z.Core`, `Z.PascalStrings`, `Z.Json`, `Z.ShellRunner`, etc., passed via `-Fu`) is still required. See [`clients/pascal/README.md`](clients/pascal/README.md).

`demos\CTranslate2Pascal_LCL\` is the source snapshot of the Lazarus 4.8 + FPC 3.2.2 + LCL visual self-test `_1499_CTranslate2_LCL` (deployed copy lives at `Q:\CTranslate2Pascal_Demo\`). It offers `auto / cpu / gpu` radio buttons and a Start button, runs `service_start`, `info_backend`, `list_models`, `translate_en_zh`, `translate_zh_en`, `tokenize`, `translate_batch`, `error_model_not_found`, writes `_result.json`, `_run.log`, `_service.log` and `_screen.png`, and supports `--auto` unattended runs. Build with `lazbuild --build-all demos\CTranslate2Pascal_LCL\_1499_CTranslate2_LCL\_1499_CTranslate2_LCL.lpi`; the project outputs the exe into `..\Binary` and intermediate files into `..\Temp`.

## Building from source

Requirements: Windows x64, Visual Studio 2022 (MSVC x64), CMake 3.24+, Windows SDK, plus NVIDIA CUDA Toolkit 12.x (tested with 12.6) for the GPU variant. The complete CTranslate2 4.9.4 C++ source is vendored under `ctranslate2\` and SentencePiece 0.2.1 under `third_party\sentencepiece-0.2.1\`; the top-level `CMakeLists.txt` builds both together with `src\ct2_lf_service.cpp` (`CT2LF_BUNDLED_CT2=ON`, `CT2LF_BUNDLED_SPM=ON` by default), with no external prebuilt `ctranslate2.lib` or `sentencepiece.lib` needed. LingoFuse runtime DLLs are not committed; point `LINGOFUSE_BIN_DIR` at a directory containing `LingoFuse64.dll`, `z_ipc_64.dll`, `mimalloc64.dll` and `mimalloc-redirect.dll` (default `X:/LingoFuse/Binary`), and post-build stages them next to the exe.

```powershell
# CPU variant -> build-cpu\Release
cmake -S . -B build-cpu -G "Visual Studio 17 2022" -A x64 `
  -DCT2LF_BACKEND=cpu -DLINGOFUSE_BIN_DIR="X:/LingoFuse/Binary"
cmake --build build-cpu --config Release --parallel 16

# GPU variant -> build-gpu\Release (CUDA_PATH points at CUDA 12.x; default archs 61/75/86/89)
$env:CUDA_PATH = 'C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v12.6'
cmake -S . -B build-gpu -G "Visual Studio 17 2022" -A x64 `
  -DCT2LF_BACKEND=gpu -DLINGOFUSE_BIN_DIR="X:/LingoFuse/Binary" `
  -DCUDA_BIN_DIR="C:/Program Files/NVIDIA GPU Computing Toolkit/CUDA/v12.6/bin"
cmake --build build-gpu --config Release --parallel 16
```

The integrated build produces `build-cpu\Release\ct2_lf_service.exe`, `ctranslate2.dll` and the four LingoFuse runtime DLLs; the GPU variant adds `cudart64_12.dll`, `cublas64_12.dll` and `cublasLt64_12.dll`. The upstream CLI `ct2-translator.exe` is also built by default under `build-*\ctranslate2-build\cli\Release\` (copy `ctranslate2.dll` next to it before running); disable it with `-DCT2LF_BUILD_CT2_CLI=OFF`. CTranslate2 is built with `WITH_MKL=OFF`, `WITH_DNNL=OFF`, `WITH_RUY=ON`, `WITH_CUDNN=OFF`, `OPENMP_RUNTIME=COMP` and `BUILD_TESTS=OFF`; the GPU variant adds `WITH_CUDA=ON` and `CMAKE_CUDA_ARCHITECTURES=61-real;75-real;86-real;89-real;86-virtual`. The legacy external-prebuilt fallback remains available with `-DCT2LF_BUNDLED_CT2=OFF -DCT2_ROOT=... -DCT2_LIB=...`; see [`docs/BUILD_CPP.md`](docs/BUILD_CPP.md) for every variable, dependency and model directory detail.

## Verification results

On 2026-12-21 AIBASE4 (Windows, no NVIDIA GPU) rebuilt both service variants and reran the Lazarus demo: local `--backend=auto` used the GPU variant with CPU fallback and passed 8/8 (`source-data\demo\_1499_CTranslate2_LCL_result.json`). Translations were `Hello, world! Welcome to CTranslate2 with LingoFuse.` to `欢迎来到CTranslate2 与林道佛斯` and `今天天气很好，我们一起去公园散步吧。` to `It's a nice day today, nice weather today. Let's go for a walk in the park and take a walk in the park.`; timings were 12,375 ms service start, 406 ms en-zh, 704 ms zh-en and 500 ms batch. Forced `--backend gpu` on the GPU variant without a card returns exit code 7. An empty models root with `--no-auto-download` returns exit 2 without creating directories. An empty models root with defaults auto-fetched all 16 files from ModelScope and passed `--check`. A `.part` file truncated to 5 MB resumed and passed `--check`. With models present the downloader only verifies locally and skips without network. The fallback source was also verified: `--model en-zh --source hf --dest <tmp>` downloaded all 8 files from hf-mirror.com in 167.8 s with identical SHA-256 values, then `--check` reported en-zh READY and zh-en NOT_READY as expected.

On HPC888 (NVIDIA GeForce GTX TITAN X 12 GB + Tesla P40 24 GB, driver 561.17, CUDA Toolkit 12.6) the GPU variant with `--backend=gpu` reported `backend=cuda`, `device=cuda:0`, `cuda_device_count=1`, `available_backends=["cpu","cuda"]`, `models_loaded=2`, `models_ready=true`. `compute_type auto` skipped `int8_float16` and `float16` because CTranslate2 judged efficient computation unsupported on that device and settled on `int8`; explicit `--compute-type float32` also worked (models loaded in 683 ms and 644 ms). The Pascal LCL demo with `--backend=gpu --auto` passed 8/8 (`source-data\gpu\gpu_demo_result.json`): 8,516 ms service start, 297 ms en-zh, 203 ms zh-en and 203 ms batch, translation `欢迎来到CTranslate2 与林多佛斯`. With `--backend=auto` on HPC888 the service selected `cuda:0` automatically. Evidence is under `source-data\gpu\` (`gpu_probe.out`, `probe_auto.out`, `probe_float32.out`, `probe_int8_float16.err`, `probe_float16.err`, `nvidia_smi.txt`, `gpu_demo_result.json`, `gpu_demo_run.log`, `gpu_demo_service.log`, `gpu_demo_screen.png`).

On the evening of 2026-12-21, AIBASE5 (Tesla P40 24 GB, driver 551.78, CUDA 12.6 variant) rebuilt the Lazarus/FPC demo and ran two explicit backend selections. `--auto --backend=cpu` selected the `cpu` radio button and passed 8/8 (`source-data\cpu_explicit\result.json`) with `backend=cpu`, `device=cpu`, `compute_type=int8`, `cuda_device_count=0`, 12,312 ms service start, 406 ms en-zh, 609 ms zh-en and 406 ms batch. `--auto --backend=gpu` selected the `gpu` radio button and passed 8/8 (`source-data\gpu_explicit\result.json`) with `backend=cuda`, `device=cuda:0`, `compute_type=int8`, `cuda_device_count=1`, `available_backends=["cpu","cuda"]`, 12,109 ms service start, 1,203 ms en-zh, 407 ms zh-en and 407 ms batch. The latest screenshots and logs are under `source-data\cpu_explicit\` and `source-data\gpu_explicit\`. Separately, the five Pascal client units passed RAD Studio 37.0 `dcc32.exe` / `dcc64.exe` compile-only compatibility checks for Win32 and Win64 (exit 0); no Delphi demo is provided and Delphi runtime execution was not tested (logs under `source-data\delphi_compile\`).

### Integrated-build verification (2026-12-21, AIBASE1 / AIBASE5)

- Integrated C++ CPU build: on AIBASE1 (Windows x64, VS2022, CMake 3.31.2, no NVIDIA GPU), the top-level `CMakeLists.txt` configured and built `ct2_lf_service.exe` (638,976 B), `ctranslate2.dll` (3,154,944 B), the four LingoFuse DLLs and `ct2-translator.exe` (263,168 B) from `ctranslate2\`, `third_party\sentencepiece-0.2.1\` and `src\ct2_lf_service.cpp`. Running the Lazarus 4.8 / FPC 3.2.2 demo `_1499_CTranslate2_LCL --auto --backend=cpu` against that build passed 8/8 with `backend=cpu`, `device=cpu`, `compute_type=int8`, `models_loaded=2`; timings were 14,500 ms service start, 407 ms en-zh, 703 ms zh-en and 391 ms for the 3-item batch.
- Integrated C++ GPU/CUDA build: on AIBASE1, `-DCT2LF_BACKEND=gpu` with CUDA Toolkit 12.6 built the CUDA variant `ct2_lf_service.exe` (641,024 B), `ctranslate2.dll` (45,250,048 B) and staged `cudart64_12.dll`, `cublas64_12.dll`, `cublasLt64_12.dll` plus the four LingoFuse DLLs. The same binaries were copied to shared storage and run on AIBASE5 (Tesla P40, driver 551.78) with `--backend gpu`: `info` reported `backend=cuda`, `device=cuda:0`, `cuda_device_count=1`, `available_backends=["cpu","cuda"]`, `compute_type=int8`, `models_loaded=2` and `models_ready=true`; `ct2lf_client --mode demo` passed 9/9 (en-zh 384 ms, zh-en 500 ms, mixed batch 1,152 ms).
- Model downloader and root detection: `python scripts\download_models.py --check --dest <models>` reported both `opus-mt-en-zh` and `opus-mt-zh-en` READY (exit 0); in a simulated release layout (`<root>\scripts\download_models.py` + `<root>\cpu\`), `--check` resolved the default model root to `<root>\models` (NOT_READY, exit 1 with no models present, as expected).
- Release package smoke test: in the staged CPU package, `scripts\start_service.ps1 -Backend cpu` resolved the package root and selected `cpu\`; `ct2lf_client.exe --mode info` and `--mode shutdown` both succeeded. Final archives and split volumes are attached to Gitee Releases.

## Known boundaries

Only Windows x64 has been built and verified; Linux, macOS and other compilers are untested and need independent verification. Delphi coverage is compile-only compatibility with RAD Studio 37.0 `dcc32` / `dcc64` for Win32 and Win64 (exit 0); runtime remains FPC-first and no Delphi demo is included. GPU testing covers the GTX TITAN X on HPC888 (probes and older demo) and the Tesla P40 on AIBASE5 (explicit `--backend=gpu` 8/8 PASS). CTranslate2 reported `cuda_device_count=1` on HPC888 even though `nvidia-smi` lists two GPUs; other GPUs and multi-GPU `--gpu-index` are untested. On the GTX TITAN X, `int8_float16` and `float16` were rejected by CTranslate2 and the service fell back to `int8`; on Tesla P40 `compute_type` settled on `int8`, and newer GPUs may settle differently depending on their actual log. The CUDA CTranslate2 build used `WITH_CUDNN=OFF`, so cuDNN paths were not verified. Upstream CTranslate2 unit tests were not compiled or run (`BUILD_TESTS=OFF`, counted as skipped); verification covers engine compilation and CT2-LF end-to-end service/client paths. OPUS-MT is a small model and may repeat or transliterate short sentences; this is model behavior, not an API error. Long-run 1000-request stress tests, throughput/VRAM benchmarks, the HTTP bridge, MCP tools and cross-machine `tcp:` mesh are not done. LingoFuse source and knowledge base were kept read-only throughout.

## License and security

Project source is MIT licensed (see [`LICENSE`](LICENSE)). Third-party components and model attribution are listed item by item in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) and [`LICENSES/`](LICENSES/README.md): CTranslate2 MIT, SentencePiece Apache-2.0, LingoFuse MIT, nlohmann/json MIT, OPUS-MT en-zh Apache-2.0 and OPUS-MT zh-en CC-BY-4.0. Model weights live only in the public ModelScope repository and are never committed to Git or attached as large release files. No accounts, passwords or API tokens appear in source, docs, logs or public knowledge pages.

## Data sources and docs

- [`docs/BUILD_CPP.md`](docs/BUILD_CPP.md): integrated CTranslate2 + SentencePiece + service CMake build, dependencies, LingoFuse runtime and model download directories
- [`docs/MODEL_DEPLOYMENT.md`](docs/MODEL_DEPLOYMENT.md): backends, `info` fields, deployment, ModelScope and downloader, troubleshooting
- [`clients/pascal/README.md`](clients/pascal/README.md): Pascal units, compiler flags (Lazarus/FPC, no PascalMake) and method reference
- [`demos/CTranslate2Pascal_LCL/README.md`](demos/CTranslate2Pascal_LCL/README.md): Lazarus demo UI, click path and artifacts
- [`source-data/`](source-data/): build logs, CPU/GPU demo results, explicit CPU/CUDA runs, Delphi compile logs, model SHA-256 and ModelScope manifest
- Gitee Releases packages: <https://gitee.com/passbyyou888/CTranslate2-LF/releases/tag/v0.3.0>
- ModelScope model repository: <https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models>