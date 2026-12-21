# CTranslate2 Pascal 接口（CTranslate2-LingoFuse 客户端单元）

本目录是 CT2-LF 翻译服务（`ct2_lf_service.exe`，LingoFuse App `CT2`，endpoint `ipc:ct2`）的 Pascal 接口产物，版本对应服务 0.3.0（多后端：CPU / CUDA 变体可选）。任意 Lazarus/FPC 或 Delphi 程序引用这 5 个单元与 `X:\LingoFuse\pascal\` 下的两个 LingoFuse 绑定单元即可调用翻译服务，不需要链接 `ctranslate2.dll`、SentencePiece 或模型文件。

## 文件

- `CTranslate2.Types.pas`：常量、记录与结果类型。
  - 常量：`CT2_DEFAULT_ENDPOINT='ipc:ct2'`、`CT2_SERVICE_APP_NAME='CT2'`、`CT2_PROTOCOL_VERSION=1`、`CT2_SERVICE_VERSION='0.3.0'`；6 个 API 名 `CT2_API_TRANSLATE` / `CT2_API_TRANSLATE_BATCH` / `CT2_API_LIST_MODELS` / `CT2_API_INFO` / `CT2_API_TOKENIZE` / `CT2_API_SHUTDOWN`；后端选择 `CT2_BACKEND_AUTO='auto'` / `CT2_BACKEND_CPU='cpu'` / `CT2_BACKEND_GPU='gpu'`；超时 `CT2_TIMEOUT_FAST_MS=15000`、`CT2_TIMEOUT_INFO_MS=10000`、`CT2_TIMEOUT_TRANSLATE_MS=120000`、`CT2_TIMEOUT_STARTUP_MS=90000`；退出码 `CT2_EXIT_BACKEND_UNAVAILABLE=7`。
  - `TCT2ModelInfo` / `TCT2ModelList`（`Count`、`IndexOf`、`HasDirection`）；`TCT2ServiceInfo`（`Service/Version/Ct2/Backend/BackendVariant/BackendRequested/BackendNote/Device/DeviceIndex/CudaDeviceCount/AvailableBackends/ComputeType/ComputeTypeRequested/Endpoint/App/InterThreads/IntraThreads/ModelsLoaded/Requests/Errors/UptimeS/Protocol`，方法 `HasBackend`、`UsingGPU`、`Summary`，其中 `Backend` 为 `cpu`/`cuda`，`AvailableBackends: TCT2StringArray`）；`TCT2TranslateResult`（`Ok/Text/Model/Direction/SourceTokens/TargetTokens/ElapsedMs/WallMs/ErrorCode/ErrorMessage/RawJSON/Summary`）；`TCT2BatchResult`；`TCT2TokenizeResult`。
- `CTranslate2.Json.pas`：基于 `Z.Json` 的 UTF-8 JSON 辅助：`CT2ParseBytes` / `CT2ParseText` / `CT2JsonBytes` / `CT2GetS` / `CT2GetF` / `CT2GetI` / `CT2GetI64` / `CT2GetB` / `CT2Obj` / `CT2Arr` / `CT2StrList` / `CT2GetStrArray` / `CT2NewObject` / `CT2SetS` / `CT2SetI` / `CT2SetB`。
- `CTranslate2.Protocol.pas`：协议 v1 信封与请求/响应转换：`CT2WrapRequest`、`CT2BuildTranslateRequest`、`CT2BuildBatchRequest`（`TStrings` 与 `array of TPascalString` 两种）、`CT2BuildTokenizeRequest`、`CT2CopyOptions`、`CT2EnvelopeOk`、`CT2ReadError`、`CT2ErrorFromRaw`、`CT2ParseTranslate` / `CT2ParseBatch` / `CT2ParseInfo` / `CT2ParseModelList` / `CT2ParseTokenize`。
- `CTranslate2.Client.pas`：`TCT2Client = class(TCore_Object)`（别名 `TCT2LFClient = TCT2Client`）。
- `CTranslate2.Service.Manager.pas`：`TCT2ServiceConfig` 与 `TCT2ServiceManager`，负责发现变体 exe、找模型、启动/探活/停止自己启动的服务。

## 编译（FPC 3.2.2）

`C:\zcorelib` 是 `\\hpc888\CoreLibrary`（`X:\`）的符号链接；`X:\LingoFuse\pascal` 提供 `lingofuse_import.pas` 与 `lingofuse_helper.pas`。FPC 的 `fpc.cfg` 末尾只配置了 Z-core 根目录，没有 CTranslate2 子目录，因此编译时用 `-Fu` 显式加入，或像 Q 盘 demo 一样把 5 个单元与两个 LF 单元复制进工程 `Common\`。

```powershell
& 'C:\lazarus\fpc\3.2.2\bin\x86_64-win64\fpc.exe' -Mdelphi -O2 `
  -Fu'C:\zcorelib' -Fu'C:\zcorelib\CTranslate2' -Fu'X:\LingoFuse\pascal' `
  -FU D:\Tmp\ct2x -o D:\Tmp\ct2x\my_app.exe my_app.lpr
