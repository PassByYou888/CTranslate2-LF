# CTranslate2-LF（CT2-LF 翻译服务，0.3.0）

CTranslate2-LF 把本地编译的 CTranslate2 翻译引擎包装成一个独立的 LingoFuse 服务节点：常驻进程 `ct2_lf_service.exe` 加载 OPUS-MT 英中 / 中英双向模型，在 `ipc:ct2`（App 名 `CT2`）上暴露原始文本进、原始文本出的翻译 API。Pascal、C++ 等任意语言只依赖 LingoFuse 运行时即可调用，不需要链接 `ctranslate2.dll`，也不携带 SentencePiece 与模型权重。

0.3.0 在 0.2.0 双后端变体的基础上增加了 ModelScope 模型托管与运行时下载：CPU/Ruy 变体与 CUDA 12.6 GPU 变体（同时内置 CPU/Ruy 回退）可按机器条件选择，首次启动缺模型时可自动从公开的 ModelScope 仓库 `PassByYou888/ctranslate2-lf-models` 补齐，也支持显式运行 `python download_models.py` 与 `--check` 离线校验。完整的后端矩阵、模型目录规范、下载器行为与故障排查见 [`docs/MODEL_DEPLOYMENT.md`](docs/MODEL_DEPLOYMENT.md)。

## 演示截图

![AIBASE5 显式 CPU 模式 Pascal LCL 自检台](docs/images/ct2lf_pascal_demo_cpu.png)

上图是在 AIBASE5（Tesla P40，驱动 551.78，CUDA 12.6 变体）用 `--auto --backend=cpu` 显式选择「cpu（强制 CPU）」运行 Lazarus/FPC Pascal 自检台 `_1499_CTranslate2_LCL` 的结果：`backend=cpu`、`device=cpu`、`compute_type=int8`、`cuda_device_count=0`，8 项检查全部 PASS，`service_start` 12,312 ms、英→中 406 ms、中→英 609 ms、批量 3 句 406 ms。

![AIBASE5 显式 CUDA 模式 Pascal LCL 自检台](docs/images/ct2lf_pascal_demo_gpu.png)

上图是在同一台 AIBASE5 上用 `--auto --backend=gpu` 显式选择「gpu（强制 CUDA）」运行结果：`backend=cuda`、`device=cuda:0`、`available_backends=["cpu","cuda"]`、`cuda_device_count=1`、`compute_type=int8`，8 项检查全部 PASS，`service_start` 12,109 ms、英→中 1,203 ms、中→英 407 ms、批量 3 句 407 ms。两张截图分别是强制 CPU 与强制 CUDA 的实跑结果，不使用 `auto` 回退截图。

## 快速开始

