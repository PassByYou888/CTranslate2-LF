# CTranslate2-LF

> **Z-series open-source navigation**: this project is part of the Z-series open-source ecosystem. Project entry [zpascal.net/capability/ctranslate2.html](https://zpascal.net/capability/ctranslate2.html) · Capability and download overview [zpascal.net](https://zpascal.net/) · Desktop workbench [Z-Studio](https://zpascal.net/zstudio.html) · GitHub [@PassByYou888](https://github.com/PassByYou888) · Feedback [Issues](https://github.com/PassByYou888/CTranslate2-LF/issues)

> Chinese version: [README.md](README.md) | English version: [README_EN.md](README_EN.md)

> **Development philosophy: human-centered, AI-assisted.** All of Lao Zhang's projects follow this principle: without AI, people can still competently take over and continue the existing development. For example, you can take a repository's code and carry on development completely independently of AI, relying on the source code, documentation and standard engineering workflows; AI is a force that accelerates development, not a barrier to taking over a project.

**CTranslate2-LF (CT2-LF): an open-source LingoFuse application-level translation service node `ipc:ct2` that packages upstream OpenNMT/CTranslate2 4.9.4 with OPUS-MT English-Chinese and Chinese-English models. CPU/Ruy and NVIDIA CUDA backends are explicitly selectable by the caller, with built-in model downloading and offline verification, a C++ service and a Pascal/Lazarus client; MIT.**

> **Author's note**: CTranslate2 is a high-performance C++ translation inference engine, and LingoFuse is a cross-language RPC and inter-process communication runtime. This repository connects the two into a ready-to-use local translation service: the engine source is shipped with the repository, the service is built once, and Pascal, C++ or any other LingoFuse client only needs an endpoint name to call it. It does not copy the whole engine into every application, nor is it a GPU-only black box; CPU and CUDA are selected explicitly by the user, and models can be fetched automatically by a script, making it practical to deploy on development machines, machines without a GPU and machines with an NVIDIA GPU.

---

## Where you are now

If this is your first time here, read in this order:

1. **What this repository is for** — a three-minute overview of what it contains, what it does and who it is for.
2. **Upstream influence and integration workload** — the real scale of CTranslate2 4.9.4 and the LingoFuse service layer, and what this project adds.
3. **Application-level unified endpoint value** — why callers can use a translation endpoint without linking the engine DLL.
4. **Repository layout and usage** — directories, prebuilt packages, model download, service startup, Pascal interface and integrated C++ build.
5. **Project status and boundaries** — CPU/CUDA verification results, Delphi compile-only coverage and untested areas.
6. **All demo screenshots** — the two Lazarus/FPC self-test screenshots are collected at the end of this file; read the body first and scroll to the end for the UI.

For model and backend deployment details, see [docs/MODEL_DEPLOYMENT.md](docs/MODEL_DEPLOYMENT.md); for an integrated C++ source build, see [docs/BUILD_CPP.md](docs/BUILD_CPP.md); to consume the Pascal units directly, see [clients/pascal/README.md](clients/pascal/README.md); for an LLM-oriented repository index, hand [llms.txt](llms.txt) to your agent.

---

## What this repository is for

- **Deploy once, call from any LingoFuse client**: the resident process `ct2_lf_service.exe` exposes six APIs on `ipc:ct2` (App name `CT2`): `translate`, `translate_batch`, `list_models`, `info`, `tokenize` and `shutdown`. Pascal, C++ and other callers only depend on the LingoFuse runtime; they never link `ctranslate2.dll`, bundle SentencePiece or carry model weights.
- **CPU and CUDA backends with explicit selection**: the service supports `--backend auto|cpu|gpu` (alias `--device`, environment variable `CT2LF_BACKEND`). The CPU variant uses Ruy; the GPU variant uses CUDA 12.x with a built-in CPU/Ruy fallback. `--backend cpu` and `--backend gpu` force the respective backend, while `--backend auto` prefers CUDA, falls back to CPU when unavailable and records the reason in `info.backend_note`.
- **Self-fetching models with offline verification**: model weights are never committed. `download_models.py` at the repository root and `scripts/download_models.py` fetch the OPUS-MT English-Chinese and Chinese-English models from the public ModelScope repository by default, with HTTP Range resume, SHA-256 verification, a fully offline `--check` and an `--source hf` fallback. The service can also fetch missing models automatically on first start.
- **Engine source included, one CMake build**: `ctranslate2/` contains the complete upstream CTranslate2 4.9.4 C++ source and `third_party/sentencepiece-0.2.1/` contains SentencePiece 0.2.1 source. The top-level `CMakeLists.txt` builds CTranslate2, the SentencePiece static library and `src/ct2_lf_service.cpp` together into the service and runtime DLLs, with no external prebuilt `ctranslate2.lib`.
- **First-class Pascal client and Lazarus/FPC self-test**: `clients/pascal/` provides five pure Object Pascal units, and `demos/CTranslate2Pascal_LCL/` provides the Lazarus 4.8 + FPC 3.2.2 + LCL visual self-test `_1499_CTranslate2_LCL`. Explicit CPU and explicit CUDA evidence are included; Delphi is verified for compile-only compatibility.
- **Auditable engineering evidence**: `source-data/` publishes build logs, CPU/CUDA demo results, explicit CPU/CUDA runs, Delphi compile logs, model SHA-256 values and the ModelScope manifest so the claims in this README can be checked.

### Upstream influence and integration workload

[OpenNMT/CTranslate2](https://github.com/OpenNMT/CTranslate2) is a widely used C++ inference engine in the NLP community. The CTranslate2 4.9.4 version used here has roughly 4.8k stars and 571 forks on GitHub; its core engine (`src/`, `include/`, `cli/`) contains about 396 C/C++/CUDA source files and about 74,948 lines of code, alongside about 6,546 third-party C/C++ header and dependency files.

This repository is not a thin command-line wrapper around CTranslate2. It provides a complete, independently deployable cross-language integration:

- **C++ service layer**: `src/ct2_lf_service.cpp` is about 1,199 lines and implements LingoFuse registration and request dispatch, CPU/CUDA backend selection, `compute_type` fallback, model loading and directory probing, missing-model auto-fetch, a UTF-8 JSON envelope, batch translation and graceful shutdown.
- **Pascal client layer**: five units under `clients/pascal/`, about 2,165 lines, wrap types, JSON, protocol, `TCT2Client` and `TCT2ServiceManager`, handling connection reuse, hot-path retries, process-wide mesh reference counting and service start/probe/graceful stop.
- **Model operations layer**: `scripts/download_models.py` is about 298 lines and uses only the Python standard library to implement ModelScope downloading by default, an hf-mirror fallback, HTTP Range resume, size and SHA-256 checks, offline `--check`, plus a root-level forwarding entry point.
- **Build and delivery layer**: the root `CMakeLists.txt` builds upstream CTranslate2, SentencePiece and the service layer together; release scripts for the CPU package and split GPU volumes, a Lazarus demo snapshot and complete verification data sources are included.

### Application-level unified translation endpoint

Most callers only want to translate a sentence from Chinese to English or from English to Chinese; they do not want to manage CTranslate2 model directories, SentencePiece vocabularies, CUDA runtime DLLs or `compute_type`. **CTranslate2-LF is positioned as the unified translation endpoint on the LingoFuse application side**: once the local service process is running, a client uses the same `ipc:ct2` endpoint for single-sentence translation, batch translation, tokenization, model listing, health checks and shutdown.

Integration overhead for application developers is low:

- **No engine dependency in the caller**: no `ctranslate2.dll`, no SentencePiece and no model weights need to be linked or bundled; the Pascal client only needs the LingoFuse runtime DLLs and the bundled Z units (`clients\pascal\zcore`, `clients\pascal\render`).
- **One endpoint covers both directions**: `translate` accepts `model="auto"` and picks `zh-en` or `en-zh` from whether the text contains CJK ideographs; `translate_batch` handles up to 256 items and detects direction per item.
- **Deployable in either variant**: use the CPU package on a development machine; on a machine with an NVIDIA GPU, switch to the GPU package and verify CUDA with `--backend gpu` without changing caller code.
- **Models can be prepared ahead of time or fetched on first start**: offline deployments can run `download_models.py` once and start with `--no-auto-download` or `CT2LF_AUTO_FETCH=0`; online deployments can let the service fetch models on startup.

### When to use it

- LingoFuse applications that need local English-Chinese and Chinese-English translation inside a Windows x64 desktop program, command-line tool or background service.
- Teams that want to validate CPU functionality on a development machine and then switch to a CUDA variant on an NVIDIA GPU machine.
- Pascal / Lazarus / FPC developers who want to call a translation service without linking a C++ inference library into their Pascal project.
- Engineers who want to review the integrated build of CTranslate2 4.9.4, SentencePiece and the service layer from source.
- Isolated environments that need to run offline after downloading the models once.

### Demo screenshots

The two real self-test screenshots are collected in **All demo screenshots** at the end of this file. The body keeps only functionality and build instructions; scroll to the end after reading to see the explicit CPU and explicit CUDA UI runs.

---

## Standalone component note

This repository started as a local translation service node for LingoFuse and was then packaged as an independent repository containing the complete upstream CTranslate2 4.9.4 C++ source, SentencePiece 0.2.1 source, the LingoFuse runtime wrapper and Pascal bindings copy, the C++ service layer, Pascal client units, a Lazarus demo source snapshot, the model downloader and verification data sources.

It is **not** an official OpenNMT repository and **not** an official LingoFuse repository. `ctranslate2/`, `third_party/sentencepiece-0.2.1/` and `LF/` retain their upstream licenses and attribution; the new service layer, Pascal client, scripts and documentation are released under the MIT license in the root `LICENSE`. Model weights are not committed to Git or attached as large release files; they are hosted separately in the public ModelScope repository. You may copy, modify, distribute and integrate this repository, or use only its service, Pascal units or model downloader in another project.

---

## Licensing and legal risk checklist (read before use)

> This section is not legal advice and does not provide a warranty of clean title. For commercial use, redistribution or app-store distribution, consult a qualified lawyer in your jurisdiction.

- **Project-wide license**: the new service layer, Pascal client, scripts, demos and documentation are released under the MIT license in the root `LICENSE` (Copyright (c) 2026 Lao Zhang); redistributions must retain the copyright and license notice. Third-party source and models retain their original licenses and are not relicensed by the repository's MIT license.
- **Third-party component licenses**: `ctranslate2/` is CTranslate2 4.9.4 (MIT); `third_party/sentencepiece-0.2.1/` is SentencePiece 0.2.1 (Apache-2.0); `LF/` contains the LingoFuse runtime wrapper and nlohmann/json (both MIT). File-level attribution and compatibility statements are in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) and [`LICENSES/README.md`](LICENSES/README.md).
- **Model weight licenses**: OPUS-MT en-zh is released under Apache-2.0 and OPUS-MT zh-en under CC-BY-4.0. Model weights are not committed to Git or attached to Releases; the downloader fetches them from the public ModelScope repository. When redistributing or modifying models, preserve the model repository's attribution and license notices.
- **Sources not fully verified**: the bundled upstream LICENSE files and file headers have been checked; `source-data/` is a build and verification record and may contain original build paths, and it is not intended to be rerun unchanged against the current tree. If a new unlisted third-party file is found, update the notices according to [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
- **Patents and algorithms**: CTranslate2, SentencePiece, OPUS-MT and neural machine translation algorithms may involve patents or model rights. The author has not performed a freedom-to-operate search and grants no patent license. Evaluate this before commercial distribution or large-scale use.
- **Security and runtime boundaries**: `ipc:ct2` is a local LingoFuse IPC endpoint with no remote authentication, TLS, HTTP gateway or public-network hardening. Do not expose this service directly to untrusted networks.
- **No warranty and limitation of liability**: the project is provided "as is" without express or implied warranty; see [`LICENSE`](LICENSE). Before use, compile and verify target platforms, GPU drivers, model behavior and data compliance.

**Quick self-check**: 1) Distributing source or binaries? Keep the root `LICENSE`, `THIRD_PARTY_NOTICES.md`, `LICENSES/` and source copyright headers. 2) Distributing or modifying models? Check each OPUS-MT model's license and attribution. 3) Commercial release or production deployment? Assess model, algorithm and data compliance and verify the target platform, VRAM and throughput. 4) Not accepting any of these risks? Do not use or distribute, or complete replacement and licensing first.

