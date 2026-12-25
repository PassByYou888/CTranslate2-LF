# CTranslate2-LF

> **Z 系开源项目导航**：本项目属于 Z 系开源生态。项目入口 [zpascal.net/capability/ctranslate2.html](https://zpascal.net/capability/ctranslate2.html) · 能力与下载总览 [zpascal.net](https://zpascal.net/) · 桌面工作台 [Z-Studio](https://zpascal.net/zstudio.html) · 开源主页 [GitHub @PassByYou888](https://github.com/PassByYou888) · 问题反馈 [Issues](https://github.com/PassByYou888/CTranslate2-LF/issues)


> **开发理念：以人类为中心，借助 AI 的力量。** 老张的所有项目都坚持这一原则：离开 AI 之后，人类仍然可以胜任并接手现有的开发。例如，你现在使用一个仓库的代码继续开发，可以完全脱离 AI，依靠源码、文档和常规工程流程独立完成；AI 只是加速开发的力量，不是接手项目的门槛。

> 中文版：[README.md](README.md) | English version: [README_EN.md](README_EN.md) | 模型部署：[docs/MODEL_DEPLOYMENT.md](docs/MODEL_DEPLOYMENT.md) | C++ 构建：[docs/BUILD_CPP.md](docs/BUILD_CPP.md) | Pascal 接口：[clients/pascal/README.md](clients/pascal/README.md) | LLM 索引：[llms.txt](llms.txt)

**CTranslate2-LF（CT2-LF）：把上游 OpenNMT/CTranslate2 4.9.4 与 OPUS-MT 英中/中英双向翻译模型封装成 LingoFuse 应用级翻译服务节点 `ipc:ct2` 的开源项目——CPU/Ruy 与 NVIDIA CUDA 双后端可由调用方明确选择，内置模型自动下载与离线校验、C++ 服务端和 Pascal/Lazarus 客户端；MIT。**

> **作者的话**：CTranslate2 是高性能的 C++ 翻译推理引擎，LingoFuse 是跨语言 RPC 与进程间通信运行时。这个仓库把两者接成一个拿来就能用的本地翻译服务：引擎源码随仓提供，服务端一次构建，Pascal、C++ 或其他 LingoFuse 客户端只需要一个端点名就能调用。它不是把整个引擎复制进每个业务程序，也不是只能跑 GPU 的黑盒；CPU 和 CUDA 由用户明确选择，模型由脚本自动补齐，便于在开发机、无显卡机器和带 NVIDIA 显卡的机器上分别部署。

---

## 你现在在哪

第一次打开这个仓库，可以按下面的顺序往下看：

1. **这个仓库有什么用** — 三分钟了解它包含什么、能做什么、适合谁。
2. **上游影响与整合工作量** — 看 CTranslate2 4.9.4 与 LingoFuse 服务层的真实规模，以及本项目补了什么。
3. **应用级统一出口价值** — 为什么说它是调用方无需链接引擎 DLL 的统一翻译出口。
4. **仓库结构与使用** — 看目录、预编译包、模型下载、服务启动、Pascal 接口和 C++ 一体构建。
5. **项目状态与边界** — 看 CPU/CUDA 实测结果、Delphi 编译兼容范围和没有验证的部分。
6. **全部 Demo 界面截图** — 两张 Lazarus/FPC 自检台截图统一放在本文末尾，读完正文可以直接滑到最后看图。

想单独看模型与后端部署细节，去 [docs/MODEL_DEPLOYMENT.md](docs/MODEL_DEPLOYMENT.md)；想从 C++ 源码一体编译，去 [docs/BUILD_CPP.md](docs/BUILD_CPP.md)；想直接接 Pascal 单元，去 [clients/pascal/README.md](clients/pascal/README.md)；想让 AI 代理快速建立索引，把 [llms.txt](llms.txt) 交给它。

---

## 这个仓库有什么用

- **一处部署、任意 LingoFuse 客户端调用**：常驻服务 `ct2_lf_service.exe` 在 `ipc:ct2`（App 名 `CT2`）上提供 `translate`、`translate_batch`、`list_models`、`info`、`tokenize`、`shutdown` 六个 API。Pascal、C++ 等调用方只依赖 LingoFuse 运行时，不需要链接 `ctranslate2.dll`，也不携带 SentencePiece 或模型权重。
- **CPU 与 CUDA 双后端，用户明确选择**：服务端支持 `--backend auto|cpu|gpu`（别名 `--device`，环境变量 `CT2LF_BACKEND`）。CPU 变体使用 Ruy，GPU 变体使用 CUDA 12.x 并内置 CPU/Ruy 回退；`--backend cpu` 和 `--backend gpu` 分别强制指定后端，`--backend auto` 优先 CUDA、不可用时回退 CPU 并在 `info.backend_note` 说明。
- **模型自举与离线可校验**：仓库不入库模型权重。根目录 `download_models.py` 和 `scripts/download_models.py` 默认从公开的 ModelScope 仓库补齐 OPUS-MT 英中/中英两个模型，支持断点续传、SHA-256 校验、`--check` 完全离线校验和 `--source hf` 备用源；服务首次启动缺模型时也可自动补齐。
- **C++ 引擎源码随仓，一体 CMake 构建**：`ctranslate2/` 带有完整上游 CTranslate2 4.9.4 C++ 源码，`third_party/sentencepiece-0.2.1/` 带有 SentencePiece 0.2.1 源码；根目录 `CMakeLists.txt` 把 CTranslate2 本体、SentencePiece 静态库和 `src/ct2_lf_service.cpp` 一次性构建为服务端与运行库，不依赖外部预编译的 `ctranslate2.lib`。
- **Pascal 一等客户端与 Lazarus/FPC 自检台**：`clients/pascal/` 提供 5 个纯 Object Pascal 单元，`demos/CTranslate2Pascal_LCL/` 提供 Lazarus 4.8 + FPC 3.2.2 + LCL 可视化自检台 `_1499_CTranslate2_LCL`；提供显式 CPU 与显式 CUDA 两种实跑证据，Delphi 只做编译兼容验证。
- **可审计的工程证据**：`source-data/` 公开构建日志、CPU/CUDA demo 结果、显式 CPU/CUDA 实跑结果、Delphi 编译日志、模型 SHA-256 与 ModelScope 清单，方便复核本 README 中的结论。

### 上游影响与整合工作量

[OpenNMT/CTranslate2](https://github.com/OpenNMT/CTranslate2) 是自然语言处理社区广受欢迎的 C++ 推理引擎。本项目使用的 CTranslate2 4.9.4 版本在 GitHub 约有 4.8k Star、571 Fork；其核心引擎（`src/`、`include/`、`cli/`）包含约 396 个 C/C++/CUDA 源文件、约 74,948 行代码，随上游还带有约 6,546 个第三方 C/C++ 头文件与依赖。

本仓库不是给 CTranslate2 做一个薄薄的命令行包装，而是完成了一套可独立部署的跨语言集成：

- **C++ 服务适配层**：`src/ct2_lf_service.cpp` 约 1,199 行，实现 LingoFuse 注册与请求分发、CPU/CUDA 多后端选择、`compute_type` 自动降级、模型加载与目录探测、缺失模型自动补齐、UTF-8 JSON 信封、批量翻译与优雅关闭。
- **Pascal 客户端层**：`clients/pascal/` 5 个单元、约 2,165 行，封装类型、JSON、协议、`TCT2Client` 与 `TCT2ServiceManager`，负责连接复用、热链路重试、进程级 mesh 引用计数、服务启动/探活/优雅停止。
- **模型运维层**：`scripts/download_models.py` 约 298 行，仅用 Python 标准库实现 ModelScope 默认下载、hf-mirror 备选源、HTTP Range 断点续传、大小与 SHA-256 校验、离线 `--check`，并提供根目录同名入口。
- **构建与交付层**：根 `CMakeLists.txt` 把上游 CTranslate2 本体、SentencePiece 与服务层联合构建，附带 CPU 包和 GPU 分卷发布脚本、Lazarus demo 快照与完整验证数据源。

### 应用级统一翻译出口价值

很多翻译调用方只想把一段中文换成英文，或者把一句英文换成中文，并不想关心 CTranslate2 的模型目录、SentencePiece 词表、CUDA 运行库或 `compute_type`。**CTranslate2-LF 的定位就是 LingoFuse 应用侧的翻译统一出口**：只要本地服务进程启动，客户端拿到同一个 `ipc:ct2` 端点，就能完成单句、批量、分词、模型列表、健康检查和关闭。

对应用开发者来说，接入负担很低：

- **调用方不背引擎依赖**：不链接 `ctranslate2.dll`，不携带 SentencePiece，不分发模型权重；Pascal 客户端只需要 LingoFuse 运行时 DLL 和随仓的 Z 系单元（`clients\pascal\zcore`、`clients\pascal\render`）。
- **一个端点覆盖双向翻译**：`translate` 支持 `model="auto"` 按文本是否含 CJK 表意文字自动判断 `zh-en` 或 `en-zh`，`translate_batch` 最多一次 256 条逐条判方向。
- **部署形态可切换**：开发机用 CPU 包即可跑通；带 NVIDIA 显卡的机器换 GPU 包并通过 `--backend gpu` 验证 CUDA；同一调用代码无需改。
- **模型可提前准备，也可首次自举**：离线环境可以先运行一次 `download_models.py`，再以 `--no-auto-download` 或 `CT2LF_AUTO_FETCH=0` 启动；在线环境可以交给服务启动时自动补齐。

### 适用场景

- 需要在 Windows x64 桌面程序、命令行工具或后台服务里提供英中/中英本地翻译能力的 LingoFuse 应用。
- 希望在开发机用 CPU 变体验证功能，再在带 NVIDIA 显卡的机器上切换到 CUDA 变体验证性能的团队。
- 希望用 Pascal / Lazarus / FPC 直接调用翻译服务、又不想在 Pascal 工程中链接 C++ 推理库的开发者。
- 希望从源码复核 CTranslate2 4.9.4 本体、SentencePiece 与服务层联合构建方式的工程师。
- 需要把模型放在内网、只允许一次联网下载后离线运行的隔离环境。

### 演示截图

两张真实自检台截图统一放在本文末尾的“全部 Demo 界面截图”，正文只保留功能与构建说明；看完正文后直接滑到文末即可看到显式 CPU 与显式 CUDA 的实跑界面。

---

## 独立组件说明

本仓库最初来自 LingoFuse 的本地翻译服务节点实践，随后把上游 CTranslate2 4.9.4 完整 C++ 源码、SentencePiece 0.2.1 源码、LingoFuse 运行时包装与 Pascal 绑定副本、C++ 服务适配层、Pascal 客户端单元、Lazarus demo 源码快照、模型下载器与验证数据源一起整理成独立仓库。

它**不是** OpenNMT 官方仓库，也**不是** LingoFuse 官方仓库；`ctranslate2/`、`third_party/sentencepiece-0.2.1/`、`LF/` 保留各自上游许可与归属，新增服务层、Pascal 客户端、脚本与文档按根目录 `LICENSE` 的 MIT 许可发布。模型权重不在 Git 与 Release 大附件中，而是单独托管在公开的 ModelScope 仓库。读者可以复制、修改、分发和集成本仓库，也可以只在项目中使用其中的服务端、Pascal 单元或模型下载器。

---

## 授权与法律风险自评清单（使用前必读）

> 本节不是法律意见，不构成权利无瑕疵担保。商业使用、再分发或进入应用商店前，请结合所在法域咨询专业律师。

- **项目整体许可**：本仓库新增的服务适配层、Pascal 客户端、脚本、演示与文档按根目录 `LICENSE` 中的 MIT 许可发布（Copyright (c) 2026 老张）；再分发时需保留版权声明与许可声明。第三方源码与模型保留各自原许可，不因本仓库整体采用 MIT 而改变。
- **第三方组件许可**：`ctranslate2/` 为 CTranslate2 4.9.4（MIT）；`third_party/sentencepiece-0.2.1/` 为 SentencePiece 0.2.1（Apache-2.0）；`LF/` 为 LingoFuse 运行时包装与 nlohmann/json（均 MIT）；详细文件级归属与兼容性声明见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) 与 [`LICENSES/README.md`](LICENSES/README.md)。
- **模型权重许可**：OPUS-MT en-zh 模型按 Apache-2.0 发布，OPUS-MT zh-en 模型按 CC-BY-4.0 发布；模型权重不在 Git 或 Release 大附件中，下载器只从公开 ModelScope 仓库获取。再分发模型或修改模型时，请按模型仓库的许可保留归属与许可声明。
- **尚未完全核实的来源**：本仓库已核对随仓上游 LICENSE 与文件头；`source-data/` 是构建与验证记录，允许保留原始构建路径，不代表可原样对当前树重跑。若发现新的未列明第三方文件，请按 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) 维护规则补充声明。
- **专利与算法**：CTranslate2、SentencePiece、OPUS-MT 与神经网络翻译相关算法可能涉及专利或模型权利；作者未做自由实施（FTO）检索，不提供专利许可。商业分发或大规模使用前请自行评估。
- **安全与运行边界**：`ipc:ct2` 是本地 LingoFuse 进程间端点，不包含远程认证、TLS、HTTP 网关或公网暴露防护；不要把本服务直接暴露到不可信网络。
- **无担保与责任限制**：本项目按“现状”提供，不提供任何明示或暗示担保，详见 [`LICENSE`](LICENSE)。使用前请自行编译、验证目标平台、显卡驱动、模型行为与数据合规性。