预编译二进制不放在源码树中，正式发布包（`deploy\cpu\`、`deploy\gpu\`、客户端与运行时 DLL）放在 Gitee Releases 附件；从源码构建见下文“从源码构建”。模型权重同样不入库，首次使用先准备好 Python 3.8+，然后拉取或校验模型：

```powershell
python download_models.py --check       # 离线校验 16 个模型文件，全部齐备返回 0
python download_models.py               # 默认从 ModelScope 补齐两个模型到 deploy\models
python download_models.py --source hf   # 可选：显式切回上游 hf-mirror.com
```

启动服务与运行 Pascal 自检台：

```powershell
pwsh -File scripts\start_service.ps1 -Backend auto        # auto 优先 GPU 变体，无卡自动回退 CPU
pwsh -File scripts\run_q_demo.ps1 -Backend auto -TimeoutSec 180
deploy\ct2lf_client.exe --mode info                       # 查看 backend/device/compute_type/models_ready 等
deploy\ct2lf_client.exe --mode shutdown                   # 优雅停止服务
```

服务端命令行参数：`--backend auto|cpu|gpu`（别名 `--device`，环境变量 `CT2LF_BACKEND`，默认 `auto`）、`--gpu-index 0`、`--compute-type auto`、`--endpoint ipc:ct2`、`--app CT2`、`--models <dir>`、`--auto-download` / `--no-auto-download`（默认开启，环境变量 `CT2LF_AUTO_FETCH=0` 可关）、`--model-source modelscope|hf`（环境变量 `CT2LF_MODEL_SOURCE`）、`--inter-threads 2`、`--intra-threads 4`。`--backend gpu` 在 CPU 变体或没有可用 CUDA 设备的机器上以退出码 7 结束，并在 stderr 写明原因；`--backend auto` 优先 CUDA，不可用时回退 CPU 并在 `info.backend_note` 说明。

## 服务 API

请求与响应都是 UTF-8 JSON 字节加末尾 NUL，通过 LingoFuse `LF_ReadStringBytes` / `LF_WriteStringBytes` 传输，统一信封为 `{"ok":true,"v":1,"api":"...","data":{...},"meta":{...}}` 或 `{"ok":false,"v":1,"api":"...","error":{"code":"...","message":"..."},"meta":{...}}`。App `CT2` 暴露 6 个 API：`translate`（单句，`model` 可省默认 `auto`，`options` 支持 `beam_size`、`max_decoding_length`、`repetition_penalty`）、`translate_batch`（最多 256 条，逐条自动判方向）、`list_models`、`info`（健康检查与探活，只报状态不触发下载）、`tokenize`、`shutdown`。`model="auto"` 按源文本是否含 CJK 表意文字判 `zh-en` 或 `en-zh`，`en-zh` 由服务端自动加 `>>cmn_Hans<<` 前缀；也可显式传 `en-zh`、`zh-en` 或模型目录名。错误码实际启用 `invalid_request`、`model_not_found`、`internal`。

`info` 返回 `service`、`version`、`ct2`、`backend`、`backend_variant`、`backend_requested`、`backend_note`、`device`、`device_index`、`cuda_device_count`、`available_backends`、`compute_type`、`compute_type_requested`、`endpoint`、`app`、`inter_threads`、`intra_threads`、`max_concurrent`、`models_loaded`、`models_ready`、`auto_fetch`、`auto_fetch_note`、`model_source`、`models_root`、`requests`、`errors`、`uptime_s`、`protocol`。

## 仓库结构

```text
src\ct2_lf_service.cpp              # 服务端：LF 注册、多后端、模型加载、自动补齐、JSON 信封
include\ct2lf_api.h                 # v1 原生 C API 声明
LF\                                 # LingoFuse C/C++ 运行时包装与 nlohmann/json（随仓只读依赖副本）
third_party\sentencepiece-0.2.1\    # SentencePiece 源码（构建目录不入库）
clients\pascal\                     # Pascal 客户端 5 单元 + README；legacy\ 为旧版独立客户端
demos\CTranslate2Pascal_LCL\        # Lazarus/FPC LCL 自检 demo 源码快照（编号 _1499）
scripts\download_models.py          # 模型下载器实现（ModelScope 默认 / HF 可选 / --check / 断点续传）
scripts\start_service.ps1           # 选择 cpu/gpu 变体并后台启动服务
scripts\run_q_demo.ps1              # 启动 Q 盘 Lazarus demo 并输出结果 JSON
scripts\run_pascal_demo.ps1         # 旧版 ct2lf_client 9 项回归
download_models.py                  # 根目录统一下载入口（转发到 scripts\download_models.py）
docs\MODEL_DEPLOYMENT.md            # 多后端、部署、ModelScope 与下载器手册
docs\images\                        # demo 截图（显式 CPU 与显式 CUDA 实测）
source-data\                        # 验证证据：CPU/GPU demo、显式 CPU/CUDA、Delphi 编译、模型 SHA-256 与旧版回归
LICENSES\ + THIRD_PARTY_NOTICES.md  # 第三方许可与模型归属
README.md / README_EN.md / llms.txt
CMakeLists.txt
deploy\                             # 不入库：本地构建与运行目录，含 exe、DLL、模型与日志
```

## 模型托管与下载

两个 OPUS-MT 模型托管在公开的 ModelScope 仓库 <https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models>（revision `master`），包含 `opus-mt-en-zh/` 与 `opus-mt-zh-en/` 各 8 个文件以及根目录 `SHA256SUMS.txt`、`README.md`。下载器 `scripts\download_models.py` 仅依赖 Python 3.8+ 标准库（若本机已装可选包 `certifi`，HTTPS 校验会使用其 CA 包，未安装则退回默认信任库），默认走 ModelScope，支持 `--model en-zh|zh-en|all`、`--dest`、`--source modelscope|hf`、`--check`、`--force`；缓存根可由 `CT2LF_MODELS` 覆盖，来源可由 `CT2LF_MODEL_SOURCE` 覆盖；下载使用 HTTP Range 断点续传与 `.part` 临时文件，每文件 3 次重试，完成后校验大小与内嵌 SHA-256 再改名，本地有效文件直接跳过、不访问网络。`--check` 完全离线校验 16 个文件，全部 READY 才返回 0。

服务首次启动时会检查两个默认模型目录是否各有完整的 8 个文件；缺失或不完整且自动下载开启时，会在加载模型前同步调用 `scripts\download_models.py --source <model_source> --dest <models_root> --target service`，加载完成后再对外暴露 LingoFuse 端点。可用 `--no-auto-download` 或 `CT2LF_AUTO_FETCH=0` 关闭；下载器路径可用 `CT2LF_DOWNLOAD_SCRIPT` 指定，Python 解释器可用 `CT2LF_PYTHON` 指定。模型目录里放的是自定义模型而不是这两个默认目录时，服务跳过自动补齐。`info` / 探活只报告 `models_ready`、`auto_fetch`、`model_source` 状态，不触发下载。

## Pascal 接口与 Demo

`clients\pascal\` 提供 5 个纯 Object Pascal 单元：`CTranslate2.Types.pas`（常量、模型/服务信息、翻译结果记录）、`CTranslate2.Json.pas`（UTF-8 JSON 辅助）、`CTranslate2.Protocol.pas`（信封构造与响应解析）、`CTranslate2.Client.pas`（`TCT2Client`，`Connect` 幂等、`Sync` 供 GUI 定时器、`CallRaw` 统一入口、热链路重试、进程级 LingoFuse mesh 引用计数）、`CTranslate2.Service.Manager.pas`（`TCT2ServiceConfig` 与 `TCT2ServiceManager`，按 `gpu` → `cpu` → 单 exe 查找服务、启动/探活/优雅停止）。接口不链接 CTranslate2 或 SentencePiece，只依赖 LingoFuse Pascal 绑定与运行时 DLL。详细 API 与编译参数见 [`clients/pascal/README.md`](clients/pascal/README.md)。

`demos\CTranslate2Pascal_LCL\` 是 Lazarus 4.8 + FPC 3.2.2 + LCL 可视化自检台 `_1499_CTranslate2_LCL` 的源码快照（部署副本位于 Q 盘 `Q:\CTranslate2Pascal_Demo\`）。界面提供 `auto / cpu / gpu` 后端单选与“开始自检”按钮，依次执行 `service_start`、`info_backend`、`list_models`、`translate_en_zh`、`translate_zh_en`、`tokenize`、`translate_batch`、`error_model_not_found` 8 项检查，写出 `_result.json`、`_run.log`、`_service.log` 与 `_screen.png`，`--auto` 支持无人值守。用 Lazarus `lazbuild --build-all demos\CTranslate2Pascal_LCL\_1499_CTranslate2_LCL\_1499_CTranslate2_LCL.lpi` 编译；工程相对输出到 `..\Binary`，中间文件进 `..\Temp`。

## 从源码构建

依赖 Windows x64、Visual Studio 2022（MSVC，实测 MSBuild 17.14.60）、CMake 3.20+、已构建的 CTranslate2（CPU 与 CUDA 12.6 两个构建目录）、SentencePiece 0.2.1 静态库以及 LingoFuse 运行时 DLL。`CMakeLists.txt` 用缓存变量 `CT2LF_BACKEND=cpu|gpu` 选择变体，默认 `CT2_ROOT=D:/git/CTranslate2`；可用 `-DCT2_ROOT=...`、`-DCT2_BUILD_SUBDIR=...`、`-DCT2_LIB=...`、`-DSPM_LIB=...`、`-DCUDA_BIN_DIR=...` 覆盖。SentencePiece 源码在 `third_party\sentencepiece-0.2.1\`，静态库输出到 `third_party\sentencepiece-build\src\Release\sentencepiece.lib`（该构建目录不入库）。

```powershell
# CPU 变体 -> build\Release
cmake -S . -B build -G "Visual Studio 17 2022" -A x64 -DCT2LF_BACKEND=cpu
cmake --build build --config Release

