# CTranslate2Pascal_Demo（图形 Demo，编号 `_1499_CTranslate2_LCL`）

本目录是 CT2-LF 翻译服务 0.3.0（CTranslate2 × LingoFuse）的 **Lazarus 4.8 + FPC 3.2.2 + LCL** 可视化自检 demo。窗体用纯 LCL 控件（无 OpenGL），用来验证「选择后端变体 → 启动 `ct2_lf_service.exe` → 通过 Pascal 接口调用 `CT2` App 的翻译服务 → 8 项检查 → 写结果与截图 → 停止自己启动的服务」整链路。

- 编号：`1499`（承接上一批 demo 最大编号 1498）。
- 工程名 / exe 名：`_1499_CTranslate2_LCL`；窗体标题「CTranslate2 × LingoFuse 翻译服务自检台（LCL）」。
- Pascal 接口来源（只读参考）：`<core-lib>\CTranslate2\` 的 5 个单元 `CTranslate2.Types/Json/Protocol/Client/Service.Manager.pas`；本 demo 把它们复制到 `Common\` 以便从 `..\Common` 相对路径编译。
- 知识库：`<docs-kb>\70_L5_AI\CTranslate2-LF-Service-API.md`、`<docs-kb>\70_L5_AI\CTranslate2-LingoFuse-Integration-Plan.md`、`<docs-kb>\70_L5_AI\LingoFuse服务化范式-Laya与Sam3.md`、`<docs-kb>\WorkLog\20261221_CTranslate2_MultiBackend_PascalDemo.md`。

## 目录结构

```text
<demos>\CTranslate2Pascal_Demo\README.md                         本文件
<demos>\CTranslate2Pascal_Demo\LEDGER.md                         编号台账（1 行）
<demos>\CTranslate2Pascal_Demo\Common\                           共享单元：CTranslate2.Types/Json/Protocol/Client/Service.Manager.pas、lingofuse_import.pas、lingofuse_helper.pas、CT2Demo.Kit.pas
<demos>\CTranslate2Pascal_Demo\_1499_CTranslate2_LCL\            工程目录（4 个文件）：.lpi、.lpr、Form.pas、Form.lfm
<demos>\CTranslate2Pascal_Demo\Binary\                           运行目录：demo exe、LingoFuse64.dll、z_ipc_64.dll、mimalloc64.dll、mimalloc-redirect.dll、cpu\、gpu\、models\opus-mt-en-zh\、models\opus-mt-zh-en\ 以及运行产物
<demos>\CTranslate2Pascal_Demo\Temp\dcu\_1499_CTranslate2_LCL\   FPC 编译中间文件（dcu/o/ppu），工作结束可清空
```

补充说明：`Common\` 中的 `lingofuse_import.pas` / `lingofuse_helper.pas` 来自 `<lingofuse-root>\pascal`，仓库内 `LF\pascal\` 保留同源副本；`Binary\cpu\` 放 CPU 变体（`ct2_lf_service.exe`、`ctranslate2.dll`、4 个 LF DLL），`Binary\gpu\` 放 GPU 变体（额外带 `cudart64_12.dll`、`cublas64_12.dll`、`cublasLt64_12.dll`）；两个模型目录各约 160 MB，由下载器从 ModelScope 补齐。

`Common\` 里 5 个 `CTranslate2.*` 单元是 `<core-lib>\CTranslate2\` 的拷贝；如果更新了 核心库接口，需要把对应 `.pas` 重新复制过来再编译。

## 界面与用途（点击路径）

窗体自上而下、从左到右：

- 标题区：标题「CTranslate2 × LingoFuse 翻译服务自检台」+ 用途与点击路径说明文字（「用途：验证 CTranslate2 翻译服务（GPU/CUDA 与 CPU 多后端、6 个 LingoFuse API、Pascal 客户端）整链路是否可用。点击路径：选择下方后端 → 点【开始自检】→ 查看左侧 8 项 PASS/FAIL 检查表、右侧后端信息与译文、底部运行日志（--auto 模式自动点这一次）。」）。
- 后端选择 `gbBackend`：`rbAuto`（auto，自动：优先 GPU）、`rbCpu`（cpu，强制 CPU）、`rbGpu`（gpu，强制 CUDA）。默认 `auto`；命令行 `--backend=cpu|gpu|auto` 可预选对应单选钮。
- 按钮 `btnRun`「开始自检」：运行期间禁用并显示「自检中...」，结束后变为「重新自检」。
- 状态行 `lblStatus`：就绪 / 正在运行自检 / 自检完成 `8/8 PASS` 或失败提示。
- 左侧 `memoChecks`：8 项检查逐行 `[PASS]/[FAIL] 名称 耗时 ms 详情`，末行合计。
- 右侧 `memoOut`：服务 `info`、模型列表、两条翻译、tokenize、批量译文预览。
- 底部 `memoLog`（Consolas 12pt）：与 `<exe>_run.log` 同步的运行日志。
- 字体：正文控件 `Microsoft YaHei UI`，`Font.Height = -16`（12pt），标题 `-24`（18pt）粗体深蓝；所有控件锚点齐全，窗体 1240×860、最小 1080×720。

## 构建

工具链：Lazarus 4.8 / FPC 3.2.2（`<Lazarus>\lazbuild.exe`）。工程文件由 Pascal Make（`pmmake.pms`）生成/矫正并驱动构建，也兼容 Lazarus `lazbuild` 或 FPC 命令行直接编译。`.lpi` 已声明 `OtherUnitFiles=..\Common;..\..\..\clients\pascal\zcore;..\..\..\clients\pascal\render`、`UnitOutputDirectory=..\Temp\dcu\_1499_CTranslate2_LCL`、`TargetFilename=..\Binary\_1499_CTranslate2_LCL`，均相对路径，整个树可搬移。`Common\` 已包含 5 个接口单元与 `LF\pascal\` 的两个 LingoFuse 绑定副本；`..\..\..\clients\pascal\zcore` 是随仓 zCore 全量拷贝（含多平台 `Z.Define.inc`），`..\..\..\clients\pascal\render` 是 `Z.MemoryRaster` 渲染依赖随仓拷贝，若用 FPC 独立命令行编译，通过 `-Fu` 指向这两个目录即可，不再依赖外部 Z-core 目录。

```powershell
& '<Lazarus>\lazbuild.exe' '<demos>\CTranslate2Pascal_Demo\_1499_CTranslate2_LCL\_1499_CTranslate2_LCL.lpi' --build-all

