# CT2-LF 多后端与模型部署手册（0.3.0）

本手册说明 CTranslate2-LingoFuse 翻译服务（`ct2_lf_service.exe`，下文简称 CT2-LF）的 CPU / GPU（CUDA）双变体构建、运行期后端选择、模型目录规范、ModelScope 模型托管、运行时下载脚本与部署步骤。读者对象是部署维护人员与接入开发者。

## 一、两套后端变体

CT2-LF 从 0.2.0 起把后端编译成两个可执行变体，0.3.0 起增加运行时自动补齐模型（见第四节）。两个变体暴露完全相同的 LingoFuse App（`CT2`）与 6 个 API（`translate`、`translate_batch`、`list_models`、`info`、`tokenize`、`shutdown`），调用方 Pascal / C++ 客户端代码无需区分。

### 1. CPU 变体（`deploy\cpu\`）

- CTranslate2 以 `WITH_CUDA=OFF`、`WITH_RUY=ON` 构建，`ctranslate2.dll` 仅约 3.15 MB，不依赖任何 CUDA 运行库。
- 只带 CPU / Ruy 后端，`info.available_backends` 只有 `["cpu"]`。
- 默认 `--compute-type auto` 解析链：`int8` → `float32`（AIBASE4 实测落在 `int8`）。
- 需要的文件：`ct2_lf_service.exe`、`ctranslate2.dll`、`LingoFuse64.dll`、`z_ipc_64.dll`、`mimalloc64.dll`、`mimalloc-redirect.dll`。

### 2. GPU 变体（`deploy\gpu\`）

- CTranslate2 以 `WITH_CUDA=ON`、`WITH_CUDNN=OFF`、`WITH_MKL=OFF`、`WITH_RUY=ON`、`OPENMP_RUNTIME=COMP` 构建，CUDA 工具链为 CUDA 12.6，目标架构 `61-real;75-real;86-real;89-real;86-virtual`。
- `ctranslate2.dll` 约 45.2 MB，**同时包含 CUDA 与 CPU/Ruy 两个后端**：有 NVIDIA 显卡和驱动时走 CUDA，没有时仍可以回退 CPU。
- 除 CPU 变体的 6 个文件外，还必须把 CUDA 运行库放在 exe 同目录：`cudart64_12.dll`、`cublas64_12.dll`、`cublasLt64_12.dll`。这三个 DLL 来自 `C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v12.6\bin`，随 exe 分发后目标机无需另装 CUDA Toolkit，但**需要安装版本匹配的 NVIDIA 显卡驱动**。
- 默认 `--compute-type auto` 解析链：`int8_float16` → `float16` → `int8` → `float32`（首个模型创建 `Translator` 时确定，之后全局固定）。在 HPC888 的 NVIDIA GeForce GTX TITAN X（驱动 561.17，CTranslate2 报告 1 个可用 CUDA 设备）上实测：`int8_float16` 与 `float16` 被引擎判定为“该设备不支持高效计算”而跳过，自动落到 `int8`；显式 `--compute-type float32` 也可用。在 AIBASE5 的 Tesla P40（驱动 551.78）上显式 `--backend=gpu` 实测落位 `int8`，8/8 PASS。较新的显卡（算力支持 FP16/INT8 向量指令时）会自动选到 `int8_float16` 或 `float16`，以目标机实际日志为准。
- 需要的文件：`ct2_lf_service.exe`、`ctranslate2.dll`、`cudart64_12.dll`、`cublas64_12.dll`、`cublasLt64_12.dll`、`LingoFuse64.dll`、`z_ipc_64.dll`、`mimalloc64.dll`、`mimalloc-redirect.dll`。
- `info` 的 `ct2` 字段会显示 `767f1168 (CUDA 12.6 build, CPU/Ruy fallback)`，可与 CPU 变体的 `767f1168 (local CPU/Ruy build)` 区分。

### 3. 推荐部署目录

