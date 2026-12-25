# CTranslate2-LF 平台、编译器与兼容性统一规范

> 适用项目：`CTranslate2-LF`（GitHub：`PassByYou888/CTranslate2-LF`）
> 规范版本：Z 系 GitHub 开源项目《平台与编译器兼容性统一规范》v1.0（2026-12-21）
> 整理基线：`main` 分支提交 `5ec3eb6`（整理前 HEAD）；证据来自仓库 README、`docs/`、`THIRD_PARTY_NOTICES.md` 与本次文件扫描。

## 1. 规范摘要

- 项目定位：CTranslate2 翻译引擎的 LingoFuse 服务节点（ct2_lf_service） + Pascal 客户端与 LCL 自检 demo + OPUS-MT 模型下载器
- 实现语言：C++17（MSVC 2022 / CMake，Windows x64 服务端）；Object Pascal（Pascal 客户端 5 单元 + Lazarus/FPC 3.2.2 LCL demo）；Python 3.8+（模型下载器）；PowerShell（启动脚本）
- 已验证平台与编译器：见第 3 节（只列仓库有记录者）。
- 源码设计或可移植目标：3 条，见第 4 节。
- 明确不支持或未实测：4 条，见第 4 节。
- 统一结论：Windows x64 上 MSVC 2022/CMake 构建 CPU 与 CUDA 12.6 双变体；CPU 环境/GPU 环境（CUDA）/GPU 环境（CUDA） 端到端 8/8 PASS，Pascal 客户端 FPC 3.2.2 运行、Delphi 37 仅编译；Linux/macOS 未验证。

## 2. 兼容性分级图例

- L1 运行级验证：已在目标 OS/CPU 上编译并实际运行测试、演示或自测通过。
- L2 编译级验证：已在目标 OS/CPU 上编译链接通过，但未运行或仅少量运行。
- L3 源码可用、未记录实测：源码或构建脚本面向该目标，但仓库内没有可核实的构建/运行记录；对外不宣称已支持。
- L4 明确不支持/不适用：编译期拒绝、文档明确不支持或不在项目职责范围。

## 3. 已验证环境

