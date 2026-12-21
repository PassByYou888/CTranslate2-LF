# CTranslate2-LF 许可协议统一说明

> 适用项目：`CTranslate2-LF`（GitHub：`PassByYou888/CTranslate2-LF`）
> 规范版本：Z 系 GitHub 开源项目《许可协议统一规范》v1.0（2026-12-21）
> 整理基线：`main` 分支提交 `5ec3eb6`（整理前 HEAD）；本文件只汇总许可事实，不替代根 `LICENSE` 与第三方许可原文，也不构成法律意见。

## 1. 结论速览

- 项目定位：CTranslate2 翻译引擎的 LingoFuse 服务节点（ct2_lf_service） + Pascal 客户端与 LCL 自检 demo + OPUS-MT 模型下载器
- 根许可：**MIT（根许可）+ 第三方组件与模型各自原许可**
- SPDX 标识：`MIT`
- 版权归属：Copyright (c) 2026 老张；第三方版权归 CTranslate2/SentencePiece/LingoFuse/nlohmann/json/OPUS-MT 等各权利人
- 根许可全文：`LICENSE`（MIT 全文）
- 第三方材料登记：`THIRD_PARTY_NOTICES.md` 逐项清单 + `LICENSES/` 许可全文
- 许可结构：MIT 主许可 + CTranslate2/SentencePiece/LingoFuse/nlohmann/json/OPUS-MT 各自原许可（已登记并附全文）
- 商业分发关注度：**中**。第三方与 OPUS-MT 模型已登记并附全文；分发时须保留 Apache-2.0 与 CC-BY-4.0 归属，GPU 包的 CUDA 运行库受 NVIDIA CUDA EULA 约束，模型权重另仓托管，Windows 外未验证。

## 2. 原创部分与许可范围

根 `LICENSE` 适用于作者编写的服务封装 `src/ct2_lf_service.cpp`、C API 头 `include/ct2lf_api.h`、Pascal 客户端与 demo、下载与服务脚本、文档与验证证据；`LF/`、`third_party/sentencepiece-0.2.1/`、模型权重与第三方运行库不属于作者原创，按各自原许可执行。

## 3. 第三方组件与派生来源

- CTranslate2（OpenNMT/CTranslate2，版本 4.9.4，提交 `767f1168`，MIT，Copyright (c) 2018- SYSTRAN）：完整 C++ 源码随仓放在 `ctranslate2/`（MIT，不改其源码），由根 `CMakeLists.txt` 与 `src/ct2_lf_service.cpp` 一体编译为 `ctranslate2.dll` 与 `ct2_lf_service.exe`；全文 `LICENSES/CTranslate2-MIT.txt`。其构建可能捆绑的 cpu_features（Apache-2.0）、ruy（Apache-2.0）、cutlass（BSD-3-Clause）、spdlog（MIT）、cxxopts（MIT）、thrust/CCCL（Apache-2.0 with LLVM exceptions）按上游各自许可执行，全文见上游源码树。
- SentencePiece 0.2.1（Apache-2.0，Copyright (c) 2018 Google Inc.）：`third_party/sentencepiece-0.2.1/` 为未修改源码，静态链接 `sentencepiece.lib`；全文 `LICENSES/SentencePiece-Apache-2.0.txt`。
- LingoFuse（MIT，Copyright (c) 2026 老张）：`LF/` 为 C/C++ 运行时包装与加载器只读依赖副本；部署/发布包链接 `LingoFuse64.dll`、`z_ipc_64.dll`、`mimalloc64.dll`、`mimalloc-redirect.dll`；全文 `LICENSES/LingoFuse-MIT.txt`。
- nlohmann/json 3.12.0（MIT，Copyright (c) 2013-2025 Niels Lohmann）：`LF/nlohmann/json.hpp` 未修改随仓；全文 `LICENSES/nlohmann-json-MIT.txt`。
- OPUS-MT 模型权重：不随源码树分发，托管于公开 ModelScope 仓库 `PassByYou888/ctranslate2-lf-models`（`opus-mt-en-zh` 为 Apache-2.0，`opus-mt-zh-en` 为 CC-BY-4.0，均源自 University of Helsinki NLP group 的 CTranslate2 转换版）；全文 `LICENSES/OPUS-MT-en-zh-Apache-2.0.txt`、`LICENSES/OPUS-MT-zh-en-CC-BY-4.0.txt`、`LICENSES/CC-BY-4.0.txt`。
- 构建工具与 CUDA 运行库：Visual Studio 2022/MSVC、CMake、Windows SDK、CUDA Toolkit 12.6 不随源码分发；GPU 发布包内 `cudart64_12.dll`、`cublas64_12.dll`、`cublasLt64_12.dll` 受 NVIDIA CUDA Toolkit EULA 约束。