```text
deploy\cpu\                        CPU 变体，自包含：ct2_lf_service.exe、ctranslate2.dll、LingoFuse64.dll、z_ipc_64.dll、mimalloc64.dll、mimalloc-redirect.dll
deploy\gpu\                        GPU 变体，自包含：ct2_lf_service.exe、ctranslate2.dll、cudart64_12.dll、cublas64_12.dll、cublasLt64_12.dll、LingoFuse64.dll、z_ipc_64.dll、mimalloc64.dll、mimalloc-redirect.dll（无 NVIDIA 显卡的机器可不部署此目录）
deploy\models\opus-mt-en-zh\       英→中小模型目录（首次启动由下载器补齐，不入源码仓库）
deploy\models\opus-mt-zh-en\       中→英小模型目录（首次启动由下载器补齐，不入源码仓库）
deploy\scripts\download_models.py  模型下载器（也可从仓库根 download_models.py 调用）
deploy\logs\                       start_service.ps1 写出的服务日志
deploy\ct2lf_client.exe            可选的 JSON 命令行客户端（旧版 9 项 demo 用，需同目录 4 个 LF DLL）
```

`ct2_lf_service.exe` 找不到 `--models` 时按以下顺序找模型根目录：`--models` 参数 → 环境变量 `CT2LF_MODELS` → `<exe 所在目录>\models` → `<exe 所在目录>\..\models`（`deploy\cpu|gpu` 共用 `deploy\models`）→ 开发机回退 `D:\git\CTranslate2\local_resources\models`。模型目录本身不随源码仓库分发，由 `.gitignore` 排除。

## 二、运行期选择后端

命令行参数（`--backend` 也可用环境变量 `CT2LF_BACKEND` 提供默认值）：

```text
ct2_lf_service.exe
    --backend auto|cpu|gpu      # 别名 --device，默认 auto；也可用 CT2LF_BACKEND
    --gpu-index 0               # 多卡机器选卡，默认 0
    --compute-type auto         # 默认 auto；可指定 int8 / int8_float16 / float16 / float32
    --endpoint ipc:ct2
    --app CT2
    --models <模型根目录>
    --auto-download             # 默认开启：启动时缺模型自动调用 download_models.py 补齐
    --no-auto-download          # 关闭上述自动补齐（等价 CT2LF_AUTO_FETCH=0）
    --model-source modelscope|hf  # 自动补齐来源，默认 modelscope（等价 CT2LF_MODEL_SOURCE）
    --inter-threads 2           # 每个模型的并行副本数（同时是在飞翻译上限），1..16
    --intra-threads 4           # 每个副本的计算线程数
```

`--backend` 的行为矩阵：

- `--backend cpu`：无论哪个变体，强制 CPU/Ruy。
- `--backend gpu`：必须走 CUDA。CPU 变体直接报错；GPU 变体探测 `get_device_count(CUDA)` 为 0（无卡/无驱动）时也报错。两处都以**退出码 7**（`CT2_EXIT_BACKEND_UNAVAILABLE`）结束，并在 stderr 说明是变体不对还是机器没有 CUDA 设备。
- `--backend auto`：优先 CUDA，不可用时静默回退 CPU。CPU 变体直接是 CPU；GPU 变体在无卡机器上输出 `backend=auto -> cpu[CUDA probe: CTranslate2 reports 0 CUDA devices (no NVIDIA GPU / driver)]` 后以 CPU/Ruy 运行；在有卡机器上选中 `cuda:0`，`backend_note` 为 `CUDA probe: 1 device(s) visible`。

`scripts\start_service.ps1` 已封装上述选择：`-Backend auto|cpu|gpu` 决定用哪个变体与传什么 `--backend` 值，`auto` 时优先 `deploy\gpu`（存在即用），否则用 `deploy\cpu`；还可传 `-ComputeType`、`-GpuIndex`、`-Models`、`-InterThreads`、`-IntraThreads`、`-Foreground`，后台日志写到 `deploy\logs\ct2_lf_service.<variant>.out.log/.err.log`。如启用首次启动自动下载，可在启动前设置环境变量 `CT2LF_PYTHON` 指向 Python 3 解释器。

进程退出码：`0` 正常；`1` 参数错误；`2` 模型加载/扫描失败（或关闭自动下载时无模型）；`3` LingoFuse 初始化失败；`4` 创建 App 失败；`5` 注册 API 失败；`6` `LF_PrepareDone` 失败；`7` 请求的后端不可用（仅 `--backend gpu` 会触发）。

