# CTranslate2-LF C++ 一体构建、依赖与模型下载指南

本文面向从源码构建 `ct2_lf_service.exe` 的开发者，说明仓库内置的 CTranslate2 4.9.4 C++ 本体如何与 `src/ct2_lf_service.cpp` 接口层、SentencePiece 一起用 CMake 构建，并列出编译依赖、LingoFuse 运行依赖、模型自动下载方法与产物目录。

## 1. 仓库内的源码组成

- `ctranslate2/`：完整上游 CTranslate2 C++ 源码（版本 4.9.4，MIT），包含 `include/`、`src/`、`cli/`、`cmake/`、`third_party/`、`python/`、`tools/` 与顶层 CMake/LICENSE/README。已剔除嵌套 `.git`、`.gitmodules` 以及测试、文档示例、Docker、Python 虚拟环境等非构建目录；`third_party/ruy/third_party/cpuinfo/` 已补齐，可离线配置。
- `src/ct2_lf_service.cpp`：CT2-LF 服务端与 LingoFuse 接口层，负责 6 个 API、JSON 信封、多后端选择、模型加载与自动补齐。
- `include/ct2lf_api.h`：服务对外概念接口声明。
- `LF/`：LingoFuse C/C++ 动态加载包装 `LingoFuse.c`、`LingoFuse.h/hpp`、`lf_io.hpp` 与 `nlohmann/json.hpp`；`LF/pascal/` 随仓提供 Pascal 侧使用的 `lingofuse_import.pas` 与 `lingofuse_helper.pas`。
- `third_party/sentencepiece-0.2.1/`：SentencePiece 0.2.1 源码，CMake 直接以静态库 `sentencepiece-static` 参与构建。
- 根 `CMakeLists.txt`：统一入口，默认 `CT2LF_BUNDLED_CT2=ON`、`CT2LF_BUNDLED_SPM=ON`，先构建 `ctranslate2` 动态库与 `sentencepiece-static`，再编译 `ct2_lf_service.exe`；默认同时构建上游命令行工具 `ct2-translator.exe`。

## 2. 构建环境与工具链

- 操作系统：Windows x64（当前实测目标）。
- 编译器：Visual Studio 2022，安装「使用 C++ 的桌面开发」工作负载（MSVC v143、Windows 10/11 SDK、MSBuild）。
- CMake：3.24 或更新版本（根脚本 `cmake_minimum_required(VERSION 3.24)`；实测 CMake 3.31.2）。
- GPU 变体额外需要：NVIDIA CUDA Toolkit 12.x（本次实测 12.6，`nvcc` 12.6.85）以及可用的 NVIDIA 驱动。只使用 CUDA Runtime 与 cuBLAS，不启用 cuDNN（`WITH_CUDNN=OFF`）。
- 运行时依赖：LingoFuse 4 个 DLL（见第 5 节），需要在配置时能取到，或在编译后手工复制到 exe 同目录。
- 模型下载：Python 3.8+（只用标准库；可选安装 `certifi` 改善 Windows HTTPS CA 校验），不参与 C++ 编译。

## 3. C++ 一体编译命令

### 3.1 CPU 变体（CTranslate2 CPU/Ruy 后端）

```powershell
cmake -S . -B build-cpu -G "Visual Studio 17 2022" -A x64 `
  -DCT2LF_BACKEND=cpu `
  -DLINGOFUSE_BIN_DIR="<lingofuse-root>/Binary"
cmake --build build-cpu --config Release --parallel 16
```

### 3.2 GPU 变体（CUDA + CPU/Ruy 回退）

```powershell
cmake -S . -B build-gpu -G "Visual Studio 17 2022" -A x64 `
  -DCT2LF_BACKEND=gpu `
  -DLINGOFUSE_BIN_DIR="<lingofuse-root>/Binary" `
  -DCUDA_BIN_DIR="<ProgramFiles>/NVIDIA GPU Computing Toolkit/CUDA/v12.6/bin"