---

## Algorithm, copyright and patents

- **Copyright and license**: the service layer, Pascal client, downloader, scripts and documentation were written by Lao Zhang and are released under the MIT license in the root [`LICENSE`](LICENSE). `ctranslate2/` retains OpenNMT/CTranslate2 copyright and its MIT license; `third_party/sentencepiece-0.2.1/` retains SentencePiece copyright and its Apache-2.0 license; `LF/` retains LingoFuse and nlohmann/json copyright and licenses. See [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) for the full list.
- **Models and data**: this repository does not contain model weights, training data or standard texts; models are provided separately by the public ModelScope repository. Translation quality, tokenization behavior and repetition or transliteration of short sentences are upstream model behavior, not API errors.
- **Algorithms**: CTranslate2 inference scheduling, SentencePiece tokenization and OPUS-MT Transformer translation are public engineering and mathematical methods. Copyright generally protects specific code expression, not abstract algorithms, mathematical formulas or model ideas; jurisdictions differ.
- **Patents**: the author makes no patent clearance or grant statement for neural machine translation models, inference engines or tokenization algorithms, and has not performed a freedom-to-operate analysis. Consult a lawyer or search patents before commercial use. This project grants no patent license.
- **Names and marks**: `CTranslate2-LF`, `CT2-LF`, `CTranslate2`, `LingoFuse` and `OPUS-MT` are used only to describe provenance, compatibility or the technology stack and do not imply official certification, sponsorship or endorsement by OpenNMT, LingoFuse, Helsinki-NLP or any organization.
- **No warranty**: the project is provided "as is" without express or implied warranty; use is at your own risk. See [`LICENSE`](LICENSE).