```

Lazarus 工程（`.lpi`）在 `OtherUnitFiles` 写 `..\Common`，并保证 exe 同目录或上一级目录放有 `LingoFuse64.dll`、`z_ipc_64.dll`、`mimalloc64.dll`、`mimalloc-redirect.dll`。运行期依赖 `Z.Core`、`Z.PascalStrings`、`Z.Json`、`Z.ShellRunner` 等 Z-core 单元，单元注释统一英文、UI 中文。

## 编译兼容（Delphi）

这 5 个单元除 FPC 外也做过 Delphi 编译兼容验证（只要求能编译，不提供 Delphi demo，运行期仍以 FPC 为主）：

- 编译器：RAD Studio 37.0 `dcc32.exe` / `dcc64.exe`（Delphi for Win32 / Win64）。
- 测试程序 `CT2DelphiCompileTest.dpr` 同时 uses `CTranslate2.Types/Json/Protocol/Client/Service.Manager` 五个单元；`Path` 加 `X:\`、`X:\LingoFuse\pascal`、`X:\CTranslate2`，Win32 与 Win64 编译均 exit 0，生成的 exe 运行输出 `0.3.0 ipc:ct2 auto`。
- 兼容性修正：`CTranslate2.Client.pas` 与 `CTranslate2.Service.Manager.pas` 中的 `QWord` 全部改为 `UInt64`；`CTranslate2.Client.pas` 在 `MSWINDOWS` 下补 `Windows`（FPC）/`Winapi.Windows`（Delphi）单元以解析 `GetTickCount64`，FPC 同时重新编译 demo 验证通过。
- 编译日志与测试程序：`Q:\CTranslate2Pascal_Demo\_evidence\delphi_compile\`（仓库归档在 `source-data\delphi_compile\`）。已有 Delphi 工程直接把这 5 个 `.pas` 加入搜索路径即可编译，不需链接 `ctranslate2.dll`、SentencePiece 或模型权重。

## 客户端用法（TCT2Client）

```pascal
uses CTranslate2.Types, CTranslate2.Client;
var
  C: TCT2Client; R: TCT2TranslateResult; Info: TCT2ServiceInfo; Models: TCT2ModelList;
begin
  C := TCT2Client.Create('ipc:ct2', 'CT2');     // 也可用 CT2_DEFAULT_ENDPOINT / CT2_SERVICE_APP_NAME
  try
    if C.Connect(200) and C.WaitForApi(CT2_API_INFO, 8000) then
    begin
      Info := C.Info;
      WriteLn(Info.Summary);                       // backend=cpu device=cpu variant=gpu requested=auto ...
      Models := C.ListModels;
      R := C.Translate('Hello, world!', 'auto', nil, CT2_TIMEOUT_TRANSLATE_MS);
      if R.Ok then
        WriteLn(R.Text.Text)                       // 中文译文（UTF-8）
      else
        WriteLn(R.ErrorCode, ': ', R.ErrorMessage);
    end;
  finally
    C.Free;
  end;