# 仓库内源码也可直接编译（输出到 demos\CTranslate2Pascal_LCL\Binary）
& '<Lazarus>\lazbuild.exe' 'demos\CTranslate2Pascal_LCL\_1499_CTranslate2_LCL\_1499_CTranslate2_LCL.lpi' --build-all
```

源码与资源统一 UTF-8 无 BOM、CRLF（`.lfm` 必须 CRLF）。`.pas` 里 `{$R *.lfm}` 只保留在 `implementation` 段之后一处（接口段多写一处会触发 `Duplicate resource: Type = 10, Name = TCT2DEMOFORM`）。

## 运行

```powershell
# 交互：双击 exe，选后端，点【开始自检】
<demos>\CTranslate2Pascal_Demo\Binary\_1499_CTranslate2_LCL.exe
<demos>\CTranslate2Pascal_Demo\Binary\_1499_CTranslate2_LCL.exe --backend=gpu

# 无人值守：自动选后端、跑 8 项、写产物、截屏后 0.6 s 自动关闭
<demos>\CTranslate2Pascal_Demo\Binary\_1499_CTranslate2_LCL.exe --auto
<demos>\CTranslate2Pascal_Demo\Binary\_1499_CTranslate2_LCL.exe --auto --backend=cpu
<demos>\CTranslate2Pascal_Demo\Binary\_1499_CTranslate2_LCL.exe --auto --backend=gpu