- Windows x64：Visual Studio 2022（MSVC，MSBuild 17.14.60）与 CMake 3.24+ 构建 CPU/Ruy 变体与 CUDA 12.6 GPU 变体；仓库内置 CTranslate2 4.9.4 C++ 源码，以 `WITH_CUDA=ON`、`WITH_CUDNN=OFF`、`WITH_MKL=OFF`、`WITH_RUY=ON`、`OPENMP_RUNTIME=COMP`、`BUILD_TESTS=OFF` 构建，提交 `767f1168`。
- CPU 环境（Windows x64，本机无 NVIDIA 显卡）：`--backend=auto` 走 GPU 变体回退 CPU，Lazarus demo `_1499_CTranslate2_LCL` 8/8 PASS；强制 `--backend gpu` 退出码 7；空目录 `--no-auto-download` 退出码 2；ModelScope 自动补齐 16 个文件、`.part` 断点续传与 `--check` 实测通过，hf 备用源实测通过。
- GPU 环境（CUDA，CUDA Toolkit 12.6）：GPU 变体 `backend=cuda`、`device=cuda:0`、`models_loaded=2`、`models_ready=true`；Pascal demo `--backend=gpu --auto` 8/8 PASS；`--backend=auto` 自动选 `cuda:0`；`compute_type auto` 在 NVIDIA GPU 降级到 `int8`，显式 `float32` 可用。
- GPU 环境（CUDA，CUDA 12.6）：显式 `--backend=cpu` 与 `--backend=gpu` 两次 LCL 自检均 8/8 PASS（`source-data/cpu_explicit`、`source-data/gpu_explicit`）。
- Pascal 客户端与 demo：Lazarus 4.8 / FPC 3.2.2 构建并运行通过；RAD Studio 37.0 `dcc32`/`dcc64` 对 Win32/Win64 仅做编译兼容验证，均 exit 0，不提供 Delphi demo。
- 模型下载器：Python 3.8+ 仅依赖标准库；离线 `--check` 校验 16 个文件；ModelScope 与 hf-mirror.com 下载及断点续传实测通过。
- 一体构建整改（2026-12-21）：CPU 环境 上用仓库内置 `ctranslate2\` + SentencePiece 源码通过根 CMake 成功编译 CPU/GPU 两个变体（VS2022 + CMake 3.31 + CUDA 12.6）；CPU 变体在 CPU 环境 配合 Lazarus/FPC demo 8/8 PASS；GPU 变体在 GPU 环境（CUDA） NVIDIA GPU 上 `--backend gpu` 返回 `backend=cuda`、`device=cuda:0`、`compute_type=int8`，JSON 客户端 9/9 PASS。

## 4. 源码设计目标、未验证平台与不支持项

源码设计或可移植目标：

- 服务端 C++17/CMake 面向 Windows x64；README 明确当前只在 Windows x64 构建和验证，Linux/macOS 与其他编译器未实测。
- GPU 变体同时内置 CPU/Ruy 回退；`--backend auto` 优先 CUDA，不可用时回退 CPU 并记录 `info.backend_note`。
- Pascal 客户端与 LCL demo 只依赖 LingoFuse 运行时 DLL，不链接 CTranslate2/SentencePiece，也不携带模型权重。

未验证或明确不支持：

- Linux、macOS 与其他编译器：未实测，需要自行验证。
- Delphi 运行期与 demo：未验证；只做 RAD Studio 37.0 Win32/Win64 编译兼容。
- cuDNN、CTranslate2 上游单元测试、1000 次长稳压测、吞吐/显存基准、HTTP 桥、MCP 工具与跨机 tcp 网格：未验证。
- 其他 GPU 型号与多卡 `--gpu-index`：未实测。

## 5. 编译器、语言模式与构建链

- 服务端：Visual Studio 2022 MSVC + CMake 3.24+，Windows x64；仓库随带 CTranslate2 4.9.4 C++ 源码（`ctranslate2\`）与 SentencePiece 0.2.1 源码并由根 `CMakeLists.txt` 一体构建；CUDA 变体需 CUDA 12.x（实测 12.6）。
- Pascal：FPC 3.2.2 / Lazarus 4.8（LCL demo）与 Delphi 37.0 `dcc32`/`dcc64`（仅编译兼容）。
- 模型下载器：Python 3.8+ 标准库；启动与演示脚本：PowerShell。

## 6. 运行时与外部依赖

- Windows x64；服务端需要 CTranslate2 动态库 `ctranslate2.dll` 与 LingoFuse 运行时 DLL（`LingoFuse64.dll`、`z_ipc_64.dll`、`mimalloc64.dll`、`mimalloc-redirect.dll`）；GPU 变体另需 `cudart64_12.dll`、`cublas64_12.dll`、`cublasLt64_12.dll` 及可用 CUDA 设备。
- 两个 OPUS-MT 模型共 16 个文件托管在 ModelScope `PassByYou888/ctranslate2-lf-models`，不入 Git；首次启动可自动补齐或手动运行 `python download_models.py`。
- CPU 变体不依赖 GPU；GPU 变体无可用 CUDA 设备时 `--backend auto` 回退 CPU，`--backend gpu` 以退出码 7 结束。

## 7. 兼容性边界与已知限制

- GPU 实测仅覆盖 NVIDIA GPU 与 NVIDIA GPU；实测卡上 `compute_type` 落到 `int8`，其他显卡默认落位以实际日志为准。
- CUDA 版关闭 cuDNN，未验证 cuDNN 路径；未做多卡与 `--gpu-index` 实测。
- OPUS-MT 为约 1.55 亿参数小模型，短句可能出现重复或音译，属模型行为而非接口错误。

## 8. 构建与验证入口

- CPU：`cmake -S . -B build-cpu -G "Visual Studio 17 2022" -A x64 -DCT2LF_BACKEND=cpu -DLINGOFUSE_BIN_DIR="<lingofuse-root>/Binary"`，再 `cmake --build build-cpu --config Release`。
- GPU：设置 `CUDA_PATH` 指向 CUDA 12.x，`cmake -S . -B build-gpu -G "Visual Studio 17 2022" -A x64 -DCT2LF_BACKEND=gpu -DLINGOFUSE_BIN_DIR="<lingofuse-root>/Binary" -DCUDA_BIN_DIR="<ProgramFiles>/NVIDIA GPU Computing Toolkit/CUDA/v12.6/bin"`，再 `cmake --build build-gpu --config Release`。完整说明见 `docs/BUILD_CPP.md`。
- Pascal demo：`pmmake demos\CTranslate2Pascal_LCL\pmmake.pms --build --mode=Release`（由 Pascal Make 生成/矫正 `demos\CTranslate2Pascal_LCL\_1499_CTranslate2_LCL\_1499_CTranslate2_LCL.lpi`；LingoFuse 绑定随仓在 `LF\pascal\`，完整 Z 系基础库随仓在 `clients\pascal\zcore\`，`Z.MemoryRaster` 渲染依赖随仓在 `clients\pascal\render\`，无需外部单元目录）。
- 模型与服务：`python download_models.py --check` 或 `python download_models.py`；`pwsh -File scripts\start_service.ps1 -Backend auto`。
- 预编译包：GitHub Releases <https://github.com/PassByYou888/CTranslate2-LF/releases/tag/v0.3.0>。

## 9. 复核记录与维护规则

- 本文件整理日期：2026-12-21；整理前基线提交：`5ec3eb6`。
- 本次整理只新增说明文档，不改动源码、工程文件或构建脚本，不把 L2/L3 结论升级为运行级验证。
- 若在目标平台完成真实运行验证，请补充：OS 与版本、CPU 架构、编译器与版本、构建命令、运行或自测结果、日期，再把相应目标从 L2/L3 上调。
- 新增目标平台、编译器版本或条件编译分支时，须同步更新本文件与 README；若只记录理论可移植性，必须明确标注 L3 而非“已支持”。
