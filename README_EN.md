# CTranslate2-LF (CT2-LF translation service, 0.3.0)

CTranslate2-LF wraps a locally built CTranslate2 engine as a standalone LingoFuse service node. The resident process `ct2_lf_service.exe` loads OPUS-MT English-to-Chinese and Chinese-to-English models and exposes raw-text-in / raw-text-out translation APIs on `ipc:ct2` (App name `CT2`). Pascal, C++ or any other LingoFuse client only depends on the LingoFuse runtime; it never links `ctranslate2.dll`, bundles SentencePiece, or carries model weights.

Version 0.3.0 builds on the 0.2.0 CPU/CUDA dual-variant design and adds ModelScope model hosting plus runtime downloading. The CPU/Ruy variant and the CUDA 12.6 GPU variant (which also includes a CPU/Ruy fallback) are selected by command line or Pascal client configuration. On first start the service can automatically fetch missing default models from the public ModelScope repository `PassByYou888/ctranslate2-lf-models`; explicit `python download_models.py` and offline `--check` are also supported. See [`docs/MODEL_DEPLOYMENT.md`](docs/MODEL_DEPLOYMENT.md) for the full backend matrix, model layout, downloader behavior and troubleshooting.

## Demo screenshots

![Pascal LCL self-test on AIBASE4 with CPU fallback](docs/images/ct2lf_pascal_demo_cpu.png)

The first screenshot shows the Lazarus/FPC LCL demo `_1499_CTranslate2_LCL` on AIBASE4 (no NVIDIA GPU) with `--backend=auto`: the manager prefers `gpu\ct2_lf_service.exe`, CTranslate2 reports 0 CUDA devices, the service falls back to CPU, and all 8 checks PASS in 12.4 seconds.

![Pascal LCL self-test on HPC888 with CUDA GPU](docs/images/ct2lf_pascal_demo_gpu.png)

The second screenshot shows the same demo on HPC888 (NVIDIA GeForce GTX TITAN X, driver 561.17) with `--backend=gpu`: `info` reports `backend=cuda`, `device=cuda:0`, `available_backends=["cpu","cuda"]`, `compute_type` automatically settles on `int8`, and all 8 checks PASS. Service start took about 8.5 seconds, English-to-Chinese 297 ms, Chinese-to-English 203 ms and the 3-item batch 203 ms. HPC888 was used only as a temporary GPU test runner; the copied test package was removed afterwards and all source work and normal deployment stay on the local AIBASE4 machine.

## Quick start