end;
```

主要方法：

- 生命周期：`Connect(SettleMs=0)`、`Sync`（GUI 定时器 20–50 ms 调用以泵 LingoFuse 网络）、`Disconnect`、`WaitForApi(ApiName, TimeoutMs)`、`ServicePresent(TimeoutMs)`、`Ping`。
- 通用调用：`CallRaw(Api, Request: TZ_JsonObject, TimeoutMs)`、`CallRawText(Api, RequestJson, TimeoutMs)`；返回原始 JSON 文本，错误信封也原样返回并填充 `LastError` / `LastRaw`。
- 业务便捷：`Translate(Text, Model='auto', Options=nil, TimeoutMs)`、`TranslateText(Text, Model)`、`TranslateBatch(TStrings, Model, ...)`、`TranslateBatchA(array of TPascalString, ...)`、`ListModels`、`Info`、`Tokenize(Text, Model, ...)`、`Shutdown`。
- 属性：`Connected`、`Endpoint`、`ServiceApp`、`LastError`、`LastRaw`、`CallCount`、`TimeoutCount`。

实现要点：进程级 LingoFuse mesh 只 `LF_PrepareDone` 一次，用引用计数（`CT2MeshRefCount`）支持同一进程多个客户端/管理器共存，最后一个 `Disconnect` 才 `LF.ExitMainThread; LF.Shutdown`；`TCT2Client` 内用 `TCritical` 串行化调用，构造后首次 `CallBytes` 若响应为空会按 24×250 ms 预热重试。JSON 入参/出参全部 UTF-8 字节 + 末尾 NUL（`LF.WriteStringBytes` / `LF.ReadStringBytes`）。

## 服务管理器用法（TCT2ServiceManager）

让调用方程序自带/自启翻译服务时使用：

```pascal
uses CTranslate2.Types, CTranslate2.Service.Manager, CTranslate2.Client;
var
  Cfg: TCT2ServiceConfig; Mgr: TCT2ServiceManager; C: TCT2Client; Msg: TPascalString;
begin
  Cfg := CT2DefaultServiceConfig('', CT2_BACKEND_AUTO, 'my_demo_service.log');
  // Cfg.Backend: auto / cpu / gpu；Cfg.ComputeType 默认 auto；Cfg.ExtraArgs 追加原样参数
  Mgr := TCT2ServiceManager.Create(Cfg);
  try
    if not Mgr.EnsureRunning(Msg) then
    begin
      WriteLn('service failed: ', Msg.Text);
      Halt(1);
    end;
    C := TCT2Client.Create(Cfg.Endpoint, Cfg.App);
    try
      if C.Connect(200) then
      begin
        // ... 调用 Info / Translate ...
      end;
    finally
      C.Free;
    end;
  finally
    Mgr.Free;   // 进程退出前若 StartedByUs，可在应用关闭时先调用 Mgr.StopService
  end;