---

## Repository layout and usage

- `src/ct2_lf_service.cpp` — service: LingoFuse registration, multi-backend selection, model loading, auto-fetch, JSON envelope and the six APIs.
- `include/ct2lf_api.h` — v1 native C API declarations.
- `ctranslate2/` — complete upstream CTranslate2 4.9.4 C++ source, CLI and bundled third-party dependencies, built from this repository.
- `LF/` — vendored LingoFuse C/C++ runtime wrapper and nlohmann/json read-only dependency copy.
- `LF/pascal/` — vendored `lingofuse_import.pas` and `lingofuse_helper.pas` Pascal bindings.
- `third_party/sentencepiece-0.2.1/` — SentencePiece 0.2.1 source; build directories are not committed.
- `clients/pascal/` — five Pascal client units and README; `legacy/` keeps the old standalone client; `zcore/` is the bundled Z core library copy (complete 135-file zCore with the multi-platform `Z.Define.inc`) and `render/` holds the bundled `Z.MemoryRaster` render dependencies.
- `demos/CTranslate2Pascal_LCL/` — Lazarus/FPC LCL self-test demo source snapshot (project `_1499`).
- `scripts/download_models.py` — model downloader implementation (ModelScope default, optional HF source, `--check`, Range resume).
- `scripts/start_service.ps1` — choose the cpu or gpu variant and start the service in the background.
- `scripts/run_q_demo.ps1` — launch the Q-drive Lazarus demo and emit its result JSON.
- `scripts/run_pascal_demo.ps1` — legacy `ct2lf_client` 9-check regression.
- `download_models.py` — root-level downloader entry forwarding to `scripts/download_models.py`.
- `docs/BUILD_CPP.md` — integrated C++ build, dependencies, LingoFuse runtime and model download guide.
- `docs/MODEL_DEPLOYMENT.md` — multi-backend, deployment, ModelScope and downloader manual.
- `docs/images/` — demo screenshots (explicit CPU and explicit CUDA runs).
- `source-data/` — evidence: CPU/GPU demos, explicit CPU/CUDA runs, Delphi compile logs, model SHA-256 values and legacy regression.
- `LICENSES/` and `THIRD_PARTY_NOTICES.md` — third-party licenses and model attribution.
- `CMakeLists.txt` — unified CTranslate2 + SentencePiece + `ct2_lf_service` build entry.
- `README.md` / `README_EN.md` / `llms.txt` — bilingual overview and LLM index.
- `deploy/` — untracked local build/runtime directory with exe, DLLs, models and logs.