## 4. 非代码资产、预编译产物与外部依赖

- OPUS-MT 英中/中英两个模型共 16 个文件（每个模型 8 个文件，含模型与词表配置），不入 Git；由 `download_models.py` 从 ModelScope 拉取并做大小与 SHA-256 校验，校验清单存 `source-data/`。
- `docs/images/` 截图、`source-data/` 构建与运行日志、CPU/GPU 自检结果与 Delphi 编译日志；均为作者项目产物或实测证据。
- 预编译 `ct2_lf_service.exe`、客户端与运行时 DLL 不入源码树，作为 GitHub Releases 附件分发（<https://github.com/PassByYou888/CTranslate2-LF/releases/tag/v0.3.0>）。

## 5. 专利、标准与名称

- 本仓库不提供专利 FTO 分析；机器翻译模型输出与第三方编解码/运行库的使用不因 MIT 根许可而获得第三方专利授权。
- OPUS-MT zh-en 模型为 CC-BY-4.0，对外分发或展示衍生成果时须保留署名；NVIDIA CUDA 运行库再分发须遵守 CUDA EULA。

## 6. 分发义务与使用前自评

- 分发源码或二进制前：保留 `LICENSE`、版权声明与源文件头归属；随分发附带仓库现有 `THIRD_PARTY_NOTICES.md` 与 `LICENSES/` 中的第三方声明与全文。如项目为 GPL 许可，须按 GPLv3 提供对应源码并沿用同一许可。
- 修改第三方文件时：保留原版权头与许可声明，并注明修改内容与日期。
- 商业分发、闭源集成、应用商店或硬件内置前：逐项核对第 3、4、5 节的第三方条款与专利状态；GPL 项目不得把衍生作品改为闭源专有许可。
- 不接受任一残余风险时：先替换相关组件或取得授权，否则不要使用或分发。

## 7. 残余风险与待办

- 当前只在 Windows x64 构建与验证；Linux、macOS 与其他编译器未实测。
- CTranslate2 上游以 `BUILD_TESTS=OFF` 构建，上游单元测试未编译未运行；只验证了引擎编译与 CT2-LF 服务/客户端端到端路径。
- GPU 仅覆盖 HPC888 的 GTX TITAN X 12 GB 与 Tesla P40 24 GB，以及 AIBASE5 的 Tesla P40；其他显卡与多卡 `--gpu-index` 未实测；CUDA 版 `WITH_CUDNN=OFF`，未验证 cuDNN 路径。
- 未做 1000 次长稳压测、吞吐/显存基准、HTTP 桥、MCP 工具与跨机 `tcp:` 网格；OPUS-MT 约 1.55 亿参数，短句可能出现重复或音译（模型行为）。
- CTranslate2 捆绑上游组件与 CUDA 运行库的许可全文不全部随本仓存放，正式分发二进制前须核对上游许可与 NVIDIA EULA 并随包保留声明。

## 8. 维护规则

- 根 `LICENSE` 是根许可的唯一权威文本；本文件只做汇总，冲突时以根许可与第三方原文为准。
- 新增或升级第三方代码、资源、预编译产物时，同步更新 `THIRD_PARTY_NOTICES.md`、`LICENSES/`、源文件头与本文件。
- 第三方许可不得被根许可覆盖或重写；不得删除上游版权头与许可文本。
- 修改本文件须更新整理日期与基线提交。

## 9. 声明

本文件不构成法律意见，不提供专利 FTO 分析，也不构成权利无瑕疵担保。采用前请按自身使用场景核对全部许可原文；有商业或合规疑问时咨询专业律师。
