unit CTranslate2.Service.Manager;
{ ============================================================================
  CTranslate2.Service.Manager - find, start and stop ct2_lf_service.exe.

  A demo may be launched on a machine where the service is not running yet.
  The manager gives the demo a two-line ritual:

      Mgr := TCT2ServiceManager.Create(CT2DefaultServiceConfig('', 'auto'));
      try
        if not Mgr.EnsureRunning(Msg) then ShowError(Msg);
      finally
        Mgr.Free;
      end;

  Layout convention (same shape as deploy\\ on D:\git\CTranslate2-LF and the
  Q:\CTranslate2Pascal_Demo binary folder):

      <root>\\models\\                  shared model directories (model.bin ...)
      <root>\\gpu\\ct2_lf_service.exe   CUDA build (also carries CPU fallback)
      <root>\\cpu\\ct2_lf_service.exe   CPU/Ruy build
      <root>\\ct2_lf_service.exe        single-exe fallback

  The launcher resolves everything from the demo exe's own directory:

    * Backend "auto"  -> gpu variant when <dir>\\gpu exists (it probes CUDA and
                         falls back to CPU by itself), else cpu variant.
    * Backend "gpu"   -> <dir>\\gpu, else <dir>\\ct2_lf_service.exe.
    * Backend "cpu"   -> <dir>\\cpu, else <dir>\\ct2_lf_service.exe.
    * Models root     -> <dir>\\models, then <dir>\\..\\models, then
                         CT2LF_MODELS, then the development tree fallback.

  EnsureRunning first probes for a running service (short wait); when nothing
  answers it launches the chosen exe hidden with TShellRunner, streams the
  service's stdout/stderr lines into Config_.LogFile, and polls until the App
  publishes the "info" API. If the process exits early (for example exit code
  7 = GPU backend unavailable) the manager returns False and the message
  carries the exit code plus the tail of the service log.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes, SyncObjs,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  Z.ShellRunner, lingofuse_import, lingofuse_helper,
  CTranslate2.Types, CTranslate2.Json, CTranslate2.Protocol, CTranslate2.Client;

type
  TCT2ServiceConfig = record
    ExePath: string;          // service executable to launch (variant chosen by discovery)
    VariantLabel: string;     // "gpu" / "cpu" / "" label of the chosen exe
    ModelsRoot: string;       // directory containing the model folders
    Endpoint: string;         // LingoFuse endpoint, default ipc:ct2
    App: string;              // LingoFuse app name, default CT2
    Backend: string;          // auto / cpu / gpu  -> --backend
    ComputeType: string;      // auto or explicit ct2 type -> --compute-type (when not auto)
    ExtraArgs: string;        // appended verbatim
    LogFile: string;          // service stdout/stderr lines are appended here
    StartupTimeoutMs: Integer;
    SearchNote: string;       // human-readable list of where discovery looked
    function CommandLine: string;
  end;

{ Directory of the running exe (no trailing backslash). }
function CT2ExeDir: string;
{ Resolve the service exe for the given root directory and backend request. }
function CT2FindServiceExe(const RootDir, Backend: string; out VariantLabel, Note: string): string;
function CT2FindModelsRoot(const RootDir: string): string;
{ Build a ready-to-use config from the running exe's directory. BaseDir <= ''
  means the exe directory; LogFile <= '' means <BaseDir>\service.log. }
function CT2DefaultServiceConfig(const BaseDir: string = '';
  const Backend: string = CT2_BACKEND_AUTO;
  const LogFile: string = ''): TCT2ServiceConfig;

type
  TCT2ServiceManager = class(TCore_Object)
  private
    FCfg: TCT2ServiceConfig;
    FRunner: TShellRunner;
    FProbe: TCT2Client;
    FStartedByUs: Boolean;
    FLaunchCount: Integer;
    FLastMessage: TPascalString;
    FServiceExitCode: Cardinal;
    FSawExit: Boolean;
    FLogLock: TCritical;
    FTrace: TListPascalString;
    procedure DoRunnerLine(Sender: TShellRunner; const Line: TPascalString; const IsError: Boolean);
    procedure DoRunnerExit(Sender: TShellRunner; const ExitCode: Cardinal);
    procedure AppendServiceLog(const Line: TPascalString);
    function ReadServiceLogTail(MaxLines: Integer): string;
    function ProbeAlive(WaitMs: Integer; out Info: TCT2ServiceInfo): Boolean;
    function RunnerAlive: Boolean;
  public
    constructor Create(const Cfg: TCT2ServiceConfig);
    destructor Destroy; override;

    { True when the service answers info right now. }
    function IsAlive: Boolean;
    { Probe only, never launch. }
    function Attach(out Msg: TPascalString): Boolean;
    { Probe; when nothing answers launch the configured exe and wait for it. }
    function EnsureRunning(out Msg: TPascalString): Boolean;
    { Raw launch, does not wait. }
    function StartProcess: Boolean;
    { Ask the service we launched to shut down and wait for its process.
      A service that this manager did not start is left untouched. }
    function StopService(TimeoutMs: Integer = 12000): Boolean;

    procedure Trace(const S: string);

    property Config_: TCT2ServiceConfig read FCfg;
    property StartedByUs: Boolean read FStartedByUs;
    property ProcessRunning: Boolean read RunnerAlive;
    property ServiceExitCode: Cardinal read FServiceExitCode;
    property LastMessage: TPascalString read FLastMessage;
    property LaunchCount: Integer read FLaunchCount;
    property TraceLines: TListPascalString read FTrace;
  end;

implementation

{$IFDEF MSWINDOWS}
uses
  {$IFDEF FPC}Windows{$ELSE}Winapi.Windows{$ENDIF};

// Keep the child from inheriting our std handles (console pipe EOF problem,
// same guard as Laya.Service.Manager).
type
  TCT2StdHandleTriple = array[0..2] of THandle;

function StdGuardBegin: TCT2StdHandleTriple;
var
  i: Integer;
  h: THandle;
  flags: DWORD;
begin
  FillChar(Result, SizeOf(Result), 0);
  for i := 0 to 2 do
    begin
      case i of
        0: h := GetStdHandle(STD_INPUT_HANDLE);
        1: h := GetStdHandle(STD_OUTPUT_HANDLE);
      else
        h := GetStdHandle(STD_ERROR_HANDLE);
      end;
      Result[i] := h;
      if (h = 0) or (h = INVALID_HANDLE_VALUE) then
        Continue;
      flags := 0;
      if GetHandleInformation(h, flags) and ((flags and HANDLE_FLAG_INHERIT) <> 0) then
        SetHandleInformation(h, HANDLE_FLAG_INHERIT, 0);
    end;
end;

procedure StdGuardEnd(const Saved: TCT2StdHandleTriple);
var
  i: Integer;
begin
  for i := 0 to 2 do
    if (Saved[i] <> 0) and (Saved[i] <> INVALID_HANDLE_VALUE) then
      SetHandleInformation(Saved[i], HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT);
end;
{$ENDIF}

function NowMs64: UInt64;
begin
{$IFDEF MSWINDOWS}
  Result := GetTickCount64;
{$ELSE}
  Result := UInt64(Trunc(Now * 86400000));
{$ENDIF}
end;

function EnvVarValue(const Name: string): string;
{$IFDEF MSWINDOWS}
var
  buf: array[0..2047] of WideChar;
  n: DWORD;
  ws: WideString;
begin
  Result := '';
  ws := WideString(Name);
  n := GetEnvironmentVariableW(PWideChar(ws), @buf[0], Length(buf));
  if (n > 0) and (n < DWORD(Length(buf))) then
    begin
      buf[n] := #0;
      Result := UTF8Encode(WideString(@buf[0]));
    end;
end;
{$ELSE}
begin
  Result := '';
end;
{$ENDIF}
function StripTrailingSlash(const P: string): string;
begin
  Result := P;
  while (Length(Result) > 3) and ((Result[Length(Result)] = '\') or (Result[Length(Result)] = '/')) do
    SetLength(Result, Length(Result) - 1);
end;

function CT2ExeDir: string;
begin
  Result := StripTrailingSlash(ExtractFileDir(ParamStr(0)));
end;

function JoinPath(const A, B: string): string;
begin
  if A = '' then
    Result := B
  else if (A[Length(A)] = '\') or (A[Length(A)] = '/') then
    Result := A + B
  else
    Result := A + '\' + B;
end;

function CT2FindServiceExe(const RootDir, Backend: string; out VariantLabel, Note: string): string;
var
  root, req: string;
  tried: string;
  function TryPick(const RelDir, RelFile, LabelName: string): string;
  var
    p: string;
  begin
    Result := '';
    p := JoinPath(JoinPath(root, RelDir), RelFile);
    tried := tried + '  ' + p + #13#10;
    if FileExists(p) then
      begin
        VariantLabel := LabelName;
        Result := p;
      end;
  end;
begin
  root := RootDir;
  if root = '' then
    root := CT2ExeDir;
  req := LowerCase(Trim(Backend));
  VariantLabel := '';
  tried := '';
  Result := '';
  if (req = 'gpu') or (req = 'cuda') then
    begin
      Result := TryPick('gpu', 'ct2_lf_service.exe', 'gpu');
      if Result = '' then Result := TryPick('', 'ct2_lf_service.exe', 'single');
    end
  else if req = 'cpu' then
    begin
      Result := TryPick('cpu', 'ct2_lf_service.exe', 'cpu');
      if Result = '' then Result := TryPick('', 'ct2_lf_service.exe', 'single');
    end
  else
    begin
      // auto: prefer the CUDA variant (it probes CUDA and falls back to CPU),
      // then the CPU variant, then a single exe.
      Result := TryPick('gpu', 'ct2_lf_service.exe', 'gpu');
      if Result = '' then Result := TryPick('cpu', 'ct2_lf_service.exe', 'cpu');
      if Result = '' then Result := TryPick('', 'ct2_lf_service.exe', 'single');
    end;
  if Result <> '' then
    Note := 'resolved from ' + root + ':' + #13#10 + tried
  else
    Note := 'ct2_lf_service.exe not found under ' + root + '; looked for:' + #13#10 + tried;
end;

function CT2FindModelsRoot(const RootDir: string): string;
var
  root, env: string;
  cands: array[0..2] of string;
  i: Integer;
begin
  root := RootDir;
  if root = '' then
    root := CT2ExeDir;
  cands[0] := JoinPath(root, 'models');
  cands[1] := JoinPath(ExtractFileDir(root), 'models');
  env := '';
  env := EnvVarValue('CT2LF_MODELS');
  if env <> '' then
    cands[2] := env
  else
    cands[2] := '';
  for i := 0 to High(cands) do
    if (cands[i] <> '') and DirectoryExists(cands[i]) then
      Exit(cands[i]);
  // Development-tree fallback (same default as the C++ service).
  Result := 'D:\git\CTranslate2\local_resources\models';
  if DirectoryExists(Result) then
    Exit;
  Result := cands[0];
end;

function TCT2ServiceConfig.CommandLine: string;
var
  s: string;
begin
  Result := '"' + ExePath + '"';
  if Backend = '' then
    s := CT2_BACKEND_AUTO
  else
    s := Backend;
  Result := Result + ' --backend ' + s;
  if Endpoint <> '' then
    Result := Result + ' --endpoint ' + Endpoint;
  if App <> '' then
    Result := Result + ' --app ' + App;
  if ModelsRoot <> '' then
    Result := Result + ' --models "' + ModelsRoot + '"';
  if (ComputeType <> '') and (not SameText(ComputeType, 'auto')) then
    Result := Result + ' --compute-type ' + ComputeType;
  if ExtraArgs <> '' then
    Result := Result + ' ' + ExtraArgs;
end;

function CT2DefaultServiceConfig(const BaseDir, Backend, LogFile: string): TCT2ServiceConfig;
var
  root, variantLabel, note: string;
begin
  root := BaseDir;
  if root = '' then
    root := CT2ExeDir;
  Result.ExePath := CT2FindServiceExe(root, Backend, variantLabel, note);
  Result.VariantLabel := variantLabel;
  Result.SearchNote := note;
  Result.ModelsRoot := CT2FindModelsRoot(root);
  Result.Endpoint := CT2_DEFAULT_ENDPOINT;
  Result.App := CT2_SERVICE_APP_NAME;
  if Backend = '' then
    Result.Backend := CT2_BACKEND_AUTO
  else
    Result.Backend := LowerCase(Backend);
  Result.ComputeType := 'auto';
  Result.ExtraArgs := '';
  if LogFile <> '' then
    Result.LogFile := LogFile
  else
    Result.LogFile := JoinPath(root, 'ct2_lf_service.log');
  Result.StartupTimeoutMs := CT2_TIMEOUT_STARTUP_MS;
end;

{ ---------------------------------------------------------------- manager }

constructor TCT2ServiceManager.Create(const Cfg: TCT2ServiceConfig);
begin
  inherited Create;
  FCfg := Cfg;
  if FCfg.Endpoint = '' then
    FCfg.Endpoint := CT2_DEFAULT_ENDPOINT;
  if FCfg.App = '' then
    FCfg.App := CT2_SERVICE_APP_NAME;
  if FCfg.Backend = '' then
    FCfg.Backend := CT2_BACKEND_AUTO;
  if FCfg.StartupTimeoutMs <= 0 then
    FCfg.StartupTimeoutMs := CT2_TIMEOUT_STARTUP_MS;
  FProbe := TCT2Client.Create(FCfg.Endpoint, FCfg.App);
  FLogLock := TCritical.Create;
  FTrace := TListPascalString.Create;
  FStartedByUs := False;
  FLaunchCount := 0;
  FServiceExitCode := 0;
  FSawExit := False;
end;

destructor TCT2ServiceManager.Destroy;
begin
  if FStartedByUs then
    StopService(12000);
  if FProbe <> nil then
    DisposeObject(FProbe);
  if (FRunner <> nil) and (not FRunner.Running) then
    begin
      DisposeObject(FRunner);
      FRunner := nil;
    end;
  if FTrace <> nil then
    DisposeObject(FTrace);
  if FLogLock <> nil then
    DisposeObject(FLogLock);
  inherited Destroy;
end;

procedure TCT2ServiceManager.Trace(const S: string);
begin
  if FTrace <> nil then
    FTrace.Add(TPascalString(Format('%s  %s', [FormatDateTime('hh:nn:ss.zzz', Now), S])));
end;

function TCT2ServiceManager.ProbeAlive(WaitMs: Integer; out Info: TCT2ServiceInfo): Boolean;
begin
  FillChar(Info, SizeOf(Info), 0);
  Result := False;
  if FProbe = nil then
    Exit;
  if not FProbe.ServicePresent(WaitMs) then
    Exit;
  Info := FProbe.Info(CT2_TIMEOUT_INFO_MS);
  Result := Info.Ok;
end;

function TCT2ServiceManager.IsAlive: Boolean;
var
  info: TCT2ServiceInfo;
begin
  Result := ProbeAlive(400, info);
end;

function TCT2ServiceManager.Attach(out Msg: TPascalString): Boolean;
var
  info: TCT2ServiceInfo;
begin
  Result := ProbeAlive(1200, info);
  if Result then
    Msg := 'attached to running service: ' + info.Summary
  else
    Msg := 'no service answered at ' + FCfg.Endpoint + ' (App ' + FCfg.App + ')';
  FLastMessage := Msg;
end;

function TCT2ServiceManager.RunnerAlive: Boolean;
begin
  Result := (FRunner <> nil) and FRunner.Running;
end;

procedure TCT2ServiceManager.AppendServiceLog(const Line: TPascalString);
var
  fs: TFileStream;
  bytes: TBytes;
  s: TPascalString;
begin
  if (FCfg.LogFile = '') or (Line = '') then
    Exit;
  s := TPascalString('[svc] ') + Line + #13#10;
  bytes := s.Bytes;
  if Length(bytes) = 0 then
    Exit;
  FLogLock.Acquire;
  try
    try
      if FileExists(FCfg.LogFile) then
        fs := TFileStream.Create(FCfg.LogFile, fmOpenReadWrite or fmShareDenyNone)
      else
        fs := TFileStream.Create(FCfg.LogFile, fmCreate or fmShareDenyNone);
      try
        fs.Seek(0, soEnd);
        fs.WriteBuffer(bytes[0], Length(bytes));
      finally
        fs.Free;
      end;
    except
    end;
  finally
    FLogLock.Release;
  end;
end;

procedure TCT2ServiceManager.DoRunnerLine(Sender: TShellRunner; const Line: TPascalString;
  const IsError: Boolean);
begin
  AppendServiceLog(Line);
end;

procedure TCT2ServiceManager.DoRunnerExit(Sender: TShellRunner; const ExitCode: Cardinal);
begin
  FServiceExitCode := ExitCode;
  FSawExit := True;
  Trace('service process exited, code=' + IntToStr(ExitCode));
end;

function TCT2ServiceManager.ReadServiceLogTail(MaxLines: Integer): string;
var
  sl: TStringList;
  i, start: Integer;
begin
  Result := '';
  if (FCfg.LogFile = '') or (not FileExists(FCfg.LogFile)) then
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(FCfg.LogFile);
    except
      Exit;
    end;
    start := sl.Count - MaxLines;
    if start < 0 then
      start := 0;
    for i := start to sl.Count - 1 do
      Result := Result + #13#10 + '    ' + sl[i];
  finally
    sl.Free;
  end;
end;

function TCT2ServiceManager.StartProcess: Boolean;
var
  cmd, workDir: string;
{$IFDEF MSWINDOWS}
  guard: TCT2StdHandleTriple;
{$ENDIF}
begin
  Result := False;
  cmd := FCfg.CommandLine;
  workDir := ExtractFileDir(FCfg.ExePath);
  if FRunner <> nil then
    begin
      if not FRunner.Running then
        DisposeObject(FRunner);
      FRunner := nil;
    end;
  FSawExit := False;
  FServiceExitCode := 0;
  try
    FRunner := TShellRunner.Create(cmd, workDir);
    FRunner.HideWindow := True;
    FRunner.AutoShowStdOut := False;
    FRunner.AutoShowStdErr := False;
    FRunner.OnStdOutLine := DoRunnerLine;
    FRunner.OnStdErrLine := DoRunnerLine;
    FRunner.OnExit := DoRunnerExit;
{$IFDEF MSWINDOWS}
    guard := StdGuardBegin;
    try
      if not FRunner.Start then
        begin
          FLastMessage := 'cannot start: ' + cmd + ' (work dir ' + workDir + ') [' +
            FRunner.LastError + ']';
          Trace(FLastMessage);
          Exit(False);
        end;
    finally
      StdGuardEnd(guard);
    end;
{$ELSE}
    if not FRunner.Start then
      begin
        FLastMessage := 'cannot start: ' + cmd + ' (work dir ' + workDir + ') [' +
          FRunner.LastError + ']';
        Exit(False);
      end;
{$ENDIF}
  except
    on E: Exception do
      begin
        FLastMessage := 'cannot start: ' + cmd + ' [' + E.Message + ']';
        Trace(FLastMessage);
        Exit(False);
      end;
  end;
  Inc(FLaunchCount);
  FStartedByUs := True;
  FLastMessage := 'launched: ' + cmd;
  Trace('launched: ' + cmd);
  Result := True;
end;

function TCT2ServiceManager.EnsureRunning(out Msg: TPascalString): Boolean;
var
  info: TCT2ServiceInfo;
  t0: UInt64;
  tail: string;
begin
  Result := False;
  // 1. Something already answers? Attach instead of launching a duplicate.
  if ProbeAlive(1500, info) then
    begin
      Msg := 'already running: ' + info.Summary;
      FLastMessage := Msg;
      Trace(Msg);
      Exit(True);
    end;

  // 2. Validate the configured paths with an explanation a user can act on.
  if (FCfg.ExePath = '') or (not FileExists(FCfg.ExePath)) then
    begin
      Msg := 'service executable not configured/found.' + #13#10 + FCfg.SearchNote;
      FLastMessage := Msg;
      Trace('ensure failed: exe not found');
      Exit(False);
    end;
  if (FCfg.ModelsRoot = '') or (not DirectoryExists(FCfg.ModelsRoot)) then
    begin
      Msg := 'models root not found: ' + FCfg.ModelsRoot +
        #13#10 + '  put opus-mt-en-zh / opus-mt-zh-en under <root>\models or set CT2LF_MODELS';
      FLastMessage := Msg;
      Trace('ensure failed: models root missing');
      Exit(False);
    end;

  // 3. Launch and wait until the App publishes the info API.
  if not StartProcess then
    begin
      Msg := FLastMessage;
      Exit(False);
    end;
  t0 := NowMs64;
  repeat
    if FProbe <> nil then
      FProbe.Sync;
    if (FProbe <> nil) and LF.CheckApi(FCfg.App, CT2_API_INFO) then
      begin
        if ProbeAlive(1200, info) then
          begin
            Msg := 'started: ' + info.Summary;
            FLastMessage := Msg;
            Trace(Msg);
            Exit(True);
          end;
      end;
    if FSawExit or (not RunnerAlive) then
      begin
        tail := ReadServiceLogTail(10);
        Msg := 'service exited before becoming ready (exit code ' +
          IntToStr(FServiceExitCode) + ')' + ' - see ' + FCfg.LogFile;
        if FServiceExitCode = CT2_EXIT_BACKEND_UNAVAILABLE then
          Msg := Msg + #13#10 + '  exit 7 = requested backend is unavailable on this machine/build';
        if tail <> '' then
          Msg := Msg + #13#10 + '  last service log lines:' + tail;
        FLastMessage := Msg;
        Trace('ensure failed: process exited');
        FStartedByUs := False;
        Exit(False);
      end;
    Sleep(100);
  until (NowMs64 - t0) >= UInt64(FCfg.StartupTimeoutMs);

  Msg := 'service did not become ready within ' + IntToStr(FCfg.StartupTimeoutMs) +
    ' ms - see ' + FCfg.LogFile;
  FLastMessage := Msg;
  Trace('ensure failed: timeout');
  if FRunner <> nil then
    try
      FRunner.Terminate;
    except
    end;
  FStartedByUs := False;
  Result := False;
end;

function TCT2ServiceManager.StopService(TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
  asked: Boolean;
begin
  if not FStartedByUs then
    begin
      FLastMessage := 'service was not started by this manager; left running';
      Result := True;
      Exit;
    end;
  asked := False;
  if (FProbe <> nil) and CT2MeshPrepared then
    begin
      asked := FProbe.Shutdown;
      Trace('shutdown asked=' + BoolToStr(asked, True));
    end;
  t0 := NowMs64;
  repeat
    if not RunnerAlive then
      begin
        FStartedByUs := False;
        FLastMessage := 'service stopped';
        Trace(FLastMessage);
        Exit(True);
      end;
    // WaitForExit polls the child handle and flips Running; plain Sleep never
    // notices the exit, which used to make StopService wait the full timeout.
    if FRunner <> nil then
      FRunner.WaitForExit(100)
    else
      Sleep(100);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
  // Still alive: fall back to terminating the process we launched.
  if FRunner <> nil then
    try
      FRunner.Terminate;
      FRunner.WaitForExit(500);
    except
    end;
  if not RunnerAlive then
    begin
      FStartedByUs := False;
      FLastMessage := 'service stopped (terminated after timeout)';
      Trace(FLastMessage);
      Exit(True);
    end;
  FLastMessage := 'service still running after ' + IntToStr(TimeoutMs) + ' ms';
  Trace(FLastMessage);
  Result := False;
end;

end.