### Quick start (prebuilt packages)

Prebuilt binaries are not kept in the source tree. Official packages are attached to Releases: <https://github.com/PassByYou888/CTranslate2-LF/releases/tag/v0.3.0> (Releases index: <https://github.com/PassByYou888/CTranslate2-LF/releases>), including CPU and split GPU packages with runtime scripts; see "Integrated C++ build" below and [`docs/BUILD_CPP.md`](docs/BUILD_CPP.md) for source builds.

Model weights are never stored in Git. Install Python 3.8+ and fetch or verify the models first (the script resolves the model root automatically to `deploy\models` in a source checkout and `<package>\models` in an extracted release package; `--dest` overrides both):

```powershell
python download_models.py --check
python download_models.py
python download_models.py --dest <models-root>
python download_models.py --source hf
```

Start the service and run the Pascal self-test:

```powershell
pwsh -File scripts\start_service.ps1 -Backend auto
pwsh -File scripts\run_q_demo.ps1 -Backend auto -TimeoutSec 180
deploy\ct2lf_client.exe --mode info
deploy\ct2lf_client.exe --mode shutdown
```

### Multi-backend selection and model deployment

Service options: `--backend auto|cpu|gpu` (alias `--device`, environment variable `CT2LF_BACKEND`, default `auto`), `--gpu-index 0`, `--compute-type auto`, `--endpoint ipc:ct2`, `--app CT2`, `--models <dir>`, `--auto-download` / `--no-auto-download` (default on, environment variable `CT2LF_AUTO_FETCH=0` disables), `--model-source modelscope|hf` (environment variable `CT2LF_MODEL_SOURCE`), `--inter-threads 2` and `--intra-threads 4`.