cmake --build build-gpu --config Release --parallel 16
```

配置 CUDA 编译器时也可设置环境变量 `CUDA_PATH`。默认 `CMAKE_CUDA_ARCHITECTURES=61-real;75-real;86-real;89-real;86-virtual`；如只面向特定显卡，可在配置命令追加 `-DCMAKE_CUDA_ARCHITECTURES=86-real` 以减少编译时间与产物体积。没有安装 CUDA Toolkit 的机器仍可配置并编译 CPU 变体；GPU 变体需要本机具备 CUDA Toolkit（不要求本机插显卡，可编译后在带 CUDA 的机器运行）。

### 3.3 可选 CMake 变量

- `CT2LF_BACKEND=cpu|gpu`：选择后端变体，默认 `cpu`。
- `CT2LF_BUNDLED_CT2=ON|OFF`：默认 `ON`，从仓库内 `ctranslate2/` 构建 CTranslate2 本体。仅兼容旧构建方式时才设为 `OFF`，此时改用 `CT2_ROOT`、`CT2_BUILD_SUBDIR`、`CT2_LIB` 指向外部预构建的 `ctranslate2.lib`/`ctranslate2.dll`。
- `CT2LF_BUILD_CT2_CLI=ON|OFF`：默认 `ON`，同时构建上游 `ct2-translator.exe`；不需要命令行工具时设为 `OFF`。
- `CT2LF_BUNDLED_SPM=ON|OFF`：默认 `ON`，从 `third_party/sentencepiece-0.2.1` 编译静态库；设为 `OFF` 时用 `SPM_LIB` 指向外部 `sentencepiece.lib`。
- `LINGOFUSE_BIN_DIR`：LingoFuse 运行库目录，默认 `<lingofuse-root>/Binary`。
- `CUDA_BIN_DIR`：CUDA 运行库目录，默认 `<ProgramFiles>/NVIDIA GPU Computing Toolkit/CUDA/v12.6/bin`。

根 CMake 对内置 CTranslate2 固定使用以下上游选项：`WITH_MKL=OFF`、`WITH_DNNL=OFF`、`WITH_ACCELERATE=OFF`、`WITH_OPENBLAS=OFF`、`WITH_RUY=ON`、`WITH_CUDNN=OFF`、`WITH_TENSOR_PARALLEL=OFF`、`WITH_FLASH_ATTN=OFF`、`OPENMP_RUNTIME=COMP`、`BUILD_TESTS=OFF`；GPU 变体额外 `WITH_CUDA=ON`，CPU 变体 `WITH_CUDA=OFF`。CPU 推理依赖 CTranslate2 内置 Ruy 与 MSVC OpenMP，不依赖 MKL/oneDNN。

## 4. 编译产物与运行目录

CPU 构建目录 `build-cpu` 下主要产物：

- `build-cpu\Release\ct2_lf_service.exe`：服务端。
- `build-cpu\Release\ctranslate2.dll`：由 post-build 自动从 CTranslate2 构建目标复制到 exe 旁。
- `build-cpu\Release\`：同时自动放置 `LingoFuse64.dll`、`z_ipc_64.dll`、`mimalloc64.dll`、`mimalloc-redirect.dll`。
- `build-cpu\ctranslate2-build\cli\Release\ct2-translator.exe`：可选的上游 CLI。运行前需要把 `ctranslate2.dll` 复制到该 CLI 同目录，否则 Windows 会报缺少 DLL。

GPU 构建目录 `build-gpu` 下对应产物在 `build-gpu\Release\`，额外自动放置 `cudart64_12.dll`、`cublas64_12.dll`、`cublasLt64_12.dll`；`ct2_lf_service.exe` 为 CUDA 变体，同时内置 CPU/Ruy 回退，可用 `--backend auto` 或 `--backend cpu` 选择 CPU。

推荐运行目录布局（与脚本和 `TCT2ServiceManager` 一致）：

- `deploy\cpu\`：CPU 变体的 `ct2_lf_service.exe`、`ctranslate2.dll` 与 4 个 LingoFuse DLL。
- `deploy\gpu\`：GPU 变体的 exe、`ctranslate2.dll`、4 个 LingoFuse DLL 与 3 个 CUDA 运行库。
- `deploy\models\opus-mt-en-zh\`、`deploy\models\opus-mt-zh-en\`：两个模型目录。
- `deploy\scripts\download_models.py`、`deploy\scripts\start_service.ps1`：下载与启动脚本；`deploy\ct2lf_client.exe`：JSON 客户端。

从源码直接运行时，服务按 `<exe>\models`、`<exe>\..\models`、环境变量 `CT2LF_MODELS` 的顺序查找模型；也可以直接传 `--models <dir>` 指定目录。

## 5. LingoFuse 部署依赖

CT2-LF 不把 LingoFuse 静态链接进服务，而是通过 `LF/LingoFuse.c` 在运行时动态加载 `LingoFuse64.dll`。部署服务端或 Pascal/C++ 客户端所在的目录必须有以下 4 个 DLL（与客户端 exe 同目录，或位于 Windows 能找到的目录）：

- `LingoFuse64.dll`：LingoFuse 主运行库，提供 IPC/网络/消息与 API 注册。
- `z_ipc_64.dll`：LingoFuse 使用的进程间通信后端。
- `mimalloc64.dll`：mimalloc 分配器。
- `mimalloc-redirect.dll`：mimalloc 重定向支持。

这些 DLL 不属于源码树，也不提交到 Git；本地从 `<lingofuse-root>\Binary\` 获取，GitHub Releases 预编译包已随包附带。服务端与调用方都必须带齐这 4 个 DLL，版本需一致（0.3.0 对应 LingoFuse v5.05 / C4-v4.02 / Net-v5.02 / IOCP-v2.00 / IPC-v1.05 / Core-v18.1）。服务端额外需要 CTranslate2 运行库 `ctranslate2.dll`；GPU 变体额外需要 `cudart64_12.dll`、`cublas64_12.dll`、`cublasLt64_12.dll`（三者合计约 637 MB，受 GitHub 单附件 100 MB 限制时以分卷压缩包发布）。

Pascal 客户端接口只依赖 LingoFuse 与 Z-core，不需要 `ctranslate2.dll`、SentencePiece 或模型权重；客户端可连接本机 IPC 服务 `ipc:ct2`（App `CT2`），服务端和客户端分别部署在不同机器时使用 LingoFuse 支持的 `tcp:` 端点即可，当前版本主要验证本机 `ipc:ct2`。

## 6. 模型自动下载与目录说明

两个 OPUS-MT 模型权重不进入 Git，也不放进 Release 大附件。公开托管位置为 ModelScope 仓库 <https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models>（分支 `master`），包含 `opus-mt-en-zh/` 与 `opus-mt-zh-en/` 各 8 个文件（`model.bin`、`config.json`、`generation_config.json`、`shared_vocabulary.json`、`source.spm`、`target.spm`、`tokenizer_config.json`、`vocab.json`）以及根目录 `SHA256SUMS.txt`。两个模型合计约 305 MB，释放后每个模型目录各 8 个文件。

自动下载脚本为 `scripts\download_models.py`（根目录 `download_models.py` 是等价入口，内部转发到前者）。默认模型根目录规则：

- 在源码仓库中运行：默认 `<仓库根>\deploy\models`。
- 在解压后的 Release 包中运行：检测到 `<包根>\cpu`、`<包根>\gpu` 或 `<包根>\ct2_lf_service.exe` 时，默认 `<包根>\models`。
- 设置了环境变量 `CT2LF_MODELS` 或传入 `--dest DIR` 时以显式值为准。

常用命令：

```powershell
python scripts\download_models.py --check                 # 离线校验 16 个文件，全部就绪返回 0
python scripts\download_models.py                         # 下载两个模型到默认模型根目录
python scripts\download_models.py --model en-zh           # 只下载英中模型
python scripts\download_models.py --dest <workspace>\models    # 指定模型根目录
python scripts\download_models.py --source hf             # 切到 hf-mirror.com 备用源
python scripts\download_models.py --force                 # 忽略本地有效文件强制重下
```

脚本行为：仅使用 Python 标准库（可选 `certifi`）；默认 ModelScope 源；下载时使用 HTTP Range 断点续传与 `.part` 临时文件，每文件最多 3 次尝试；写完校验文件大小与内嵌 SHA-256 后原子改名；本地已通过校验的文件直接跳过，不访问网络；`--check` 完全离线检查完整性。

下载完成后的目录必须呈如下结构（`<models_root>` 即默认的 `deploy\models` 或 Release 包根 `models`，或 `--dest` 指定的目录）：

- `<models_root>\opus-mt-en-zh\model.bin` 等 8 个文件。
- `<models_root>\opus-mt-zh-en\model.bin` 等 8 个文件。
- `<models_root>\SHA256SUMS.txt`（脚本会顺带写出本地校验清单）。

服务首次启动也会自动检查这两个目录，缺失或不完整且未禁用自动下载时，会在加载模型前调用 `scripts\download_models.py --source <model_source> --dest <models_root> --target service` 补齐，再在 LingoFuse 上公布 `CT2` App。可用 `--no-auto-download` 或环境变量 `CT2LF_AUTO_FETCH=0` 关闭自动补齐；脚本路径可用 `CT2LF_DOWNLOAD_SCRIPT` 指定，Python 解释器可用 `CT2LF_PYTHON` 指定。使用自定义模型目录时，服务不会自动补齐这两个默认模型目录。

## 7. 构建后快速验证

```powershell
# CPU 变体帮助与 CLI
.\build-cpu\Release\ct2_lf_service.exe --help
Copy-Item .\build-cpu\Release\ctranslate2.dll .\build-cpu\ctranslate2-build\cli\Release\ -Force
.\build-cpu\ctranslate2-build\cli\Release\ct2-translator.exe --help