# GPU 变体 -> build-gpu\Release（CUDA_PATH 指向 CUDA 12.x）
$env:CUDA_PATH = 'C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v12.6'
cmake -S . -B build-gpu -G "Visual Studio 17 2022" -A x64 -DCT2LF_BACKEND=gpu
cmake --build build-gpu --config Release
```

构建后的 `ct2_lf_service.exe` 会由 post-build 自动在 `Release\` 旁备齐 `ctranslate2.dll`、4 个 LingoFuse 运行时 DLL，以及 GPU 变体的 `cudart64_12.dll`、`cublas64_12.dll`、`cublasLt64_12.dll`；把它们与 `deploy\models\` 按 `deploy\cpu\`、`deploy\gpu\` 布局放置即可运行。CTranslate2 上游以 `WITH_CUDA=ON`、`WITH_CUDNN=OFF`、`WITH_MKL=OFF`、`WITH_RUY=ON`、`OPENMP_RUNTIME=COMP`、`BUILD_TESTS=OFF`、`CMAKE_CUDA_ARCHITECTURES=61-real;75-real;86-real;89-real;86-virtual` 构建，提交 `767f1168`。

## 验证结果

2026-12-21 在 AIBASE4（Windows，本机无 NVIDIA 显卡）上重新编译 CPU/GPU 两个服务变体并运行 Lazarus demo：本地 `--backend=auto` 走 GPU 变体回退 CPU，8/8 PASS（`source-data\demo\_1499_CTranslate2_LCL_result.json`），译文为 `Hello, world! Welcome to CTranslate2 with LingoFuse.` → `欢迎来到CTranslate2 与林道佛斯`，`今天天气很好，我们一起去公园散步吧。` → `It's a nice day today, nice weather today. Let's go for a walk in the park and take a walk in the park.`；`service_start` 12,375 ms、英→中 406 ms、中→英 704 ms、批量 500 ms。GPU 变体无卡强制 `--backend gpu` 返回退出码 7；空目录 `--no-auto-download` 返回退出码 2 且不创建目录；空目录默认启动会从 ModelScope 自动补齐 16 个文件并通过 `--check`；截断到 5 MB 的 `.part` 文件续传后通过 `--check`；模型齐全时下载器只做本地校验跳过、不发起网络下载。备用源也实测通过：`--model en-zh --source hf --dest <临时目录>` 从 hf-mirror.com 下载 8 个文件耗时 167.8 秒，SHA-256 与内嵌清单一致，随后 `--check` 显示 en-zh READY、zh-en NOT_READY。

在 HPC888（NVIDIA GeForce GTX TITAN X 12 GB + Tesla P40 24 GB，驱动 561.17，CUDA Toolkit 12.6）上以 `--backend=gpu` 实测 GPU 变体：`ct2_lf_service.exe` 报告 `backend=cuda`、`device=cuda:0`、`cuda_device_count=1`、`available_backends=["cpu","cuda"]`、`models_loaded=2`、`models_ready=true`；`compute_type auto` 依次尝试 `int8_float16`、`float16` 被引擎以“该设备不支持高效计算”跳过，落到 `int8`；显式 `--compute-type float32` 也可用（两个模型分别 683 ms / 644 ms 加载）。同一 GPU 变体下 Pascal LCL demo `--backend=gpu --auto` 8/8 PASS（`source-data\gpu\gpu_demo_result.json`），`service_start` 8,516 ms、英→中 297 ms、中→英 203 ms、批量 3 句 203 ms，译文 `欢迎来到CTranslate2 与林多佛斯`；`--backend=auto` 在 HPC888 上自动选择 `cuda:0`。证据包括 `source-data\gpu\` 的 `gpu_probe.out`、`probe_auto.out`、`probe_float32.out`、`probe_int8_float16.err`、`probe_float16.err`、`nvidia_smi.txt`、`gpu_demo_result.json`、`gpu_demo_run.log`、`gpu_demo_service.log`、`gpu_demo_screen.png`。

2026-12-21 晚在 AIBASE5（Tesla P40 24 GB，驱动 551.78，CUDA 12.6 变体）上重新构建 Lazarus/FPC demo，并分两次显式选择后端：`--auto --backend=cpu` 选中「cpu（强制 CPU）」，8/8 PASS（`source-data\cpu_explicit\result.json`），`backend=cpu`、`device=cpu`、`compute_type=int8`、`cuda_device_count=0`，`service_start` 12,312 ms、英→中 406 ms、中→英 609 ms、批量 406 ms；`--auto --backend=gpu` 选中「gpu（强制 CUDA）」，8/8 PASS（`source-data\gpu_explicit\result.json`），`backend=cuda`、`device=cuda:0`、`compute_type=int8`、`cuda_device_count=1`、`available_backends=["cpu","cuda"]`，`service_start` 12,109 ms、英→中 1,203 ms、中→英 407 ms、批量 407 ms。两张最新截图与日志在 `source-data\cpu_explicit\`、`source-data\gpu_explicit\`。五个 Pascal 接口单元另用 RAD Studio 37.0 `dcc32.exe` / `dcc64.exe` 做 Win32 / Win64 编译兼容验证，均 exit 0（仅要求编译兼容，不提供 Delphi demo，未做 Delphi 运行验证；日志见 `source-data\delphi_compile\`）。

## 已知边界

当前只在 Windows x64 上构建和验证，Linux、macOS 与其他编译器未实测，需自行验证。Delphi 只验证了 RAD Studio 37.0 Win32 / Win64 编译兼容（`dcc32` / `dcc64` exit 0），运行期仍以 FPC 为准，未提供 Delphi demo。GPU 实测覆盖 HPC888 的 GTX TITAN X（探测与旧版 demo）和 AIBASE5 的 Tesla P40（显式 `--backend=gpu` 8/8 PASS）；CTranslate2 在 HPC888 报告 `cuda_device_count=1`（`nvidia-smi` 可见两张卡），其他显卡与多卡 `--gpu-index` 未实测。GTX TITAN X 上 `int8_float16` 与 `float16` 被 CTranslate2 判定不支持高效计算并自动降级到 `int8`；Tesla P40 上 `compute_type` 落位 `int8`，新卡的默认落位以实际日志为准。CUDA 版 CTranslate2 以 `WITH_CUDNN=OFF` 构建，未做 cuDNN 路径验证。CTranslate2 上游单元测试以 `BUILD_TESTS=OFF` 未编译未运行（计为跳过），仅验证了引擎编译与 CT2-LF 服务/客户端端到端路径。OPUS-MT 是约 1.55 亿参数级小模型，短句可能出现重复或音译，属模型行为而非接口错误。未做 1000 次长稳压测、吞吐/显存基准、HTTP 桥、MCP 工具与跨机 `tcp:` 网格。LingoFuse 源码与知识库全程只读未改。

## 许可与安全

本项目源码采用 MIT License（见 [`LICENSE`](LICENSE)）。第三方组件许可与模型归属逐项写在 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) 与 [`LICENSES/`](LICENSES/README.md)：CTranslate2 MIT、SentencePiece Apache-2.0、LingoFuse MIT、nlohmann/json MIT、OPUS-MT en-zh Apache-2.0、OPUS-MT zh-en CC-BY-4.0。模型权重只托管在公开 ModelScope 仓库，不入 Git、不进 Release 大附件；源码、文档、日志与知识库中不含账号、密码或 API Token。

## 数据源与文档

- [`docs/MODEL_DEPLOYMENT.md`](docs/MODEL_DEPLOYMENT.md)：多后端、`info` 字段、模型部署、ModelScope 与下载器、故障排查
- [`clients/pascal/README.md`](clients/pascal/README.md)：Pascal 接口单元、编译参数与方法说明
- [`demos/CTranslate2Pascal_LCL/README.md`](demos/CTranslate2Pascal_LCL/README.md)：Lazarus demo 界面、点击路径与产物
- [`source-data/`](source-data/)：构建日志、CPU/GPU demo 结果、显式 CPU/CUDA 实跑结果与 Delphi 编译日志、模型 SHA-256 与 ModelScope 清单
- ModelScope 模型仓库：<https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models>