end;
```

- `TCT2ServiceConfig` 字段：`ExePath`、`VariantLabel`（`gpu`/`cpu`）、`ModelsRoot`、`Endpoint`、`App`、`Backend`、`ComputeType`、`ExtraArgs`、`LogFile`、`StartupTimeoutMs`、`SearchNote`；方法 `CommandLine` 生成最终命令行。
- 辅助函数：`CT2ExeDir`、`CT2FindServiceExe(RootDir, Backend, out VariantLabel, Note)`、`CT2FindModelsRoot(RootDir)`、`CT2DefaultServiceConfig(BaseDir='', Backend='auto', LogFile='')`。
- 发现规则：从 exe 所在目录出发，`Backend='auto'` 优先 `gpu\ct2_lf_service.exe` → `cpu\ct2_lf_service.exe` → 单 exe；`cpu` 先 `cpu\` 后单 exe；`gpu` 先 `gpu\` 后单 exe。模型根依次找 `<dir>\models` → `<dir>\..\models` → 环境变量 `CT2LF_MODELS` → 开发机回退 `D:\git\CTranslate2\local_resources\models`。
- 启动：用 `TShellRunner`（隐藏窗口、不显示 stdout/stderr）运行 `CommandLine`；子进程每行 stdout/stderr 加 `[svc] ` 前缀追加写 `Config_.LogFile`；每 100 ms 探活 `LF.CheckApi(App, 'info')` 直到就绪或 `StartupTimeoutMs`。进程提前退出时 `EnsureRunning` 返回失败，`LastMessage` 带退出码（`7` 会说明请求的后端不可用）和日志末 10 行。
- 停止：`StopService(TimeoutMs)` 只停止自己启动的服务——先发 `shutdown` API，再循环 `FRunner.WaitForExit(100)` 轮询子进程句柄（`TShellRunner.Running` 只有 `WaitForExit` 才会更新，不能只 `Sleep`），超时后 `Terminate` 兜底；不是自己启动的服务保留运行并返回 True（`Attach` 可附着到已在运行的服务）。
- 属性：`Config_`、`StartedByUs`、`ProcessRunning`、`ServiceExitCode`、`LastMessage`、`LaunchCount`、`TraceLines`。

## 服务端后端选择回顾

`Cfg.Backend` 原样传给 `ct2_lf_service.exe --backend`：`cpu` 强制 CPU/Ruy；`gpu` 强制 CUDA（CPU 变体或机器无 CUDA 设备时以退出码 7 退出）；`auto` 优先 CUDA、不可用自动回退 CPU（`Info.UsingGPU` 为假、`Info.BackendNote` 给出原因）。`Info.AvailableBackends` 列出服务当前可用的后端，`Info.BackendVariant` 表明 exe 是 `cpu` 还是 `gpu` 变体。GPU 变体需要同目录的 `ctranslate2.dll` + `cudart64_12.dll` + `cublas64_12.dll` + `cublasLt64_12.dll`，详见 `D:\git\CTranslate2-LF\docs\MODEL_DEPLOYMENT.md`。

## 配套 demo 与知识库

- Lazarus + FPC 可视化 demo：`Q:\CTranslate2Pascal_Demo\_1499_CTranslate2_LCL\`（exe 输出 `Q:\CTranslate2Pascal_Demo\Binary\_1499_CTranslate2_LCL.exe`，界面可选 auto/cpu/gpu 后端，8 项自检，`--auto` 无人值守）。说明见 `Q:\CTranslate2Pascal_Demo\README.md`。
- 旧版独立客户端（本目录之前的位置）：`D:\git\CTranslate2-LF\clients\pascal\CT2LF.Client.pas`，仅用于 `ct2lf_client.lpr` 回归，未同步 0.2.0+ `info` 新字段。
- 知识库：`X:\Z-KB\70_L5_AI\CTranslate2-LF-Service-API.md`、`X:\Z-KB\70_L5_AI\CTranslate2-LingoFuse-Integration-Plan.md`、`X:\Z-KB\70_L5_AI\LingoFuse服务化范式-Laya与Sam3.md`、`X:\Z-KB\WorkLog\`。
## 0.3.0 增补

- 服务端升级到 0.3.0（`CT2_SERVICE_VERSION='0.3.0'`）；`info` 新增 `models_ready`、`auto_fetch`、`auto_fetch_note`、`model_source`、`models_root` 字段（当前 `TCT2ServiceInfo` 尚未解析这些新增字段，不影响既有 6 个 API 调用）。
- 首次启动缺模型时服务端可自动从 ModelScope 仓库 `PassByYou888/ctranslate2-lf-models` 补齐；`download_models.py --check` 离线校验。合并后的开源仓库位于 `D:\git\CTranslate2-LF`，Pascal 单元副本在 `clients\pascal\`，demo 源码副本在 `demos\CTranslate2Pascal_LCL\`。