**快速自评**：① 会分发源码或二进制？准备保留根 `LICENSE`、`THIRD_PARTY_NOTICES.md`、`LICENSES/` 与源文件版权头；② 会分发模型或修改模型？核对 OPUS-MT 各模型的许可与归属；③ 要商业发布或部署到生产？自行评估模型、算法与数据合规，并做目标平台/显存/吞吐验证；④ 不接受任一风险？不要使用或分发，或先完成替换与授权。

---

## 算法、著作权与专利说明

- **著作权与许可**：服务适配层、Pascal 客户端、下载器、脚本与文档由老张独立编写，按根目录 [`LICENSE`](LICENSE) 的 MIT 许可发布。`ctranslate2/` 保留 OpenNMT/CTranslate2 的上游版权与 MIT 许可；`third_party/sentencepiece-0.2.1/` 保留 SentencePiece 的上游版权与 Apache-2.0 许可；`LF/` 保留 LingoFuse 与 nlohmann/json 的版权与许可。完整清单见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)。
- **模型与数据**：本仓库不包含模型权重、训练数据或标准文本；模型由公开 ModelScope 仓库单独提供。翻译质量、分词行为与短句重复/音译属于上游模型行为，不是接口错误。
- **算法**：CTranslate2 的推理调度、SentencePiece 的分词与 OPUS-MT 的 Transformer 翻译属于公开的工程与数学方法；著作权通常保护具体代码表达，不延及抽象算法、数学公式或模型思想，不同法域认定不同。
- **专利**：作者不对神经网络翻译模型、推理引擎或分词算法作专利清理或授权声明，亦未做 FTO；商业使用前请自行检索或咨询律师。本项目不授予任何专利许可。
- **名称与标识**：`CTranslate2-LF`、`CT2-LF`、`CTranslate2`、`LingoFuse`、`OPUS-MT` 等名称仅用于说明来源、兼容性或技术栈，不代表 OpenNMT、LingoFuse、Helsinki-NLP 或任何组织的官方认证、赞助或背书。
- **无担保**：本项目按“现状”提供，不提供任何明示或暗示担保，使用风险由使用者自行承担，详见 [`LICENSE`](LICENSE)。

