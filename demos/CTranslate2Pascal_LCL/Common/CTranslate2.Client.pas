unit CTranslate2.Client;
{ ============================================================================
  CTranslate2.Client - the Pascal side of the CT2-LF translation service.

  One TCT2Client object owns a reference to the process-wide LingoFuse client
  connection and turns JSON calls into typed records:

      Client := TCT2Client.Create(CT2_DEFAULT_ENDPOINT, CT2_SERVICE_APP_NAME);
      try
        if Client.Connect then
          R := Client.Translate('Hello, world!');
      finally
        Client.Free;
      end;

  THREADING CONTRACT - read this before using the object from a GUI:
  * LingoFuse advances its network state on the thread that called
    PrepareDone. A GUI program pumps with Client.Sync from a timer (every
    20-50 ms). Calls block the calling thread, so a demo issues them from a
    worker thread and updates the UI when the result lands.
  * Connect / CallRaw / Sync are serialised by an internal critical section.
  * LingoFuse can be prepared only once per process. The mesh state is shared
    and reference counted: the last Disconnect tears it down. A service
    manager and a form client can therefore coexist in one process.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes, SyncObjs,
  {$IFDEF MSWINDOWS}
  {$IFDEF FPC}Windows{$ELSE}Winapi.Windows{$ENDIF},
  {$ENDIF}
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  lingofuse_import, lingofuse_helper,
  CTranslate2.Types, CTranslate2.Json, CTranslate2.Protocol;

type
  TCT2Client = class(TCore_Object)
  private
    FEndpoint: string;
    FServiceApp: string;
    FLock: TCritical;
    FConnected: Boolean;
    FPreparedAttempt: Boolean;
    FQuiet: Boolean;
    FWarm: Boolean;
    FSeq: Integer;
    FLastError: TPascalString;
    FLastRaw: TPascalString;
    FCallCount: Integer;
    FTimeoutCount: Integer;
    function NextSeq: Integer;
    function CallBytes(const Api: string; const ReqBytes: TBytes; TimeoutMs: uint64): TPascalString;
  public
    constructor Create(const Endpoint: string = CT2_DEFAULT_ENDPOINT;
      const ServiceApp: string = CT2_SERVICE_APP_NAME);
    destructor Destroy; override;

    { Prepare the process-wide LingoFuse client. Idempotent.
      SettleMs > 0 pumps the async link for that long before returning; GUI
      callers should pass 0 and pump with Sync instead. }
    function Connect(SettleMs: Integer = 0): Boolean;
    { Pump the LingoFuse network (call from a GUI timer). }
    procedure Sync;
    { Release this client's hold on the mesh; the last one tears it down. }
    procedure Disconnect;
    { Wait until the service publishes the ApiName on this App. }
    function WaitForApi(const ApiName: string; TimeoutMs: Integer = 15000): Boolean;
    { Cheap liveness check: is the service App publishing 'info'? }
    function ServicePresent(TimeoutMs: Integer = 800): Boolean;
    { info with an empty body; True when the service answered ok. }
    function Ping(TimeoutMs: uint64 = CT2_TIMEOUT_INFO_MS): Boolean;

    { Raw JSON round trips. Return the UTF-8 response text ('' on transport
      failure, with LastError set). None of these raise. }
    function CallRaw(const Api: string; Request: TZ_JsonObject;
      TimeoutMs: uint64 = CT2_TIMEOUT_TRANSLATE_MS): TPascalString;
    function CallRawText(const Api: string; const RequestJson: TPascalString;
      TimeoutMs: uint64 = CT2_TIMEOUT_TRANSLATE_MS): TPascalString;

    { Typed wrappers (protocol v1). }
    function Translate(const Text: TPascalString; const Model: string = 'auto';
      const Options: TZ_JsonObject = nil;
      TimeoutMs: uint64 = CT2_TIMEOUT_TRANSLATE_MS): TCT2TranslateResult; overload;
    function TranslateText(const Text: string; const Model: string = 'auto'):
      TCT2TranslateResult;
    function TranslateBatch(Texts: TStrings; const Model: string = 'auto';
      const Options: TZ_JsonObject = nil;
      TimeoutMs: uint64 = CT2_TIMEOUT_TRANSLATE_MS): TCT2BatchResult; overload;
    function TranslateBatchA(const Texts: array of TPascalString; const Model: string = 'auto';
      const Options: TZ_JsonObject = nil;
      TimeoutMs: uint64 = CT2_TIMEOUT_TRANSLATE_MS): TCT2BatchResult; overload;
    function ListModels(TimeoutMs: uint64 = CT2_TIMEOUT_INFO_MS): TCT2ModelList;
    function Info(TimeoutMs: uint64 = CT2_TIMEOUT_INFO_MS): TCT2ServiceInfo;
    function Tokenize(const Text: TPascalString; const Model: string = 'auto';
      TimeoutMs: uint64 = CT2_TIMEOUT_FAST_MS): TCT2TokenizeResult;
    function Shutdown: Boolean;

    property Connected: Boolean read FConnected;
    property Endpoint: string read FEndpoint;
    property ServiceApp: string read FServiceApp;
    property LastError: TPascalString read FLastError;
    property LastRaw: TPascalString read FLastRaw;
    property CallCount: Integer read FCallCount;
    property TimeoutCount: Integer read FTimeoutCount;
  end;

  { Compatibility alias with the original standalone client name. }
  TCT2LFClient = TCT2Client;

var
  { Process-wide mesh state (shared by every TCT2Client in this process). }
  CT2MeshPrepared: Boolean = False;
  CT2MeshRefCount: Integer = 0;

implementation

const
  CT2_CONNECT_WAIT_MS = 5000;
  { With Wait_Connection_ReadyOk off the link settles asynchronously; the
    first call right after PrepareDone can miss the service. These retries
    (each pumping LF.Sync) cover that window. }
  CT2_WARM_RETRIES = 24;
  CT2_WARM_RETRY_DELAY_MS = 250;

function NowMs64: UInt64;
begin
{$IFDEF MSWINDOWS}
  Result := GetTickCount64;
{$ELSE}
  Result := UInt64(Trunc(Now * 86400000));
{$ENDIF}
end;

constructor TCT2Client.Create(const Endpoint, ServiceApp: string);
begin
  inherited Create;
  FEndpoint := Endpoint;
  FServiceApp := ServiceApp;
  FLock := TCritical.Create;
  FConnected := False;
  FPreparedAttempt := False;
  FQuiet := True;
  FWarm := True;
  FSeq := 0;
  FCallCount := 0;
  FTimeoutCount := 0;
end;

destructor TCT2Client.Destroy;
begin
  if FConnected or FPreparedAttempt then
    Disconnect;
  DisposeObject(FLock);
  inherited Destroy;
end;

function TCT2Client.NextSeq: Integer;
begin
  Inc(FSeq);
  Result := FSeq;
end;

function TCT2Client.Connect(SettleMs: Integer): Boolean;
var
  t0: UInt64;
begin
  FLock.Acquire;
  try
    if FConnected then
      Exit(True);
    if CT2MeshPrepared then
      begin
        Inc(CT2MeshRefCount);
        FConnected := True;
        FWarm := False;
        Exit(True);
      end;

    // Quiet keeps the LF banner off the console; Wait_Connection_ReadyOk off
    // makes PrepareDone return at once instead of blocking for seconds.
    LF.Set_Opt_Quiet(FQuiet);
    LF.Set_Opt_Wait_Connection_ReadyOk(False);
    LF.Set_Opt_Wait_Connection_Timeout(CT2_CONNECT_WAIT_MS);
    LF.ResetPrepare;
    FPreparedAttempt := True;
    if LF.PrepareClient(FEndpoint, nil) < 0 then
      begin
        FLastError := 'LF_PrepareClient rejected the address: ' + FEndpoint;
        FPreparedAttempt := False;
        Exit(False);
      end;
    if not LF.PrepareDone then
      begin
        FLastError := 'LF_PrepareDone failed (service not running?): ' + FEndpoint;
        try
          LF.ExitMainThread;
        except
        end;
        try
          LF.Shutdown;
        except
        end;
        FPreparedAttempt := False;
        Exit(False);
      end;
    CT2MeshPrepared := True;
    CT2MeshRefCount := 1;
    if SettleMs > 0 then
      begin
        t0 := NowMs64;
        while (NowMs64 - t0) < UInt64(SettleMs) do
          begin
            LF.Sync;
            Sleep(20);
          end;
      end;
    FConnected := True;
    FWarm := True;
    FLastError := '';
    Result := True;
  finally
    FLock.Release;
  end;
end;

procedure TCT2Client.Sync;
begin
  if FConnected then
    LF.Sync;
end;

procedure TCT2Client.Disconnect;
begin
  FLock.Acquire;
  try
    if FConnected or FPreparedAttempt then
      begin
        if CT2MeshRefCount > 1 then
          Dec(CT2MeshRefCount)
        else
          begin
            try
              LF.ExitMainThread;
              LF.Shutdown;
            except
            end;
            CT2MeshPrepared := False;
            CT2MeshRefCount := 0;
          end;
        FConnected := False;
        FPreparedAttempt := False;
        FWarm := True;
      end;
  finally
    FLock.Release;
  end;
end;

function TCT2Client.WaitForApi(const ApiName: string; TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
begin
  Result := False;
  if not Connect then
    Exit;
  t0 := NowMs64;
  repeat
    LF.Sync;
    if LF.CheckApi(FServiceApp, ApiName) then
      Exit(True);
    Sleep(50);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
end;

function TCT2Client.ServicePresent(TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
begin
  Result := False;
  if not Connect then
    Exit;
  t0 := NowMs64;
  repeat
    LF.Sync;
    if LF.CheckApi(FServiceApp, CT2_API_INFO) then
      Exit(True);
    Sleep(40);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
end;

function TCT2Client.Ping(TimeoutMs: uint64): Boolean;
var
  r: TCT2ServiceInfo;
begin
  r := Info(TimeoutMs);
  Result := r.Ok;
end;

function TCT2Client.CallBytes(const Api: string; const ReqBytes: TBytes;
  TimeoutMs: uint64): TPascalString;
var
  hnd, res: LF.TDataHandle;
  resBytes: TBytes;
  attempt, attempts: Integer;
  isLeaving, gotIt: Boolean;
begin
  Result := '';
  if not Connect then
    Exit;

  isLeaving := SameText(Api, CT2_API_SHUTDOWN);
  FLock.Acquire;
  try
    Inc(FCallCount);
    if FWarm and (not isLeaving) then
      attempts := CT2_WARM_RETRIES
    else
      attempts := 1;
    gotIt := False;
    for attempt := 1 to attempts do
      begin
        if FWarm then
          LF.Sync;
        hnd := LF.TDataHandle.Create(Api);
        try
          hnd.WriteStringBytes(ReqBytes);
          res := LF.CallApp(FServiceApp, hnd, TimeoutMs);
          try
            if (res <> nil) and (res.Handle <> nil) then
              begin
                resBytes := res.ReadStringBytes();
                // Empty body means the async link is still settling (or the
                // service vanished); treat it as a miss, never as an answer.
                if Length(resBytes) > 0 then
                  begin
                    Result.Bytes := resBytes;
                    FLastRaw := Result;
                    FLastError := '';
                    gotIt := True;
                  end;
              end;
          finally
            if res <> nil then
              res.Free;
          end;
        finally
          hnd.Free;
        end;
        if gotIt then
          begin
            FWarm := False;
            Break;
          end;
        if attempt < attempts then
          Sleep(CT2_WARM_RETRY_DELAY_MS);
      end;
    if not gotIt then
      begin
        Inc(FTimeoutCount);
        FLastError := 'call timed out or service vanished: ' + Api;
      end;
  finally
    FLock.Release;
  end;
end;

function TCT2Client.CallRawText(const Api: string; const RequestJson: TPascalString;
  TimeoutMs: uint64): TPascalString;
begin
  Result := CallBytes(Api, RequestJson.Bytes, TimeoutMs);
end;

function TCT2Client.CallRaw(const Api: string; Request: TZ_JsonObject;
  TimeoutMs: uint64): TPascalString;
begin
  Result := CallBytes(Api, CT2JsonBytes(Request), TimeoutMs);
end;

function TCT2Client.Translate(const Text: TPascalString; const Model: string;
  const Options: TZ_JsonObject; TimeoutMs: uint64): TCT2TranslateResult;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
  t0: UInt64;
  wall: Double;
begin
  t0 := NowMs64;
  req := CT2BuildTranslateRequest(Text, Model, Options, NextSeq);
  try
    raw := CallRaw(CT2_API_TRANSLATE, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  wall := Double(NowMs64 - t0);
  root := CT2ParseText(raw);
  try
    Result := CT2ParseTranslate(root, wall, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCT2Client.TranslateText(const Text: string; const Model: string): TCT2TranslateResult;
var
  p: TPascalString;
begin
  p := TPascalString(Text);
  Result := Translate(p, Model);
end;

function TCT2Client.TranslateBatch(Texts: TStrings; const Model: string;
  const Options: TZ_JsonObject; TimeoutMs: uint64): TCT2BatchResult;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
  t0: UInt64;
  wall: Double;
begin
  t0 := NowMs64;
  req := CT2BuildBatchRequest(Texts, Model, Options, NextSeq);
  try
    raw := CallRaw(CT2_API_TRANSLATE_BATCH, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  wall := Double(NowMs64 - t0);
  root := CT2ParseText(raw);
  try
    Result := CT2ParseBatch(root, wall, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCT2Client.TranslateBatchA(const Texts: array of TPascalString;
  const Model: string; const Options: TZ_JsonObject; TimeoutMs: uint64): TCT2BatchResult;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
  t0: UInt64;
  wall: Double;
begin
  t0 := NowMs64;
  req := CT2BuildBatchRequestA(Texts, Model, Options, NextSeq);
  try
    raw := CallRaw(CT2_API_TRANSLATE_BATCH, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  wall := Double(NowMs64 - t0);
  root := CT2ParseText(raw);
  try
    Result := CT2ParseBatch(root, wall, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCT2Client.ListModels(TimeoutMs: uint64): TCT2ModelList;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  req := CT2NewObject;
  try
    raw := CallRaw(CT2_API_LIST_MODELS, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  root := CT2ParseText(raw);
  try
    Result := CT2ParseModelList(root, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCT2Client.Info(TimeoutMs: uint64): TCT2ServiceInfo;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  req := CT2NewObject;
  try
    raw := CallRaw(CT2_API_INFO, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  root := CT2ParseText(raw);
  try
    Result := CT2ParseInfo(root, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCT2Client.Tokenize(const Text: TPascalString; const Model: string;
  TimeoutMs: uint64): TCT2TokenizeResult;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  req := CT2BuildTokenizeRequest(Text, Model, NextSeq);
  try
    raw := CallRaw(CT2_API_TOKENIZE, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  root := CT2ParseText(raw);
  try
    Result := CT2ParseTokenize(root, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCT2Client.Shutdown: Boolean;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  req := CT2NewObject;
  try
    raw := CallRaw(CT2_API_SHUTDOWN, req, 5000);
  finally
    DisposeObject(req);
  end;
  root := CT2ParseText(raw);
  try
    Result := CT2EnvelopeOk(root);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

end.