# 准备模型（先下载或复用本机已有模型目录）
python scripts\download_models.py --dest .\deploy\models --check

# 启动 CPU 服务并用 JSON 客户端验收 info / shutdown
.\deploy\cpu\ct2_lf_service.exe --backend cpu --models .\deploy\models
.\deploy\ct2lf_client.exe --mode info
.\deploy\ct2lf_client.exe --mode shutdown
```

`info` 应返回 `ok=true`、`protocol=1`、`backend=cpu`、`models_loaded=2`、`models_ready=true`；GPU 变体在带 CUDA 设备的机器上使用 `--backend gpu` 时应返回 `backend=cuda`、`device=cuda:0`、`available_backends` 包含 `cpu` 与 `cuda`。当前版本实测均在 Windows x64 上完成，Linux/macOS 未验证。

## 8. 本次一体构建实测记录

- 2026-12-21 TestHost-1（Windows x64，VS2022 MSVC 19.44，CMake 3.31.2，CUDA 12.6.85，无 NVIDIA 显卡）：按第 3 节命令完成 CPU 与 GPU 两个变体的一体构建，exit code 均为 0；CPU 产出 `ct2_lf_service.exe` 638,976 B、`ctranslate2.dll` 3,154,944 B、`ct2-translator.exe` 263,168 B；GPU 产出 `ct2_lf_service.exe` 641,024 B、`ctranslate2.dll` 45,250,048 B，并自动放置 3 个 CUDA 运行库与 4 个 LingoFuse DLL。
- CPU 服务端到端：在 TestHost-1 用新构建的 `cpu\ct2_lf_service.exe` 加载本机模型并运行 Lazarus/FPC 自检台 `_1499_CTranslate2_LCL --auto --backend=cpu`，8/8 PASS（`backend=cpu`、`device=cpu`、`compute_type=int8`、`models_loaded=2`；`service_start` 14,500 ms、英→中 407 ms、中→英 703 ms、批量 391 ms）。
- GPU 运行时验证：把 GPU 变体产物与模型放到共享盘，在 TestHost-5（NVIDIA GPU）上执行 `ct2_lf_service.exe --backend gpu --models <models> --no-auto-download`；`ct2lf_client --mode info` 返回 `backend=cuda`、`device=cuda:0`、`cuda_device_count=1`、`available_backends=["cpu","cuda"]`、`compute_type=int8`、`models_loaded=2`、`models_ready=true`；`ct2lf_client --mode demo` 9/9 PASS（英→中 384 ms、中→英 500 ms、混合批量 1,152 ms）。
- 下载脚本：`python scripts\download_models.py --check --dest <本机模型目录>` 对两个模型均返回 READY（exit 0）；模拟 Release 包根布局时自动解析模型根为 `<包根>\models`。预编译 CPU 包内 `scripts\start_service.ps1 -Backend cpu`、`ct2lf_client.exe --mode info` 与 `--mode shutdown` 均已冒烟通过。