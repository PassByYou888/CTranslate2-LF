# Third-Party Notices

CTranslate2-LF (CT2-LF) is an independent open-source integration project. It builds and redistributes binaries of the following third-party components in its release packages (prebuilt binaries are distributed through GitHub Releases, never committed to the source tree). The project's own source is licensed under the MIT License (see `LICENSE`); third-party components remain under their own licenses.

## CTranslate2

CTranslate2-LF vendors the complete upstream CTranslate2 4.9.4 C++ source under `ctranslate2/` (commit `767f1168`, OpenNMT/CTranslate2) and builds `ctranslate2.dll` from that source with the service; the vendored source is unmodified (nested `.git` metadata, tests, examples, Docker files and Python virtual environments were excluded). License: MIT. Copyright (c) 2018- SYSTRAN. Full text: `LICENSES/CTranslate2-MIT.txt`. Upstream: <https://github.com/OpenNMT/CTranslate2>.

CTranslate2 builds bundle or link additional upstream components, each under its own license: cpu_features (Apache-2.0), ruy (Apache-2.0), cutlass (BSD-3-Clause), spdlog (MIT), cxxopts (MIT), thrust/CCCL (Apache-2.0 with LLVM exceptions as declared upstream). Their license texts are available in the CTranslate2 source tree and upstream repositories.

## SentencePiece

CTranslate2-LF statically links SentencePiece 0.2.1 (`sentencepiece.lib`) and vendors its unmodified source under `third_party/sentencepiece-0.2.1/`. License: Apache-2.0. Copyright (c) 2018 Google Inc. Full text: `LICENSES/SentencePiece-Apache-2.0.txt`. Upstream: <https://github.com/google/sentencepiece>.

## LingoFuse

CTranslate2-LF vendors the LingoFuse C/C++ runtime wrapper headers and loader under `LF/` and the Pascal bindings (`lingofuse_import.pas`, `lingofuse_helper.pas`) under `LF/pascal/` (from the LingoFuse project), and links the LingoFuse runtime DLLs (`LingoFuse64.dll`, `z_ipc_64.dll`, `mimalloc64.dll`, `mimalloc-redirect.dll`) in deployment and release packages. The source and knowledge base of LingoFuse are read-only and are not modified by this repository. License: MIT. Copyright (c) 2026 老张. Full text: `LICENSES/LingoFuse-MIT.txt`.

## nlohmann/json

`LF/nlohmann/json.hpp` (version 3.12.0) is vendored unmodified. License: MIT. Copyright (c) 2013-2025 Niels Lohmann. Full text: `LICENSES/nlohmann-json-MIT.txt`. Upstream: <https://github.com/nlohmann/json>.

## OPUS-MT models

The two translation models are not part of the source tree. They are hosted separately as weights in the public ModelScope repository `PassByYou888/ctranslate2-lf-models` (<https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models>) and fetched at runtime by `download_models.py`.

- `opus-mt-en-zh`: CTranslate2 conversion of OPUS-MT English-to-Chinese (`gaudi/opus-mt-en-zh-ctranslate2`, University of Helsinki NLP group). License: Apache-2.0. Full text: `LICENSES/OPUS-MT-en-zh-Apache-2.0.txt`.
- `opus-mt-zh-en`: CTranslate2 conversion of OPUS-MT Chinese-to-English (`gaudi/opus-mt-zh-en-ctranslate2`, University of Helsinki NLP group). License: CC-BY-4.0. Full text: `LICENSES/OPUS-MT-zh-en-CC-BY-4.0.txt` (also `LICENSES/CC-BY-4.0.txt`). Attribution: OPUS-MT project, University of Helsinki NLP group; CTranslate2 conversion by `gaudi` on HuggingFace.

## Build-only dependencies

CTranslate2-LF is built with Visual Studio 2022 / MSVC, CMake, the Windows SDK and (for the GPU variant) the NVIDIA CUDA Toolkit 12.6 runtime DLLs. These tools are not redistributed as part of the project source. The CUDA runtime DLLs (`cudart64_12.dll`, `cublas64_12.dll`, `cublasLt64_12.dll`) included in GPU release packages are subject to the NVIDIA CUDA Toolkit End User License Agreement.

## Credentials and weights red line

No model weights, passwords, API tokens or private credentials are stored in this repository, its Git history, its README, its logs or its public knowledge base. Only public ModelScope model repository names and URLs are referenced.