# 或在仓库里用脚本启动
pwsh -File scripts\run_q_demo.ps1 -Backend auto
```

命令行参数：`--auto` 无人值守；`--backend=auto|cpu|gpu` 选后端（同时决定默认单选钮与传给服务的 `--backend`）；`--backend cpu` 两段式也接受。

服务发现（`CT2DefaultServiceConfig('', FBackend, <exe>_service.log)`）：从 exe 目录 `Binary\` 出发，`auto` 优先 `gpu\ct2_lf_service.exe` 再 `cpu\`，`cpu` 先 `cpu\`，`gpu` 先 `gpu\`；`auto`/`cpu` 找不到 `gpu\` 或 `gpu\` 变体在无卡机器上回退 CPU 由服务自己完成（`--backend auto` + CUDA 探测）。模型根取 `Binary\models`。若已有服务在 `ipc:ct2` 应答，管理器会 `Attach` 复用而不是重复启动；demo 关闭时只停止自己启动的服务（`StopService(8000)` 发 `shutdown` API 并 `WaitForExit` 轮询）。

## 8 项检查

- 1 `service_start`：断言 `EnsureRunning` 成功、服务 `CT2` 的 `info` 应答；通过示例 `started: CT2-LF 0.3.0 backend=cpu (auto -> cpu) compute=int8 threads=2x4 models=2`。
- 2 `info_backend`：断言 Protocol=1、ModelsLoaded≥1；选 `cpu` 时 Backend=`cpu`，选 `gpu` 时 `UsingGPU`；通过示例 `backend=cpu device=cpu variant=cpu requested=auto compute=int8 available=[cpu]`。
- 3 `list_models`：至少 2 个模型，含 `en-zh` 与 `zh-en` 方向且均 loaded；通过示例 `opus-mt-en-zh [en-zh] loaded=cpu/int8; opus-mt-zh-en [zh-en] loaded=cpu/int8`。
- 4 `translate_en_zh`：`Hello, world! Welcome to CTranslate2 with LingoFuse.` auto 判定方向 `en-zh` 且译文含汉字；通过示例 `欢迎来到CTranslate2 与林道佛斯`（src=17 tgt=14）。
- 5 `translate_zh_en`：`今天天气很好，我们一起去公园散步吧。` auto 判定方向 `zh-en` 且译文含拉丁词；通过示例 `It's a nice day today, ... Let's go for a walk in the park ...`（src=10 tgt=30）。
- 6 `tokenize`：`CTranslate2 runs translation models behind LingoFuse.` 指定 `en-zh`：tokens≥5、Model=`opus-mt-en-zh`、Prefix=`>>cmn_Hans<<`；通过示例 `tokens=13`。
- 7 `translate_batch`：3 条英文一次批量：3 条非空、方向均为 `en-zh`；通过示例 `items=3 wall=500 ms`。
- 8 `error_model_not_found`：负向 `model='no-such-model'` 返回 `Ok=False` 且 `ErrorCode='model_not_found'`；通过示例 `unknown model: no-such-model`。

第 1 项失败时其余项记 `skipped: prerequisite failed`（FAIL）；第 1 项成功而后续某项异常也继续逐项记录，最后统一写入结果文件与截图。注意 `--backend=gpu` 在无 NVIDIA 显卡且无 CUDA 的机器上会在第 1 项失败，`_run.log` 与 `_result.json` 会写明「exit 7 = requested backend is unavailable」；CPU 变体收到 gpu 请求同样 exit 7，提示换 GPU 变体或 `--backend auto`。

## 运行产物（exe 旁，按 `ParamStr(0)` 定位，无绝对路径）

- `_1499_CTranslate2_LCL_run.log`：运行日志（UTF-8，带毫秒时间戳），含 8 项结果、阶段日志、截图记录、停止服务结果、`=== demo closed ===`。
- `_1499_CTranslate2_LCL_result.json`：机读结果（Z.Json 写出），包含 `demo/time/backend_choice/exe/all_pass/passed/total/service{ok,service,version,ct2,backend,backend_variant,backend_requested,backend_note,device,compute_type,available_backends,cuda_device_count,models_loaded,endpoint,app}/checks.items[]{ok,name,ms,detail}/output`。
- `_1499_CTranslate2_LCL_service.log`：子进程 stdout/stderr 每行加 `[svc] ` 前缀追加写出（启动参数、后端选择、模型加载、LF 日志、错误行）。
- `_1499_CTranslate2_LCL_screen.png`：完成态窗体截图（PrintWindow `PW_RENDERFULLCONTENT`，失败回退 BitBlt；BGRA→Z.MemoryRaster RGBA；本次 1256×899）。

## 本次验收（2026-12-21，CPU 环境，Windows，无 NVIDIA 显卡）

- 构建：`lazbuild --build-all` 退出码 0（约 31 s，42 万行，43 warning / 40 hint 来自 Z-core 等依赖单元），产物 `Binary\_1499_CTranslate2_LCL.exe` 13,790,208 字节。
- 运行：`_1499_CTranslate2_LCL.exe --auto` → 约 17 s 后自动退出，退出码 0（`--auto --backend=auto`）。初测（`Binary\gpu` 尚空）管理器选 `Binary\cpu\ct2_lf_service.exe`（CPU 变体），8/8 PASS；补齐 `Binary\gpu` 后最终验收经 `scripts\run_q_demo.ps1 -Backend auto` 运行，管理器优先选中 `Binary\gpu\ct2_lf_service.exe`（GPU 变体），服务以 `--backend auto` 探测到 0 个 CUDA 设备后回退 CPU，`_result.json`：`all_pass=true`、`passed=8`、`total=8`、`backend_choice="auto"`、`exe="<demos>\CTranslate2Pascal_Demo\Binary\gpu\ct2_lf_service.exe"`、`service.backend="cpu"`、`service.backend_variant="gpu"`、`service.backend_requested="auto"`、`service.backend_note="CUDA probe: CTranslate2 reports 0 CUDA devices (no NVIDIA GPU / driver)"`、`service.compute_type="int8"`、`service.available_backends="cpu"`、`service.cuda_device_count=0`、`service.models_loaded=2`、`service.ct2="767f1168 (CUDA 12.6 build, CPU/Ruy fallback)"`。
- 日志尾：`=== summary: 8/8 PASS ===` → `result written: ..._result.json` → `screenshot: true path=printwindow size=1256x899` → `自检完成：8/8 PASS 后端=auto` → `stopping service started by this demo...` → `stop_service: service stopped running=false`（约 4.5 s）→ `=== demo closed ===`。最终验收（GPU 变体回退 CPU）产物：`_result.json` 3,644 B、`_run.log` 2,508 B、`_service.log` 4,222 B、`_screen.png` 125,870 B（1256×899）；`service_start` 9,829 ms、`info_backend` 109 ms、`list_models` 94 ms、`translate_en_zh` 500 ms、`translate_zh_en` 812 ms、`tokenize` 94 ms、`translate_batch` 406 ms、`error_model_not_found` 110 ms。
- `Binary\gpu\` 放置了 GPU 变体全部 9 个文件（含 `cudart64_12.dll`、`cublas64_12.dll`、`cublasLt64_12.dll`）；本机无卡，`auto` 时管理器优先选 GPU 变体并由服务探测 CUDA 后回退 CPU，`Binary\cpu\` 为 CPU 变体，两种变体均实测 8/8 PASS。
- 已知偏差：本会话图片上传网络故障（`imagex.bytedanceapi.com ERR_CONNECTION_RESET`），`_screen.png` 已由 PrintWindow 成功生成且尺寸 1256×899，但未能用视觉工具逐像素目检中文渲染与遮挡；如需目检可在本机直接打开该 PNG。

## 实现备忘（踩过的坑）

- `.pas` 的 `{$R *.lfm}` 只能有一处（implementation 之后）；接口段残留一份会导致 `Duplicate resource: Type = 10, Name = TCT2DEMOFORM` 链接失败。
- Z.Json 的 `TZ_JsonArray.O[i]` 是只读取已有元素，追加对象要用 `item := arr.AddObject;`，否则 `EListError: List index (0) out of bounds`。
- Z.Json 的 `TZ_JsonObject.A['name']` 会自动创建子数组；`TZ_JsonObject.ToJSONString(False)` 紧凑输出，`TZ_JsonString.Bytes` 取 UTF-8。
- `Z.ShellRunner.Running` 需由 `WaitForExit` 驱动才会更新；`TCT2ServiceManager.StopService` 已改为循环 `FRunner.WaitForExit(100)`，实测 4.5 s 内停干净（此前只 `Sleep` 会白等满 12 s 超时并误报仍在运行）。
- 关闭窗体时先释放 `TCT2Client` 再 `StopService`，避免服务还有活跃连接时发 shutdown。
- Pascal `{ ... }` 注释内不能出现 JSON 的花括号；代码注释英文，UI 文案中文；`TShellRunner.OnStdOutLine := DoRunnerLine;` 不带 `@`。
- 文本框中文经 `TPascalString.Text` 赋给 `string` 会出现 FPC UnicodeString→AnsiString 警告，但界面/日志/JSON 实测中文正常（FPC 3.2.2 默认 UTF-8 字符串页）。
- **SMB 路径启动弹安全警告**：在 PowerShell 里用 `Start-Process`（走 ShellExecute）启动 `<demos>\...exe` 会弹「打开文件 - 安全警告」并阻塞自动化直到人工点『运行』；`scripts\run_q_demo.ps1` 改用 `System.Diagnostics.ProcessStartInfo` + `UseShellExecute = \False`（CreateProcess 直启）后无人值守正常。
## 0.3.0 变更

- 服务端升级到 0.3.0：新增首次启动缺模型自动下载（`--no-auto-download` / `CT2LF_AUTO_FETCH=0` 可关）、`info` 增加 `models_ready` / `auto_fetch` / `model_source` 字段；`Binary\download_models.py` 与 `Binary\scripts\download_models.py` 为模型下载器副本，默认从 ModelScope 仓库 `PassByYou888/ctranslate2-lf-models` 补齐。
- 2026-12-21 复测：本地 CPU 回退模式 8/8 PASS；GPU 环境（CUDA） GPU 测试 `--backend=gpu` 8/8 PASS（backend=cuda, device=cuda:0, compute_type=int8）。

## 显式 CPU 与显式 CUDA 截图（2026-12-21，GPU 环境（CUDA））

- 在 GPU 环境（CUDA）重新编译并运行两次：`--auto --backend=cpu` 选中单选钮 `cpu（强制 CPU）`，`--auto --backend=gpu` 选中 `gpu（强制 CUDA）`，两次均 8/8 PASS（exit 0）。CPU：`service_start` 12,312 ms、英→中 406 ms、中→英 609 ms、batch 406 ms，`backend=cpu`/`device=cpu`/`compute_type=int8`/`cuda_device_count=0`；GPU：`service_start` 12,109 ms、英→中 1,203 ms、中→英 407 ms、batch 407 ms，`backend=cuda`/`device=cuda:0`/`compute_type=int8`/`cuda_device_count=1`/`available_backends=["cpu","cuda"]`。截图、结果与日志归档在仓库 `source-data\cpu_explicit\` 与 `source-data\gpu_explicit\`（图形 Demo 目录运行副本在 `<demos>\CTranslate2Pascal_Demo\_evidence\`）。
- 兼容性：5 个接口单元已通过 RAD Studio 37.0 `dcc32` / `dcc64` 编译（Win32 / Win64 exit 0），但本 demo 仍只有 Lazarus/FPC 版本，不提供 Delphi demo、不做 Delphi 运行验证；编译日志在 `source-data\delphi_compile\`。

## 0.3.0 开源整改补充（2026-12-21）

- 仓库已随仓内置完整 CTranslate2 4.9.4 C++ 源码（`ctranslate2\`），根 `CMakeLists.txt` 改为 CTranslate2 + SentencePiece + `ct2_lf_service` 一体构建；服务端构建说明见仓库 `docs\BUILD_CPP.md`。
- 预编译 CPU/GPU 服务端、运行库 DLL、脚本与 Pascal demo 发布到 GitHub Releases：<https://github.com/PassByYou888/CTranslate2-LF/releases/tag/v0.3.0>。模型权重仍不入库，用 `scripts\download_models.py` 下载到模型目录（Release 包解压后默认 `<包根>\models`）。
- Pascal 端由 Pascal Make（`pmmake.pms`）生成/矫正工程并驱动构建，同时兼容 Lazarus `lazbuild` / FPC 编译；LingoFuse 绑定已随仓放在 `LF\pascal\`。