Prebuilt binaries are not kept in the source tree. Official packages (`deploy\cpu\`, `deploy\gpu\`, clients and runtime DLLs) are attached to GitHub Releases; build from source as described below. Model weights are never stored in Git. Install Python 3.8+ and fetch or verify the models first:

```powershell
python download_models.py --check       # offline check of all 16 model files; exit 0 only when READY
python download_models.py               # default: fill deploy\models from ModelScope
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
.
├─ src\ct2_lf_service.cpp             # service: LF registration, backends, model loading, auto-fetch, JSON envelope
├─ include\ct2lf_api.h                # v1 native C API declarations
├─ LF\                                # vendored LingoFuse C/C++ runtime wrapper and nlohmann/json
├─ third_party\sentencepiece-0.2.1\   # SentencePiece source (build directory not committed)
├─ clients\pascal\                    # five Pascal client units + README; legacy\ keeps the old CLI client
├─ demos\CTranslate2Pascal_LCL\       # Lazarus/FPC LCL self-test demo source snapshot (_1499)
├─ scripts\
│  ├─ download_models.py              # downloader: ModelScope default, HF optional, --check, range resume
│  ├─ start_service.ps1               # choose cpu/gpu variant and start the service in background
│  ├─ run_q_demo.ps1                  # run the Q-drive Lazarus demo and print its result JSON
│  └─ run_pascal_demo.ps1             # legacy ct2lf_client 9-check regression
├─ download_models.py                 # root download entry forwarding to scripts\download_models.py
├─ docs\MODEL_DEPLOYMENT.md           # multi-backend, deployment, ModelScope and downloader manual
├─ docs\images\                       # demo screenshots (CPU and GPU runs)
├─ source-data\                       # evidence: build log, CPU/GPU demo runs, model SHA-256, legacy runs
├─ LICENSES\ + THIRD_PARTY_NOTICES.md # third-party licenses and model attribution
├─ README.md / README_EN.md / llms.txt
├─ CMakeLists.txt
└─ deploy\ (untracked: local build/runtime tree with exe, DLLs, models and logs)
```

## Model hosting and downloading

Both OPUS-MT models are hosted in the public ModelScope repository <https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models> (revision `master`): `opus-mt-en-zh/` and `opus-mt-zh-en/` each contain eight files, plus root `SHA256SUMS.txt` and `README.md`. `scripts\download_models.py` uses only the Python standard library (the optional `certifi` package, when installed, is used for HTTPS CA verification). It defaults to ModelScope and supports `--model en-zh|zh-en|all`, `--dest`, `--source modelscope|hf`, `--check`, and `--force`; the cache root can be overridden with `CT2LF_MODELS` and the source with `CT2LF_MODEL_SOURCE`. Downloads use HTTP Range resume with `.part` files, three attempts per file, and verify size plus embedded SHA-256 before renaming. Locally valid files are skipped without touching the network. `--check` is completely offline and returns 0 only when all 16 files are READY.

On startup the service checks both default model directories for all eight files. When anything is missing or incomplete and auto-download is enabled, it synchronously runs `scripts\download_models.py --source <model_source> --dest <models_root> --target service` before loading models and exposing the LingoFuse endpoint. Disable it with `--no-auto-download` or `CT2LF_AUTO_FETCH=0`; override the script with `CT2LF_DOWNLOAD_SCRIPT` or the interpreter with `CT2LF_PYTHON`. If the models root contains custom models instead of the two default OPUS-MT directories, auto-fetch is skipped. `info` and health probes only report `models_ready`, `auto_fetch` and `model_source`; they never start a download.

## Pascal interface and demo

`clients\pascal\` ships five pure Object Pascal units: `CTranslate2.Types.pas` (constants, model/service info and result records), `CTranslate2.Json.pas` (UTF-8 JSON helpers), `CTranslate2.Protocol.pas` (envelope builders and response parsers), `CTranslate2.Client.pas` (`TCT2Client` with idempotent `Connect`, `Sync` for GUI timers, `CallRaw` as the single low-level entry, hot-path retries and process-wide LingoFuse mesh reference counting), and `CTranslate2.Service.Manager.pas` (`TCT2ServiceConfig` and `TCT2ServiceManager`, resolving `gpu` then `cpu` then single-exe layouts, starting, probing and gracefully stopping the service). The units depend only on the LingoFuse Pascal bindings and runtime DLLs, never on CTranslate2 or SentencePiece. See [`clients/pascal/README.md`](clients/pascal/README.md).

`demos\CTranslate2Pascal_LCL\` is the source snapshot of the Lazarus 4.8 + FPC 3.2.2 + LCL visual self-test `_1499_CTranslate2_LCL` (deployed copy lives at `Q:\CTranslate2Pascal_Demo\`). It offers `auto / cpu / gpu` radio buttons and a Start button, runs `service_start`, `info_backend`, `list_models`, `translate_en_zh`, `translate_zh_en`, `tokenize`, `translate_batch`, `error_model_not_found`, writes `_result.json`, `_run.log`, `_service.log` and `_screen.png`, and supports `--auto` unattended runs. Build with `lazbuild --build-all demos\CTranslate2Pascal_LCL\_1499_CTranslate2_LCL\_1499_CTranslate2_LCL.lpi`; the project outputs the exe into `..\Binary` and intermediate files into `..\Temp`.

## Building from source

Requirements: Windows x64, Visual Studio 2022 (MSVC, tested with MSBuild 17.14.60), CMake 3.20+, built CTranslate2 CPU and CUDA 12.6 trees, a SentencePiece 0.2.1 static library and LingoFuse runtime DLLs. `CMakeLists.txt` selects variants with cache variable `CT2LF_BACKEND=cpu|gpu`; defaults include `CT2_ROOT=D:/git/CTranslate2`, and you can override `CT2_ROOT`, `CT2_BUILD_SUBDIR`, `CT2_LIB`, `SPM_LIB`, `CUDA_BIN_DIR`. SentencePiece source is under `third_party\sentencepiece-0.2.1\`; build `sentencepiece.lib` (MSVC x64 Release) into `third_party\sentencepiece-build\src\Release\` (that build directory is not committed).

```powershell
# CPU variant -> build\Release
cmake -S . -B build -G "Visual Studio 17 2022" -A x64 -DCT2LF_BACKEND=cpu
cmake --build build --config Release

# GPU variant -> build-gpu\Release (CUDA_PATH points at CUDA 12.x)
$env:CUDA_PATH = 'C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v12.6'
cmake -S . -B build-gpu -G "Visual Studio 17 2022" -A x64 -DCT2LF_BACKEND=gpu
cmake --build build-gpu --config Release
```

Post-build stages `ctranslate2.dll`, the four LingoFuse runtime DLLs, and for the GPU variant `cudart64_12.dll`, `cublas64_12.dll` and `cublasLt64_12.dll` next to the exe. Place them under `deploy\cpu\` and `deploy\gpu\` sharing `deploy\models\`. CTranslate2 upstream was built with `WITH_CUDA=ON`, `WITH_CUDNN=OFF`, `WITH_MKL=OFF`, `WITH_RUY=ON`, `OPENMP_RUNTIME=COMP`, `BUILD_TESTS=OFF`, `CMAKE_CUDA_ARCHITECTURES=61-real;75-real;86-real;89-real;86-virtual` at commit `767f1168`.

## Verification results

On 2026-12-21 AIBASE4 (Windows, no NVIDIA GPU) rebuilt both service variants and reran the Lazarus demo: local `--backend=auto` used the GPU variant with CPU fallback and passed 8/8 (`source-data\demo\_1499_CTranslate2_LCL_result.json`). Translations were `Hello, world! Welcome to CTranslate2 with LingoFuse.` to `欢迎来到CTranslate2 与林道佛斯` and `今天天气很好，我们一起去公园散步吧。` to `It's a nice day today, nice weather today. Let's go for a walk in the park and take a walk in the park.`; timings were 12,375 ms service start, 406 ms en-zh, 704 ms zh-en and 500 ms batch. Forced `--backend gpu` on the GPU variant without a card returns exit code 7. An empty models root with `--no-auto-download` returns exit 2 without creating directories. An empty models root with defaults auto-fetched all 16 files from ModelScope and passed `--check`. A `.part` file truncated to 5 MB resumed and passed `--check`. With models present the downloader only verifies locally and skips without network. The fallback source was also verified: `--model en-zh --source hf --dest <tmp>` downloaded all 8 files from hf-mirror.com in 167.8 s with identical SHA-256 values, then `--check` reported en-zh READY and zh-en NOT_READY as expected.

On HPC888 (NVIDIA GeForce GTX TITAN X 12 GB + Tesla P40 24 GB, driver 561.17, CUDA Toolkit 12.6) the GPU variant with `--backend=gpu` reported `backend=cuda`, `device=cuda:0`, `cuda_device_count=1`, `available_backends=["cpu","cuda"]`, `models_loaded=2`, `models_ready=true`. `compute_type auto` skipped `int8_float16` and `float16` because CTranslate2 judged efficient computation unsupported on that device and settled on `int8`; explicit `--compute-type float32` also worked (models loaded in 683 ms and 644 ms). The Pascal LCL demo with `--backend=gpu --auto` passed 8/8 (`source-data\gpu\gpu_demo_result.json`): 8,516 ms service start, 297 ms en-zh, 203 ms zh-en and 203 ms batch, translation `欢迎来到CTranslate2 与林多佛斯`. With `--backend=auto` on HPC888 the service selected `cuda:0` automatically. Evidence is under `source-data\gpu\` (`gpu_probe.out`, `probe_auto.out`, `probe_float32.out`, `probe_int8_float16.err`, `probe_float16.err`, `nvidia_smi.txt`, `gpu_demo_result.json`, `gpu_demo_run.log`, `gpu_demo_service.log`, `gpu_demo_screen.png`).

## Known boundaries

Only Windows x64 has been built and verified; Linux, macOS and other compilers are untested and need independent verification. GPU testing covered the GTX TITAN X on HPC888 only; `cuda_device_count=1` was reported by CTranslate2 even though `nvidia-smi` lists two GPUs, and Tesla P40, other GPUs and multi-GPU `--gpu-index` are untested. On the GTX TITAN X, `int8_float16` and `float16` were rejected by CTranslate2 and the service fell back to `int8`; newer GPUs may settle on `int8_float16` or `float16` depending on their actual log. The CUDA CTranslate2 build used `WITH_CUDNN=OFF`, so cuDNN paths were not verified. Upstream CTranslate2 unit tests were not compiled or run (`BUILD_TESTS=OFF`, counted as skipped); verification covers engine compilation and CT2-LF end-to-end service/client paths. OPUS-MT is a small model and may repeat or transliterate short sentences; this is model behavior, not an API error. Long-run 1000-request stress tests, throughput/VRAM benchmarks, the HTTP bridge, MCP tools and cross-machine `tcp:` mesh are not done. LingoFuse source and knowledge base were kept read-only throughout.

## License and security

Project source is MIT licensed (see [`LICENSE`](LICENSE)). Third-party components and model attribution are listed item by item in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) and [`LICENSES/`](LICENSES/README.md): CTranslate2 MIT, SentencePiece Apache-2.0, LingoFuse MIT, nlohmann/json MIT, OPUS-MT en-zh Apache-2.0 and OPUS-MT zh-en CC-BY-4.0. Model weights live only in the public ModelScope repository and are never committed to Git or attached as large release files. No accounts, passwords or API tokens appear in source, docs, logs or public knowledge pages.

## Data sources and docs

- [`docs/MODEL_DEPLOYMENT.md`](docs/MODEL_DEPLOYMENT.md): backends, `info` fields, deployment, ModelScope and downloader, troubleshooting
- [`clients/pascal/README.md`](clients/pascal/README.md): Pascal units, compiler flags and method reference
- [`demos/CTranslate2Pascal_LCL/README.md`](demos/CTranslate2Pascal_LCL/README.md): Lazarus demo UI, click path and artifacts
- [`source-data/`](source-data/): build logs, CPU/GPU demo results, model SHA-256 and ModelScope manifest
- ModelScope model repository: <https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models>