### `info` 字段（0.3.0）

在 0.2.0 字段基础上，0.3.0 的 `info.data` 包含：

- 后端相关：`backend`（`cpu`/`cuda`）、`backend_variant`（`cpu`/`gpu`）、`backend_requested`、`backend_note`、`device`（`cpu` 或 `cuda:0`）、`device_index`、`cuda_device_count`、`available_backends`、`compute_type`、`compute_type_requested`。
- 模型与下载相关：`models_loaded`、`models_ready`（只报告当前是否已有可用模型，**不会触发下载**）、`auto_fetch`（布尔）、`auto_fetch_note`（默认/关闭来源）、`model_source`（`modelscope`/`hf`）、`models_root`。
- 基础字段：`service`、`version`（`0.3.0`）、`ct2`、`protocol`、`endpoint`、`app`、`inter_threads`、`intra_threads`、`max_concurrent`、`requests`、`errors`、`uptime_s`。

AIBASE4（无 NVIDIA 显卡）上用 GPU 变体加 `--backend auto` 的实测片段：

```json
{"backend":"cpu","backend_variant":"gpu","backend_requested":"auto",
 "backend_note":"CUDA probe: CTranslate2 reports 0 CUDA devices (no NVIDIA GPU / driver)",
 "device":"cpu","device_index":0,"cuda_device_count":0,"available_backends":["cpu"],
 "compute_type":"int8","compute_type_requested":"auto",
 "models_ready":true,"auto_fetch":true,"model_source":"modelscope","version":"0.3.0"}
```

HPC888（2 张 NVIDIA 卡，驱动 561.17）上同一 GPU 变体的实测片段：

```json
{"backend":"cuda","backend_variant":"gpu","backend_requested":"gpu",
 "backend_note":"forced by --backend gpu","device":"cuda:0","device_index":0,
 "cuda_device_count":1,"available_backends":["cpu","cuda"],
 "compute_type":"int8","compute_type_requested":"auto","version":"0.3.0"}
```

HPC888 作为 GTX TITAN X 的临时 GPU 测试机，测试包运行结束后即清理；AIBASE5（Tesla P40）用于显式 CPU 与显式 CUDA 验收。日常开发、源码与部署仍在本地开发机与共享盘工作区进行。

## 三、模型目录规范与 ModelScope 托管

### 1. 模型清单与许可

服务启动时扫描模型根目录下的每个子目录，每个子目录是一个 CTranslate2 已转换的模型，模型 id 就是目录名。默认两个 OPUS-MT 小模型：

```text
models\opus-mt-en-zh\            英→中模型目录：model.bin（约 155 MB）、config.json、shared_vocabulary.json、vocab.json、source.spm、target.spm、tokenizer_config.json、generation_config.json
models\opus-mt-zh-en\            中→英模型目录：与英→中目录同名的 8 个文件
```

`opus-mt-en-zh` 来自 `gaudi/opus-mt-en-zh-ctranslate2`（OPUS-MT 英→中，Apache-2.0）；`opus-mt-zh-en` 来自 `gaudi/opus-mt-zh-en-ctranslate2`（OPUS-MT 中→英，CC-BY-4.0）。两个模型共 16 个文件、合计 310,357,078 B（约 296 MB）；逐文件大小与 SHA-256 记录在 `source-data\model\SHA256SUMS.txt` 与 `scripts\download_models.py` 的内嵌清单中。权重不进入 Git 仓库，只托管在项目公开的 ModelScope 仓库：

- 仓库：`PassByYou888/ctranslate2-lf-models`，地址 <https://www.modelscope.cn/models/PassByYou888/ctranslate2-lf-models>
- 分支：`master`；目录：`opus-mt-en-zh/`、`opus-mt-zh-en/`、根 `SHA256SUMS.txt`、`README.md`
- 公开可匿名下载；仓库与源码中不包含任何账号、密码或 API Token。

### 2. 方向识别与可选 sidecar