---

## 仓库结构与使用

- `src/ct2_lf_service.cpp` — 服务端：LingoFuse 注册、多后端、模型加载、自动补齐、JSON 信封与 6 个 API。
- `include/ct2lf_api.h` — v1 原生 C API 声明。
- `ctranslate2/` — 完整上游 CTranslate2 4.9.4 C++ 源码、CLI 与随仓第三方依赖，随仓构建。
- `LF/` — LingoFuse C/C++ 运行时包装与 nlohmann/json 只读依赖副本。
- `LF/pascal/` — `lingofuse_import.pas` 与 `lingofuse_helper.pas` Pascal 绑定副本。
- `third_party/sentencepiece-0.2.1/` — SentencePiece 0.2.1 源码，构建目录不入库。
- `clients/pascal/` — Pascal 客户端 5 个单元与 README；`legacy/` 为旧版独立客户端；`zcore/` 为随仓 Z 系基础库拷贝（zCore 全量 135 文件，含多平台 `Z.Define.inc`），`render/` 为 `Z.MemoryRaster` 等渲染依赖随仓拷贝。
- `demos/CTranslate2Pascal_LCL/` — Lazarus/FPC LCL 自检 demo 源码快照（编号 `_1499`）。
- `scripts/download_models.py` — 模型下载器实现（ModelScope 默认、HF 可选、`--check`、断点续传）。
- `scripts/start_service.ps1` — 选择 cpu/gpu 变体并后台启动服务。
- `scripts/run_q_demo.ps1` — 启动 Lazarus 图形 Demo 并输出结果 JSON。
- `scripts/run_pascal_demo.ps1` — 旧版 `ct2lf_client` 9 项回归。
- `download_models.py` — 根目录统一下载入口，转发到 `scripts/download_models.py`。
- `docs/BUILD_CPP.md` — C++ 一体构建、依赖库、LingoFuse 运行时与模型下载指南。
- `docs/MODEL_DEPLOYMENT.md` — 多后端、部署、ModelScope 与下载器手册。
- `docs/images/` — demo 截图（显式 CPU 与显式 CUDA 实测）。
- `source-data/` — 验证证据：CPU/GPU demo、显式 CPU/CUDA、Delphi 编译、模型 SHA-256 与旧版回归。
- `LICENSES/` 与 `THIRD_PARTY_NOTICES.md` — 第三方许可与模型归属。
- `CMakeLists.txt` — CTranslate2 + SentencePiece + `ct2_lf_service` 一体构建入口。
- `README.md` / `README_EN.md` / `llms.txt` — 中英文总览与 LLM 索引。
- `deploy/` — 不入库：本地构建与运行目录，含 exe、DLL、模型与日志。