- `--backend cpu`: force the CPU/Ruy variant; useful for explicitly validating the CPU path on a machine without CUDA.
- `--backend gpu`: force the CUDA variant; on the CPU variant or a machine without a usable CUDA device it exits with code 7 and explains why on stderr.
- `--backend auto`: prefer CUDA, fall back to CPU when unavailable and record the reason in `info.backend_note`.
- Model directories: `<models_root>\opus-mt-en-zh\` and `<models_root>\opus-mt-zh-en\`, eight files each; weights are not committed. `--check` verifies all 16 files completely offline and returns 0 only when all are READY.
- Auto-fetch on first start: before loading models, the service synchronously runs `scripts\download_models.py --source <model_source> --dest <models_root> --target service`; it exposes the LingoFuse endpoint only after loading finishes. `info` and probes report status only and never trigger downloads.
- See [`docs/MODEL_DEPLOYMENT.md`](docs/MODEL_DEPLOYMENT.md) for the full backend matrix, field descriptions and troubleshooting; the model repository is <https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models>.

### Service API

Requests and responses are UTF-8 JSON bytes terminated by a single NUL and transported through LingoFuse `LF_ReadStringBytes` / `LF_WriteStringBytes`. A success envelope is `{"ok":true,"v":1,"api":"...","data":{...},"meta":{...}}`; a failure envelope is `{"ok":false,"v":1,"api":"...","error":{"code":"...","message":"..."},"meta":{...}}`.

App `CT2` exposes six APIs:

- `translate` — single-text translation; `model` is optional and defaults to `auto`; `options` accepts `beam_size`, `max_decoding_length` and `repetition_penalty`.
- `translate_batch` — up to 256 texts with per-item direction detection.
- `list_models` — list configured or loaded models.
- `info` — health check and telemetry; reports status only and never triggers downloads.
- `tokenize` — tokenize input text.
- `shutdown` — gracefully stop the service.

With `model="auto"`, text containing CJK ideographs routes to `zh-en`, otherwise to `en-zh`; for `en-zh` the service prepends `>>cmn_Hans<<`. Explicit `en-zh`, `zh-en` or a model directory name is also accepted. Error codes currently produced are `invalid_request`, `model_not_found` and `internal`. `info` returns `service`, `version`, `ct2`, `backend`, `backend_variant`, `backend_requested`, `backend_note`, `device`, `device_index`, `cuda_device_count`, `available_backends`, `compute_type`, `compute_type_requested`, `endpoint`, `app`, `inter_threads`, `intra_threads`, `max_concurrent`, `models_loaded`, `models_ready`, `auto_fetch`, `auto_fetch_note`, `model_source`, `models_root`, `requests`, `errors`, `uptime_s` and `protocol`.

### Pascal interface and demo

`clients/pascal/` ships five pure Object Pascal units: `CTranslate2.Types.pas`, `CTranslate2.Json.pas`, `CTranslate2.Protocol.pas`, `CTranslate2.Client.pas` and `CTranslate2.Service.Manager.pas`. `TCT2Client` provides idempotent `Connect`, `Sync` for GUI timers, `CallRaw` as the unified entry point, hot-path retries and process-wide LingoFuse mesh reference counting; `TCT2ServiceManager` resolves the service in `gpu`, `cpu`, then single-exe order and handles start, probe and graceful stop.

The units never link CTranslate2 or SentencePiece; they depend only on the LingoFuse Pascal bindings and runtime DLLs. `lingofuse_import.pas` and `lingofuse_helper.pas` are vendored in `LF\pascal\`. Pascal is built through Pascal Make (`pmmake demos\CTranslate2Pascal_LCL\pmmake.pms --build --mode=Release`), with Lazarus `lazbuild` or the FPC command line, **not with PascalMake**; the Z core library is vendored in `clients\pascal\zcore\` (complete 135-file zCore copy with the multi-platform `Z.Define.inc`) and the `Z.MemoryRaster` render dependencies in `clients\pascal\render\`; the generated projects reference the in-repo copies, so no external unit directory is required. See [`clients/pascal/README.md`](clients/pascal/README.md) for full API and compiler flag details.

`demos/CTranslate2Pascal_LCL/` is the source snapshot of the Lazarus 4.8 + FPC 3.2.2 + LCL visual self-test `_1499_CTranslate2_LCL`. The UI offers `auto / cpu / gpu` backend radio buttons and a Start button, executes `service_start`, `info_backend`, `list_models`, `translate_en_zh`, `translate_zh_en`, `tokenize`, `translate_batch` and `error_model_not_found`, writes `_result.json`, `_run.log`, `_service.log` and `_screen.png`, and supports unattended runs via `--auto`. Build with:

```powershell
pmmake demos\CTranslate2Pascal_LCL\pmmake.pms --build --mode=Release
```

The project outputs the executable to `..\Binary` and intermediates to `..\Temp`. See [`demos/CTranslate2Pascal_LCL/README.md`](demos/CTranslate2Pascal_LCL/README.md) for UI, click path and artifact details.

### Integrated C++ build

Requirements: Windows x64, Visual Studio 2022 (MSVC x64), CMake 3.24+, Windows SDK; the GPU variant additionally needs NVIDIA CUDA Toolkit 12.x (tested with 12.6). The complete CTranslate2 4.9.4 C++ source is in `ctranslate2\`, SentencePiece 0.2.1 is in `third_party\sentencepiece-0.2.1\`, and the top-level `CMakeLists.txt` builds both together with `src\ct2_lf_service.cpp` by default (`CT2LF_BUNDLED_CT2=ON`, `CT2LF_BUNDLED_SPM=ON`), with no external prebuilt `ctranslate2.lib` or `sentencepiece.lib`.

The LingoFuse runtime is not committed to Git. Point `LINGOFUSE_BIN_DIR` at a directory containing `LingoFuse64.dll`, `z_ipc_64.dll`, `mimalloc64.dll` and `mimalloc-redirect.dll`; the post-build step stages them next to the exe. The CUDA variant also needs `CUDA_BIN_DIR` to point at the local CUDA 12.x `bin` directory and the `nvcc` toolchain to be available.

```powershell
cmake -S . -B build-cpu -G "Visual Studio 17 2022" -A x64 -DCT2LF_BACKEND=cpu -DLINGOFUSE_BIN_DIR=<LingoFuse-runtime-dir>
cmake --build build-cpu --config Release --parallel 16