- 目录名末尾若是两段 2–3 位小写字母的语言码（`opus-mt-en-zh` → `en-zh`，`m2m100_418M-fr-de` → `fr-de`），自动作为方向，别名同时包含方向码与原语言码对与目录名。
- 名称不符合该规则（如 `nllb-200-distilled-600M`）时方向为空但模型仍会被注册，可用目录名直接寻址；如需自动方向判定，在模型目录中加一个可选的 `ct2lf_model.json`：

```json
{"direction": "en-zh", "prefix": ">>cmn_Hans<<", "aliases": ["en-zh", "英文转中文"]}
```

三个字段都可省略，存在时覆盖按名称推断的结果。`prefix` 是源文本送入模型前自动加的目标语言前缀；内置规则为 `en-zh` → `>>cmn_Hans<<`，其他方向为空。`model="auto"` 时，源文本含 CJK 表意文字判 `zh-en`，否则判 `en-zh`。

### 3. 新增语言对 / 替换模型

1. 用 `ct2-transformers-converter`（或在别的机器上转换好的 CTranslate2 目录）准备模型文件，拷进 `models\<新模型目录名>\`。目录名建议以 `-<src>-<tgt>` 结尾。
2. 重启服务，用 `deploy\ct2lf_client.exe --mode list` 或 Pascal 的 `ListModels` 核对 `direction`、`loaded`、`compute_type`。
3. 不需改协议或重编服务；如模型输出前缀有特殊要求，加 `ct2lf_model.json` 的 `prefix`。

## 四、模型下载脚本与首次启动自动补齐

根目录 `download_models.py` 是统一入口，实际实现位于 `scripts\download_models.py`；仅依赖 Python 3.8+ 标准库，不需要安装 modelscope 或 huggingface 包。若本机已装可选包 `certifi`，HTTPS 校验会使用它的 CA 包（部分 Windows Python 构建访问 hf-mirror 时需要），未安装时退回 Python 默认信任库。

```powershell
python download_models.py                       # 默认从 ModelScope 补齐两个模型到 deploy\models
python download_models.py --check               # 离线校验 16 个文件齐全、大小与 SHA-256；exit 0=READY
python download_models.py --model en-zh         # 只处理一个模型组（en-zh | zh-en | all）
python download_models.py --dest D:\models      # 指定缓存根（默认 CT2LF_MODELS 环境变量，其次 <repo>\deploy\models）
python download_models.py --source hf           # 显式切回上游 hf-mirror.com（默认 modelscope）
python download_models.py --force               # 忽略本地缓存强制重下
```

下载器行为：默认来源为自有 ModelScope 仓库 `PassByYou888/ctranslate2-lf-models`（revision `master`），单文件接口为 `https://www.modelscope.cn/api/v1/models/{repo}/repo?Revision=master&FilePath={path}`；支持 HTTP Range 断点续传、`.part` 临时文件、每文件最多 3 次重试、下载完成校验大小与 SHA-256 后原子改名；本地文件已通过校验时直接 `[skip]`，不访问网络；`--check` 完全离线；来源可用 `--source` 或环境变量 `CT2LF_MODEL_SOURCE=modelscope|hf` 切换，`CT2LF_HF_ENDPOINT` 可改 HF 镜像地址。