### 快速开始（预编译包）

预编译二进制不放在源码树中，正式发布包放在 Releases：<https://github.com/PassByYou888/CTranslate2-LF/releases/tag/v0.3.0>（固定入口页：<https://github.com/PassByYou888/CTranslate2-LF/releases>），包含 CPU 包、GPU 分卷包和运行脚本；从源码构建见下文“C++ 一体构建”与 [`docs/BUILD_CPP.md`](docs/BUILD_CPP.md)。

模型权重不入库。首次使用先准备 Python 3.8+，然后拉取或校验模型（脚本自动选择模型目录：源码仓库为 `deploy\models`，解压后的 Release 包为 `<包根>\models`，也可用 `--dest` 指定）：

```powershell
python download_models.py --check
python download_models.py
python download_models.py --dest <模型根目录>
python download_models.py --source hf
```

启动服务与运行 Pascal 自检台：

```powershell
pwsh -File scripts\start_service.ps1 -Backend auto
pwsh -File scripts\run_q_demo.ps1 -Backend auto -TimeoutSec 180
deploy\ct2lf_client.exe --mode info
deploy\ct2lf_client.exe --mode shutdown
```

### 多后端选择与模型部署

服务端支持 `--backend auto|cpu|gpu`（别名 `--device`，环境变量 `CT2LF_BACKEND`，默认 `auto`）、`--gpu-index 0`、`--compute-type auto`、`--endpoint ipc:ct2`、`--app CT2`、`--models <dir>`、`--auto-download` / `--no-auto-download`（默认开启，环境变量 `CT2LF_AUTO_FETCH=0` 可关）、`--model-source modelscope|hf`（环境变量 `CT2LF_MODEL_SOURCE`）、`--inter-threads 2`、`--intra-threads 4`。