cmake -S . -B build-gpu -G "Visual Studio 17 2022" -A x64 -DCT2LF_BACKEND=gpu -DLINGOFUSE_BIN_DIR=<LingoFuse-runtime-dir> -DCUDA_BIN_DIR=<CUDA-12.x-bin-dir>
cmake --build build-gpu --config Release --parallel 16
```

The integrated build produces `build-cpu\Release\ct2_lf_service.exe`, `ctranslate2.dll` and the four LingoFuse runtime DLLs; the GPU variant also places `cudart64_12.dll`, `cublas64_12.dll` and `cublasLt64_12.dll` next to `Release\`. The upstream CLI `ct2-translator.exe` is built by default under `build-*\ctranslate2-build\cli\Release\` (copy `ctranslate2.dll` next to it before running); disable it with `-DCT2LF_BUILD_CT2_CLI=OFF`. CTranslate2 is built with `WITH_MKL=OFF`, `WITH_DNNL=OFF`, `WITH_RUY=ON`, `WITH_CUDNN=OFF`, `OPENMP_RUNTIME=COMP` and `BUILD_TESTS=OFF`; the GPU variant adds `WITH_CUDA=ON` and `CMAKE_CUDA_ARCHITECTURES=61-real;75-real;86-real;89-real;86-virtual`. The legacy external-prebuilt path remains available with `-DCT2LF_BUNDLED_CT2=OFF -DCT2_ROOT=... -DCT2_LIB=...`. See [`docs/BUILD_CPP.md`](docs/BUILD_CPP.md) for every variable, dependency and model directory detail.

---

## Documentation and data sources

- [`docs/BUILD_CPP.md`](docs/BUILD_CPP.md) — integrated CMake build of CTranslate2 + SentencePiece + service, dependencies, LingoFuse runtime and model directory guide.
- [`docs/MODEL_DEPLOYMENT.md`](docs/MODEL_DEPLOYMENT.md) — backends, `info` fields, model deployment, ModelScope and downloader, troubleshooting.
- [`clients/pascal/README.md`](clients/pascal/README.md) — Pascal units, compiler flags (Lazarus/FPC via Pascal Make) and method reference.
- [`demos/CTranslate2Pascal_LCL/README.md`](demos/CTranslate2Pascal_LCL/README.md) — Lazarus demo UI, click path and artifacts.
- [`source-data/`](source-data/) — build logs, CPU/GPU demo results, explicit CPU/CUDA runs, Delphi compile logs, model SHA-256 values and ModelScope manifest.
- [`PLATFORM_COMPATIBILITY.md`](PLATFORM_COMPATIBILITY.md) — platform and compiler compatibility boundaries.
- [`LICENSE_OVERVIEW.md`](LICENSE_OVERVIEW.md) — license and third-party attribution overview.
- [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) and [`LICENSES/README.md`](LICENSES/README.md) — per-component attribution and full license texts.

---

## Project status and boundaries

- **Windows x64 build and runtime verified**: both the CPU variant and the GPU/CUDA variant were built from the bundled CTranslate2 4.9.4 and SentencePiece 0.2.1 through the root `CMakeLists.txt`.
- **Explicit CPU and explicit CUDA self-tests passed**: on 2026-12-21 at GPU environment (CUDA) (NVIDIA GPU, CUDA 12.6 variant), the Lazarus/FPC self-test `_1499_CTranslate2_LCL` passed 8/8 with `--auto --backend=cpu` (`backend=cpu`, `device=cpu`, `compute_type=int8`, `cuda_device_count=0`) and 8/8 with `--auto --backend=gpu` (`backend=cuda`, `device=cuda:0`, `cuda_device_count=1`, `available_backends=["cpu","cuda"]`, `compute_type=int8`). Evidence and screenshots are in `source-data\cpu_explicit\`, `source-data\gpu_explicit\` and `docs/images\`.
- **Other verification records**: on 2026-12-21 CPU environment completed the integrated C++ build for both CPU and CUDA variants, GPU environment (CUDA) ran `ct2lf_client --mode demo` 9/9 PASS against the CUDA variant; earlier CPU environment CPU fallback and GPU environment (CUDA) probe records are in `source-data\`. The model downloader was verified for ModelScope auto-fetch, offline `--check`, resume and the hf-mirror fallback.
- **Pascal compile compatibility**: the five Pascal client units passed RAD Studio 37.0 `dcc32.exe` / `dcc64.exe` compile-only checks for Win32 and Win64 (exit 0; re-verified on 2026-12-26 against the bundled `clients\pascal\zcore` and `clients\pascal\lf`); **compile compatibility only, no Delphi demo and no Delphi runtime test**. Runtime verification remains Lazarus/FPC.
- **Untested boundaries**: only Windows x64 has been built and verified; Linux, macOS and other compilers are untested. Other GPUs, multi-GPU `--gpu-index` and different `compute_type` outcomes depend on actual logs; the CUDA CTranslate2 build uses `WITH_CUDNN=OFF`, so cuDNN paths were not verified; upstream unit tests were not compiled or run (`BUILD_TESTS=OFF`, treated as skipped); no 1000-request long-run stress test, throughput/VRAM benchmark, HTTP bridge, MCP tool or cross-machine `tcp:` mesh was performed.
- **Model behavior boundary**: OPUS-MT is a small model of roughly 155 million parameters and may repeat or transliterate short sentences; this is model behavior, not an API error.
- **Release artifacts**: CPU package and split GPU package are on Releases: <https://github.com/PassByYou888/CTranslate2-LF/releases/tag/v0.3.0>; model weights are never committed to Git or attached as large release files and are downloaded only from the public ModelScope repository.

---

## License

The new source, scripts, demos and documentation in this repository are released under the **MIT License** (see the root [`LICENSE`](LICENSE)). Third-party components retain their own licenses: CTranslate2 MIT, SentencePiece Apache-2.0, LingoFuse MIT, nlohmann/json MIT, OPUS-MT en-zh Apache-2.0 and OPUS-MT zh-en CC-BY-4.0; see [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) and [`LICENSES/`](LICENSES/README.md). Redistributions must retain the root `LICENSE`, third-party notices, full license texts and source copyright headers. Read the licensing and legal risk checklist above before use.

---

## Related projects

- **[OpenNMT/CTranslate2](https://github.com/OpenNMT/CTranslate2)** — the upstream C++ inference engine; this repository bundles its 4.9.4 source and preserves its MIT license.
- **[LingoFuse](https://github.com/PassByYou888/LingoFuse)** — the cross-language RPC and IPC runtime; this repository registers App `CT2` on `ipc:ct2` and uses its Pascal bindings.
- **[CTranslate2-LF model repository](https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models)** — public hosting for the OPUS-MT English-Chinese and Chinese-English models, checksums and model notes.

**Where this repository fits**: it sits between the CTranslate2 engine and LingoFuse applications, packaging the C++ engine into a stable local service endpoint while clients only need the LingoFuse runtime. The upstream projects and this repository are independent; names are used only to describe provenance and compatibility and do not imply official certification, sponsorship or endorsement by OpenNMT or LingoFuse.

---

## Technology Systems

Classified by source files:

- Cross-Language RPC & Distributed Systems (S07)
- AI (S17)

---

## Code Statistics

- Code lines (non-empty, non-comment): 2,145,247
- Physical lines: 2,809,162
- Code files: 10,274
- Language breakdown: C/C++ 1,586,782 (74.0%); HTML/CSS 470,521 (21.9%); Python 61,684 (2.9%); Pascal 15,507 (0.7%); JavaScript 6,854 (0.3%); Other languages 3,899 (0.2%)
- Counting rules: code lines are non-empty, non-comment lines; binaries and form/project descriptor files are excluded.

---

## Hypothetical AI Regeneration Cost Estimate

> Note: This repository was not necessarily written entirely by AI; much of the code may be human-written. The figures below are only a hypothetical budget for regenerating the entire codebase with AI from scratch, not actual expenses. Based on December 2026 API list prices (1 USD ≈ 7.1 CNY), assuming daytime work (no DeepSeek off-peak discount) and, based on statistical estimates, an average of 3 or more failed attempts per project; here we conservatively assume 3 failures (1 success + 3 failed retries = 4 attempts in total), with 5x source tokens for input and 2x for output per attempt, excluding caching and Batch discounts.
>
> No project is conjured out of thin air: every project is built through repeated failures, setbacks, and retries, which is the normal way an AI agent develops software. Before agents and the AI era became mainstream, the author also frequently overturned his own designs and architectures; each overturn was a step forward, and each overturn meant starting over from scratch. Traces of this evolution can be seen in projects such as ZServer4D and in the path from ZNet to ZNetV2.

- Source size: about 42,103,574 tokens (estimated at 3.34 characters/token)
- Estimated token consumption: about 842,071,480 input tokens, about 336,828,592 output tokens
- DeepSeek (deepseek-v4-pro daytime): about ¥16,673 ($2,348)
- Claude (Claude Sonnet 5.5/5.6): about ¥35,872 ($5,052)
- GPT (GPT-6.2 Sol): about ¥35,872 ($5,052)

---

## All demo screenshots

The two screenshots below are real runs of the Lazarus/FPC self-test `_1499_CTranslate2_LCL` on GPU environment (CUDA) for explicit CPU and explicit CUDA; they are not `auto` fallback captures.

### Lazarus/FPC · explicit CPU mode

**Explicitly selected cpu backend: `backend=cpu`, `device=cpu`, `compute_type=int8`, `cuda_device_count=0`; all 8 checks PASS; service_start 12,312 ms, en-to-zh 406 ms, zh-to-en 609 ms, batch of 3 sentences 406 ms.**

![Pascal LCL self-test on GPU environment (CUDA) with explicit CPU](docs/images/ct2lf_pascal_demo_cpu.png)

### Lazarus/FPC · explicit CUDA mode

**Explicitly selected gpu backend: `backend=cuda`, `device=cuda:0`, `cuda_device_count=1`, `available_backends=["cpu","cuda"]`, `compute_type=int8`; all 8 checks PASS; service_start 12,109 ms, en-to-zh 1,203 ms, zh-to-en 407 ms, batch of 3 sentences 407 ms.**

![Pascal LCL self-test on GPU environment (CUDA) with explicit CUDA](docs/images/ct2lf_pascal_demo_gpu.png)

---

## About the author

**Lao Zhang (GitHub: PassByYou888)**

Author of Pascal / Delphi / Lazarus and cross-language infrastructure, maintainer of LingoFuse, the Z foundation libraries and several open-source projects. CTranslate2-LF was built to connect a mature C++ translation inference engine to a unified LingoFuse service endpoint, so Pascal, C++ and other applications do not each need to carry the engine and models; the CPU/CUDA backends, model downloader, build instructions and verification evidence are published together for review and integration.

Issues, PRs and direct integration are welcome. Before adopting it, compile and verify your actual platform, GPU, model and compliance boundaries.

**2026**, maintained as personal needs require; no product-level SLA is promised.

<!-- ZMODELS:START -->
## Available Models (ModelScope PassByYou888)

The local models used by this project are hosted by [PassByYou888](https://www.modelscope.cn/organization/PassByYou888) on ModelScope (12 applicable models). See [MODELS.md](MODELS.md) for each model's role in this project, upstream origin, license and download command. Web archive: [zpascal.net/models.html](https://zpascal.net/models.html).

Applicable models: `nllb-200-distilled-600m-ct2-int8`, `m2m100-418m-ct2-int8`, `m2m100-1.2b-ct2-int8`, `opus-mt-ja-zh-ct2-int8`, `opus-mt-zh-ja-ct2`, `opus-mt-zh-de-ct2`, `opus-mt-de-zh-ct2`, `opus-mt-zh-vi-ct2-int8`, `opus-mt-zh-it-ct2-int8`, `opus-mt-zh-nl-ct2-int8`, `opus-mt-zh-uk-ct2-int8`, `opus-mt-tc-bible-big-zhx-multi5-ct2-int8`
<!-- ZMODELS:END -->