首次启动自动补齐：`ct2_lf_service.exe` 在加载模型前检查默认两个模型是否齐全（`opus-mt-en-zh`、`opus-mt-zh-en` 各 8 个文件）；缺失或不完整且自动下载开启时，同步调用同目录/上级/仓库 `scripts\download_models.py --source <model_source> --dest <models_root> --target service`，成功后再加载模型对外服务。关闭方式：命令行 `--no-auto-download` 或环境变量 `CT2LF_AUTO_FETCH=0`（`false/off/no` 均可）；下载器定位顺序为 `CT2LF_DOWNLOAD_SCRIPT`、exe 同目录、exe 上级目录、exe 上级 `scripts\`、仓库根、仓库 `scripts\`；Python 解释器按 `CT2LF_PYTHON`、PATH 中 `python.exe`/`python3.exe`/`py.exe -3` 查找。若目录中放的是自定义模型（非两个默认 OPUS-MT 目录），自动补齐自动跳过。`info`/探活只返回 `models_ready`、`auto_fetch`、`model_source` 等状态，不触发下载。

AIBASE4 实测：空模型目录下默认启动自动下载 16 个文件后加载 2 个模型并返回 `info.models_ready=true`；加 `--no-auto-download` 时 0.5 秒内以退出码 2 结束、不创建目录并提示运行 `download_models.py`；`.part` 截断到 5 MB 后重跑可续传并通过 `--check`；两模型齐全时 `--check` 为 `READY` 且重复运行只做本地校验跳过、不发起下载。

## 五、从源码构建两个变体

依赖：Visual Studio 2022（MSVC x64，本机实测 MSBuild 17.14.60）、CMake、已构建的 CTranslate2 与 SentencePiece 静态库、LingoFuse 运行时 DLL（`X:\LingoFuse\Binary\`，只读）。CPU 变体引用 `D:\git\CTranslate2\build\Release\ctranslate2.lib`；GPU 变体引用 CUDA 构建 `D:\git\CTranslate2\build-cuda\Release\ctranslate2.lib`（若目录名不同，通过 CMake cache 变量 `CT2_ROOT`、`CT2_BUILD_SUBDIR`、`CT2_LIB`、`CUDA_BIN_DIR` 覆盖）。

```powershell
# CUDA 版 CTranslate2
cmake -S D:\git\CTranslate2 -B D:\git\CTranslate2\build-cuda -G "Visual Studio 17 2022" -A x64 `
  -DWITH_CUDA=ON -DWITH_CUDNN=OFF -DWITH_MKL=OFF -DWITH_RUY=ON -DWITH_DNNL=OFF `
  -DWITH_OPENBLAS=OFF -DWITH_ACCELERATE=OFF -DOPENMP_RUNTIME=COMP -DBUILD_TESTS=OFF `
  -DBUILD_CLI=ON "-DCMAKE_CUDA_ARCHITECTURES=61-real;75-real;86-real;89-real;86-virtual"
cmake --build D:\git\CTranslate2\build-cuda --config Release --target ctranslate2

# CT2-LF CPU 变体
cmake -S D:\git\CTranslate2-LF -B D:\git\CTranslate2-LF\build -G "Visual Studio 17 2022" -A x64 -DCT2LF_BACKEND=cpu
cmake --build D:\git\CTranslate2-LF\build --config Release

# CT2-LF GPU 变体（CUDA_PATH 指向 CUDA 12.x）
$env:CUDA_PATH = 'C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v12.6'
cmake -S D:\git\CTranslate2-LF -B D:\git\CTranslate2-LF\build-gpu -G "Visual Studio 17 2022" -A x64 -DCT2LF_BACKEND=gpu
cmake --build D:\git\CTranslate2-LF\build-gpu --config Release
```