- `--backend cpu`：强制使用 CPU/Ruy 变体；在没有 CUDA 的机器上也能明确验证 CPU 路径。
- `--backend gpu`：强制使用 CUDA 变体；在 CPU 变体或没有可用 CUDA 设备的机器上以退出码 7 结束，并在 stderr 写明原因。
- `--backend auto`：优先 CUDA，不可用时回退 CPU，并在 `info.backend_note` 说明。
- 模型目录：`<models_root>\opus-mt-en-zh\` 与 `<models_root>\opus-mt-zh-en\` 各 8 个文件；仓库不提交权重。`--check` 完全离线校验 16 个文件，全部 READY 才返回 0。
- 首次启动自动补齐：服务在加载模型前同步调用 `scripts\download_models.py --source <model_source> --dest <models_root> --target service`；加载完成后再暴露 LingoFuse 端点。`info` / 探活只报告状态，不触发下载。
- 完整后端矩阵、字段说明、故障排查见 [`docs/MODEL_DEPLOYMENT.md`](docs/MODEL_DEPLOYMENT.md)；模型仓库为 <https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models>。

### 服务 API

请求与响应都是 UTF-8 JSON 字节加末尾 NUL，通过 LingoFuse `LF_ReadStringBytes` / `LF_WriteStringBytes` 传输。成功信封为 `{"ok":true,"v":1,"api":"...","data":{...},"meta":{...}}`，失败信封为 `{"ok":false,"v":1,"api":"...","error":{"code":"...","message":"..."},"meta":{...}}`。

App `CT2` 暴露 6 个 API：

- `translate` — 单句翻译；`model` 可省，默认 `auto`；`options` 支持 `beam_size`、`max_decoding_length`、`repetition_penalty`。
- `translate_batch` — 最多 256 条，逐条自动判方向。
- `list_models` — 列出已配置/已加载模型。
- `info` — 健康检查与探活，只报状态，不触发下载。
- `tokenize` — 返回分词结果。
- `shutdown` — 优雅停止服务。

`model="auto"` 按源文本是否含 CJK 表意文字判断 `zh-en` 或 `en-zh`；`en-zh` 由服务端自动加 `>>cmn_Hans<<` 前缀；也可显式传 `en-zh`、`zh-en` 或模型目录名。错误码实际启用 `invalid_request`、`model_not_found`、`internal`。`info` 返回 `service`、`version`、`ct2`、`backend`、`backend_variant`、`backend_requested`、`backend_note`、`device`、`device_index`、`cuda_device_count`、`available_backends`、`compute_type`、`compute_type_requested`、`endpoint`、`app`、`inter_threads`、`intra_threads`、`max_concurrent`、`models_loaded`、`models_ready`、`auto_fetch`、`auto_fetch_note`、`model_source`、`models_root`、`requests`、`errors`、`uptime_s`、`protocol`。

### Pascal 接口与演示

`clients/pascal/` 提供 5 个纯 Object Pascal 单元：`CTranslate2.Types.pas`、`CTranslate2.Json.pas`、`CTranslate2.Protocol.pas`、`CTranslate2.Client.pas`、`CTranslate2.Service.Manager.pas`。`TCT2Client` 提供 `Connect` 幂等、`Sync` 供 GUI 定时器、`CallRaw` 统一入口、热链路重试与进程级 LingoFuse mesh 引用计数；`TCT2ServiceManager` 负责按 `gpu`、`cpu`、单 exe 的顺序查找服务、启动、探活与优雅停止。

接口不链接 CTranslate2 或 SentencePiece，只依赖 LingoFuse Pascal 绑定与运行时 DLL；`lingofuse_import.pas` 与 `lingofuse_helper.pas` 已随仓放在 `LF\pascal\`。Pascal 编译统一由 Pascal Make 驱动（`pmmake demos\CTranslate2Pascal_LCL\pmmake.pms --build --mode=Release`），也兼容 Lazarus `lazbuild` 或 FPC 命令行；Z 系基础库已随仓放在 `clients\pascal\zcore\`（`Z.Core`、`Z.PascalStrings`、`Z.Json`、`Z.ShellRunner` 等 zCore 全量 135 文件，含多平台 `Z.Define.inc`），`Z.MemoryRaster` 等渲染依赖放在 `clients\pascal\render\`，工程文件直接引用仓内目录，不再需要外部单元目录。详细 API 与编译参数见 [`clients/pascal/README.md`](clients/pascal/README.md)。

`demos/CTranslate2Pascal_LCL/` 是 Lazarus 4.8 + FPC 3.2.2 + LCL 可视化自检台 `_1499_CTranslate2_LCL` 的源码快照。界面提供 `auto / cpu / gpu` 后端单选与“开始自检”按钮，依次执行 `service_start`、`info_backend`、`list_models`、`translate_en_zh`、`translate_zh_en`、`tokenize`、`translate_batch`、`error_model_not_found` 8 项检查，写出 `_result.json`、`_run.log`、`_service.log` 与 `_screen.png`，`--auto` 支持无人值守。编译命令：

```powershell
pmmake demos\CTranslate2Pascal_LCL\pmmake.pms --build --mode=Release
```

工程相对输出到 `..\Binary`，中间文件进 `..\Temp`。demo 界面、点击路径与产物说明见 [`demos/CTranslate2Pascal_LCL/README.md`](demos/CTranslate2Pascal_LCL/README.md)。

### C++ 一体构建

依赖 Windows x64、Visual Studio 2022（MSVC x64）、CMake 3.24+、Windows SDK；GPU 变体另需 NVIDIA CUDA Toolkit 12.x（实测 12.6）。CTranslate2 4.9.4 C++ 本体已随仓放在 `ctranslate2\`，SentencePiece 0.2.1 源码在 `third_party\sentencepiece-0.2.1\`，根目录 `CMakeLists.txt` 默认把两者与 `src\ct2_lf_service.cpp` 一起构建（`CT2LF_BUNDLED_CT2=ON`、`CT2LF_BUNDLED_SPM=ON`），不再依赖外部预编译的 `ctranslate2.lib` 或 `sentencepiece.lib`。

LingoFuse 运行时不会提交到 Git，配置时用 `LINGOFUSE_BIN_DIR` 指向已有 `LingoFuse64.dll`、`z_ipc_64.dll`、`mimalloc64.dll`、`mimalloc-redirect.dll` 的目录，post-build 会自动复制到 exe 旁。CUDA 变体另需把 `CUDA_BIN_DIR` 指向本机 CUDA 12.x 的 `bin` 目录，并确保 `nvcc` 所在工具链可用。

```powershell
cmake -S . -B build-cpu -G "Visual Studio 17 2022" -A x64 -DCT2LF_BACKEND=cpu -DLINGOFUSE_BIN_DIR=<LingoFuse 运行时目录>
cmake --build build-cpu --config Release --parallel 16

cmake -S . -B build-gpu -G "Visual Studio 17 2022" -A x64 -DCT2LF_BACKEND=gpu -DLINGOFUSE_BIN_DIR=<LingoFuse 运行时目录> -DCUDA_BIN_DIR=<CUDA 12.x bin 目录>
cmake --build build-gpu --config Release --parallel 16
```

一体构建产物包含 `build-cpu\Release\ct2_lf_service.exe`、`ctranslate2.dll`、4 个 LingoFuse 运行时 DLL；GPU 变体还会在 `Release\` 旁放置 `cudart64_12.dll`、`cublas64_12.dll`、`cublasLt64_12.dll`。默认同时构建上游命令行工具 `ct2-translator.exe`（位于 `build-*\ctranslate2-build\cli\Release\`，运行前把 `ctranslate2.dll` 复制到同目录）；可用 `-DCT2LF_BUILD_CT2_CLI=OFF` 关闭。CTranslate2 固定以 `WITH_MKL=OFF`、`WITH_DNNL=OFF`、`WITH_RUY=ON`、`WITH_CUDNN=OFF`、`OPENMP_RUNTIME=COMP`、`BUILD_TESTS=OFF` 构建，GPU 变体以 `WITH_CUDA=ON`、`CMAKE_CUDA_ARCHITECTURES=61-real;75-real;86-real;89-real;86-virtual` 构建。若需兼容旧的外部预构建方式，可传 `-DCT2LF_BUNDLED_CT2=OFF -DCT2_ROOT=... -DCT2_LIB=...`。完整变量、依赖说明和模型目录见 [`docs/BUILD_CPP.md`](docs/BUILD_CPP.md)。

---

## 文档与数据源

- [`docs/BUILD_CPP.md`](docs/BUILD_CPP.md) — CTranslate2 本体 + SentencePiece + 服务端 CMake 一体构建、依赖库、LingoFuse 运行依赖、模型下载目录说明。
- [`docs/MODEL_DEPLOYMENT.md`](docs/MODEL_DEPLOYMENT.md) — 多后端、`info` 字段、模型部署、ModelScope 与下载器、故障排查。
- [`clients/pascal/README.md`](clients/pascal/README.md) — Pascal 接口单元、编译参数（由 Pascal Make 生成/矫正，兼容 Lazarus/FPC）与方法说明。
- [`demos/CTranslate2Pascal_LCL/README.md`](demos/CTranslate2Pascal_LCL/README.md) — Lazarus demo 界面、点击路径与产物。
- [`source-data/`](source-data/) — 构建日志、CPU/GPU demo 结果、显式 CPU/CUDA 实跑结果与 Delphi 编译日志、模型 SHA-256 与 ModelScope 清单。
- [`PLATFORM_COMPATIBILITY.md`](PLATFORM_COMPATIBILITY.md) — 平台与编译器兼容边界。
- [`LICENSE_OVERVIEW.md`](LICENSE_OVERVIEW.md) — 许可与第三方归属总览。
- [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) 与 [`LICENSES/README.md`](LICENSES/README.md) — 第三方组件逐项归属与许可全文入口。

---

## 项目状态与边界

- **Windows x64 构建与运行已验证**：CPU 变体与 GPU/CUDA 变体均通过根 `CMakeLists.txt` 从随仓 CTranslate2 4.9.4 与 SentencePiece 0.2.1 一体构建。
- **显式 CPU 与显式 CUDA 自检均通过**：2026-12-21 在 GPU 环境（CUDA）运行 Lazarus/FPC 自检台 `_1499_CTranslate2_LCL`，`--auto --backend=cpu` 8/8 PASS（`backend=cpu`、`device=cpu`、`compute_type=int8`、`cuda_device_count=0`），`--auto --backend=gpu` 8/8 PASS（`backend=cuda`、`device=cuda:0`、`cuda_device_count=1`、`available_backends=["cpu","cuda"]`、`compute_type=int8`）。证据与截图在 `source-data\cpu_explicit\`、`source-data\gpu_explicit\` 与 `docs/images\`。
- **其他实测记录**：2026-12-21 在 CPU 环境 完成 C++ 一体构建（CPU 与 CUDA 变体），在 GPU 环境（CUDA） 用 CUDA 变体运行 `ct2lf_client --mode demo` 9/9 PASS；更早的 CPU 环境 CPU 回退与 GPU 环境（CUDA） 探测记录保存在 `source-data\`。模型下载器已实测 ModelScope 自动补齐、离线校验、断点续传与 hf-mirror 备用源。
- **Pascal 编译兼容**：5 个 Pascal 客户端单元已通过 RAD Studio 37.0 `dcc32.exe` / `dcc64.exe` 的 Win32 / Win64 编译兼容验证（exit 0；2026-12-26 用随仓 `clients\pascal\zcore`、`clients\pascal\lf` 重跑确认）；**只验证编译兼容，不提供 Delphi demo，未做 Delphi 运行验证**。运行期以 Lazarus/FPC 为准。
- **未验证边界**：当前只在 Windows x64 上构建和验证，Linux、macOS 与其他编译器未实测；其他显卡、多卡 `--gpu-index`、不同 `compute_type` 落位以实际日志为准；CUDA 版 CTranslate2 以 `WITH_CUDNN=OFF` 构建，未做 cuDNN 路径验证；上游单元测试以 `BUILD_TESTS=OFF` 未编译未运行（计为跳过）；未做 1000 次长稳压测、吞吐/显存基准、HTTP 桥、MCP 工具与跨机 `tcp:` 网格。
- **模型行为边界**：OPUS-MT 是约 1.55 亿参数级小模型，短句可能出现重复或音译，属于模型行为而非接口错误。
- **发布产物**：CPU 包与 GPU 分卷包见 Releases：<https://github.com/PassByYou888/CTranslate2-LF/releases/tag/v0.3.0>；模型权重不入 Git、不进 Release 大附件，只通过公开 ModelScope 仓库下载。

---

## 许可证

本项目新增源码、脚本、演示与文档采用 **MIT License**（见根目录 [`LICENSE`](LICENSE)）。第三方组件保留各自许可：CTranslate2 MIT、SentencePiece Apache-2.0、LingoFuse MIT、nlohmann/json MIT、OPUS-MT en-zh Apache-2.0、OPUS-MT zh-en CC-BY-4.0；逐项清单见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) 与 [`LICENSES/`](LICENSES/README.md)。再分发时请保留根 `LICENSE`、第三方声明、许可全文与源文件版权头。使用前请先阅读上面的“授权与法律风险自评清单（使用前必读）”。

---

## 相关项目

- **[OpenNMT/CTranslate2](https://github.com/OpenNMT/CTranslate2)** — 上游 C++ 推理引擎，本项目完整带入其 4.9.4 源码并保留 MIT 许可。
- **[LingoFuse](https://github.com/PassByYou888/LingoFuse)** — 跨语言 RPC 与进程间通信运行时，本项目在 `ipc:ct2` 上注册 App `CT2`，并使用其 Pascal 绑定。
- **[CTranslate2-LF 模型仓库](https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models)** — OPUS-MT 英中/中英模型、校验文件与模型说明的公开托管仓库。

**本仓库在生态中的位置**：它位于 CTranslate2 引擎与 LingoFuse 应用之间，负责把 C++ 推理引擎封装成稳定的本地服务端点；客户端只需要 LingoFuse 运行时即可接入。上游项目与本项目互不隶属，名称仅用于说明来源与兼容性，不代表 OpenNMT 或 LingoFuse 官方认证、赞助或背书。

---

## 技术体系构成

按项目源码文件归类：

- 跨语言 RPC 与分布式体系（S07）
- AI 体系（S17）

---

## 代码量统计

- 代码行（非空、非注释）：2,145,247 行
- 物理行：2,809,162 行
- 代码文件：10,274 个
- 语言构成：C/C++ 1,586,782 行（74.0%）；HTML/CSS 470,521 行（21.9%）；Python 61,684 行（2.9%）；Pascal 15,507 行（0.7%）；JavaScript 6,854 行（0.3%）；其余语言合计 3,899 行（0.2%）
- 统计口径：代码行为非空且非注释行，不统计二进制、窗体与工程描述文件。

---

## AI 重生成成本假设估算

> 说明：本仓库代码不一定是全部由 AI 生成，很多可能由人工编写；以下仅为“如果本项目全部代码由 AI 从零重新生成”的假设性估算，不代表实际发生费用。价格按 2026 年 12 月 API 标价（1 美元 ≈ 7.1 元人民币）；假设白天工作（不使用 DeepSeek 夜间空闲折扣），按统计学估算，平均每个项目会失败 3 次以上；这里按 3 次失败保守计算（1 次成功 + 3 次失败重试，共 4 次尝试），每轮尝试按源码 token 的输入 5 倍、输出 2 倍计算，不含缓存与 Batch 折扣。
>
> 所有项目都不是凭空造出来的，而是在反反复复的失败、跌倒与重试中不断尝试做出来的，这也是 AI 智能体开发项目的常态。在智能体与 AI 时代普及之前，作者经常推翻自己的设计与架构；每一次推翻都是一次进步，每一次推翻也都是从头再来。大家可以从 ZServer4D，以及从 ZNet 到 ZNetV2 等项目的演进中看到这种蛛丝马迹。

- 源码规模：约 42,103,574 tokens（按 3.34 字符/token 抽样换算）
- 假设 token 消耗：输入约 842,071,480 tokens、输出约 336,828,592 tokens
- DeepSeek（deepseek-v4-pro 白天价）：约 ¥16,673（$2,348）
- Claude（Claude Sonnet 5.5/5.6）：约 ¥35,872（$5,052）
- GPT（GPT-6.2 Sol）：约 ¥35,872（$5,052）

---

## 全部 Demo 界面截图

下面两张截图是 Lazarus/FPC 自检台 `_1499_CTranslate2_LCL` 在 GPU 环境（CUDA） 上的真实运行结果，分别对应显式 CPU 与显式 CUDA，不使用 `auto` 回退截图。

### Lazarus/FPC · 显式 CPU 模式

**显式选择 cpu 后端：`backend=cpu`、`device=cpu`、`compute_type=int8`、`cuda_device_count=0`，8 项自检全部 PASS；service_start 12,312 ms、英→中 406 ms、中→英 609 ms、批量 3 句 406 ms。**

![GPU 环境（CUDA） 显式 CPU 模式 Pascal LCL 自检台](docs/images/ct2lf_pascal_demo_cpu.png)

### Lazarus/FPC · 显式 CUDA 模式

**显式选择 gpu 后端：`backend=cuda`、`device=cuda:0`、`cuda_device_count=1`、`available_backends=["cpu","cuda"]`、`compute_type=int8`，8 项自检全部 PASS；service_start 12,109 ms、英→中 1,203 ms、中→英 407 ms、批量 3 句 407 ms。**

![GPU 环境（CUDA） 显式 CUDA 模式 Pascal LCL 自检台](docs/images/ct2lf_pascal_demo_gpu.png)

---

## 关于作者

**老张（GitHub：PassByYou888）**

Pascal / Delphi / Lazarus 与跨语言基础设施作者，维护 LingoFuse、Z 系基础库与多语言开源项目。做 CTranslate2-LF 是为了把成熟的 C++ 翻译推理引擎接入 LingoFuse 的统一服务出口，让 Pascal、C++ 和其他语言的应用不必各自携带引擎和模型；同时把 CPU/CUDA 后端、模型下载、构建与验证证据一起公开，方便复核和集成。

欢迎提 Issue、PR 或直接拿去集成。采用前请务必自行编译并验证你的实际平台、显卡、模型和合规边界。

**2026**，按个人需要持续维护；不承诺产品级 SLA。

<!-- ZMODELS:START -->
## 可用大模型（ModelScope PassByYou888）

本项目的本地大模型由 [PassByYou888](https://www.modelscope.cn/organization/PassByYou888) 托管在 ModelScope，共 7 个适用模型；每个模型在本项目中的作用、原始发源地（上游）、许可与下载命令见 [MODELS.md](MODELS.md)，网站存档见 [zpascal.net/models.html](https://zpascal.net/models.html)。

适用模型：`nllb-200-distilled-600m-ct2-int8`、`m2m100-418m-ct2-int8`、`m2m100-1.2b-ct2-int8`、`opus-mt-ja-zh-ct2-int8`、`opus-mt-zh-ja-ct2`、`opus-mt-zh-de-ct2`、`opus-mt-de-zh-ct2`
<!-- ZMODELS:END -->