SentencePiece 0.2.1 源码在 `third_party\sentencepiece-0.2.1\`，静态库构建目录 `third_party\sentencepiece-build\` 不入库，按需用 MSVC x64 Release 构建到该路径（或改 cache 变量 `SPM_LIB`）。`CMakeLists.txt` 的 post-build 会把对应 `ctranslate2.dll`、4 个 LingoFuse 运行时 DLL、以及 GPU 变体的 3 个 CUDA 运行时 DLL 复制到 `build[ -gpu ]\Release\`。CTranslate2 上游以 `BUILD_TESTS=OFF` 构建（单元测试未编译、未运行，计为跳过），CUDA 引擎自身编译退出码 0；CT2-LF 的验收证据见 `source-data\`。

## 六、部署到目标机

### 仅 CPU 的 Windows 机器

1. 拷贝 `deploy\cpu\` 与 `deploy\models\`（或从 Release 附件解压）到目标目录，保持 `cpu\`、`models\` 同级。
2. 运行 `pwsh -File scripts\start_service.ps1 -Backend cpu`（或直接运行 `cpu\ct2_lf_service.exe --models ..\models --backend cpu`）。
3. 验证：`ct2lf_client.exe --mode info` 应看到 `backend="cpu"`、`backend_variant="cpu"`、`compute_type="int8"`；Pascal 客户端 `Info` / `Translate` 可用。

### 带 NVIDIA 显卡的 Windows 机器

1. 安装 NVIDIA 显卡驱动（支持 CUDA 12 运行库；不需要安装 CUDA Toolkit）。
2. 拷贝 `deploy\gpu\`、`deploy\models\`（以及可选 `deploy\cpu\`）到目标目录。
3. 运行 `pwsh -File scripts\start_service.ps1 -Backend gpu`；若只想让它有卡用卡、无卡用 CPU，用 `-Backend auto`。
4. 验证：`ct2lf_client.exe --mode info` 应看到 `backend="cuda"`、`device="cuda:0"`、`cuda_device_count>=1`、`available_backends` 含 `"cuda"`；`compute_type` 按显卡能力自动落位（HPC888 的 GTX TITAN X 与 AIBASE5 的 Tesla P40 实测均落到 `int8`，新卡通常为 `int8_float16` 或 `float16`）。若返回退出码 7，日志会写明 `0 CUDA devices`（驱动/显卡问题）或提示该 exe 是 CPU 变体。
5. 多卡机器用 `-GpuIndex 1`（或 `--gpu-index 1`）指定显卡；`-ComputeType float32` 可强制不使用量化。

### 故障排查要点

- 启动即退：查看 `deploy\logs\ct2_lf_service.<variant>.err.log`（或前台运行），退出码含义见第二节。
- 提示找不到模型且自动下载关闭：运行 `python download_models.py --check` 确认缺失项，再运行 `python download_models.py` 补齐；或设置 `CT2LF_MODELS` 指向已有模型根。
- 自动下载未触发或失败：日志会写明是脚本未找到还是 Python 未找到；通过 `CT2LF_DOWNLOAD_SCRIPT`、`CT2LF_PYTHON` 指定路径，或先手动运行下载脚本。
- GPU 变体加载 `ctranslate2.dll` 失败：检查 `cudart64_12.dll`、`cublas64_12.dll`、`cublasLt64_12.dll` 是否与 exe 同目录（可用 `dumpbin /dependents ctranslate2.dll` 核对）。
- 两个变体不能同时以同一 `endpoint+app`（默认 `ipc:ct2` + `CT2`）启动，后者会启动失败或抢占；切换变体前先 `ct2lf_client.exe --mode shutdown` 或结束旧进程。

## 七、Pascal 接口与 Q 盘 demo

- 接口单元在仓库 `clients\pascal\`（5 个单元，详见该目录 `README.md`），并同步保留在 `X:\CTranslate2\`；`TCT2ServiceManager` 的 `CT2DefaultServiceConfig` 按 `gpu\ct2_lf_service.exe` → `cpu\ct2_lf_service.exe` → 单 exe 的顺序自动找变体，并把 `--backend` 传下去。
- 可视化自检 demo 源码快照在 `demos\CTranslate2Pascal_LCL\`（Lazarus + FPC LCL，编号 `_1499_CTranslate2_LCL`），可部署在 `Q:\CTranslate2Pascal_Demo\`；界面可选 `auto / cpu / gpu` 后端。演示说明见 `demos\CTranslate2Pascal_LCL\README.md`。
- 命令行运行 demo：`pwsh -File scripts\run_q_demo.ps1 -Backend auto`；`-Backend gpu` 在无卡机器上会如实展示启动失败（退出码 7 的提示）。
- 0.3.0 验证证据：AIBASE4 本地 CPU 回退 `auto` 模式 8/8 PASS（`source-data\demo\`）；HPC888 GPU 测试机 `--backend=gpu` 模式 8/8 PASS（`source-data\gpu\`，`backend=cuda`、`device=cuda:0`、`compute_type=int8`）；AIBASE5 显式 `--backend=cpu` 与显式 `--backend=gpu` 各 8/8 PASS（`source-data\cpu_explicit\`、`source-data\gpu_explicit\`）。
- Delphi 编译兼容：5 个接口单元在 RAD Studio 37.0 `dcc32.exe` / `dcc64.exe` Win32 与 Win64 编译均 exit 0；仅要求编译兼容，不提供 Delphi demo、不做 Delphi 运行验证，日志见 `source-data\delphi_compile\`。