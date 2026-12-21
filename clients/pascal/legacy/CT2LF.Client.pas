unit CT2LF.Client;
{ ============================================================================
  CT2LF.Client - Pascal side of the CT2-LF translation service (LingoFuse).

  The client only moves UTF-8 JSON. CTranslate2, SentencePiece and the model
  files all live inside ct2_lf_service.exe; this unit needs nothing but the
  LingoFuse runtime (LingoFuse64.dll next to the exe or on PATH).

      var C: TCT2LFClient;
      C := TCT2LFClient.Create('ipc:ct2', 'CT2');
      try
        if C.Connect then
          WriteLn(C.Translate('Hello, world!'));
      finally
        C.Free;
      end;

  Threading contract (same as the official Pascal bindings):
  * LingoFuse advances its network state on the thread that called
    PrepareDone; a GUI program pumps with Sync from a timer (20-50 ms).
  * LingoFuse can only be prepared once per process: the prepared flag is
    process-wide.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}{$H+}
  {$CODEPAGE UTF8}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes, SyncObjs,
{$IFDEF MSWINDOWS}
  Windows,
{$ENDIF}
  lingofuse_import, lingofuse_helper;

type
  TCT2LFClient = class
  private
    FEndpoint: string;
    FServiceApp: string;
    FLock: TCritical;
    FConnected: Boolean;
    FPreparedAttempt: Boolean;
    FWarm: Boolean;
    FLastError: UTF8String;
    FCallCount: Integer;
  public
    constructor Create(const Endpoint: string = 'ipc:ct2'; const ServiceApp: string = 'CT2');
    destructor Destroy; override;

    { Prepare the process-wide LingoFuse client.  Idempotent. }
    function Connect(SettleMs: Integer = 0): Boolean;
    { Pump the LingoFuse network (call from a GUI timer). }
    procedure Sync;
    { Tear the mesh down (also pumps ExitMainThread + Shutdown). }
    procedure Disconnect;
    { Wait until the service publishes the requested API (pumps LF.Sync). }
    function WaitForApi(const ApiName: string; TimeoutMs: Integer = 15000): Boolean;

    { One raw JSON round trip. Returns the UTF-8 JSON response ('' on failure). }
    function CallRaw(const ApiName: string; const RequestJson: UTF8String;
      TimeoutMs: uint64 = 120000): UTF8String;

    { Convenience wrappers building the request envelopes. }
    function Translate(const Text: UTF8String; const Model: string = 'auto'): UTF8String;
    function TranslateBatch(const Texts: array of UTF8String; const Model: string = 'auto'): UTF8String;
    function ListModels: UTF8String;
    function Info: UTF8String;
    function Tokenize(const Text: UTF8String; const Model: string = 'auto'): UTF8String;
    function Shutdown: UTF8String;

    property Connected: Boolean read FConnected;
    property LastError: UTF8String read FLastError;
    property CallCount: Integer read FCallCount;
  end;

{ Escape a UTF-8 string into a JSON string literal body (no surrounding quotes). }
function JsonEscape(const S: UTF8String): UTF8String;
{ Read a whole file as raw bytes turned into a UTF-8 string. }
function ReadFileUtf8(const FileName: string): UTF8String;

var
  CT2LFMeshPrepared: Boolean = False;

implementation

const
  CT2LF_CONNECT_WAIT_MS = 5000;
  CT2LF_WARM_RETRIES = 24;
  CT2LF_WARM_RETRY_DELAY_MS = 250;

function TickMs: QWord;
begin
{$IFDEF MSWINDOWS}
  Result := GetTickCount64;
{$ELSE}
  Result := QWord(Trunc(Now * 86400000));
{$ENDIF}
end;

function JsonEscape(const S: UTF8String): UTF8String;
var
  i: Integer;
  c: Byte;
begin
  Result := '';
  for i := 1 to Length(S) do
    begin
      c := Ord(S[i]);
      case c of
        Ord('"'): Result := Result + '\"';
        Ord('\'): Result := Result + '\\';
        8: Result := Result + '\b';
        9: Result := Result + '\t';
        10: Result := Result + '\n';
        12: Result := Result + '\f';
        13: Result := Result + '\r';
        0..7, 11, 14..31:
          Result := Result + '\u00' + IntToHex(c, 2);
      else
        Result := Result + S[i];
      end;
    end;
end;

function ReadFileUtf8(const FileName: string): UTF8String;
var
  fs: TFileStream;
  n: Int64;
begin
  Result := '';
  fs := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    n := fs.Size;
    if n > 0 then
      begin
        SetLength(Result, n);
        fs.ReadBuffer(Result[1], n);
      end;
  finally
    fs.Free;
  end;
end;

function Utf8ToBytes(const S: UTF8String): TBytes;
begin
  SetLength(Result, Length(S));
  if Length(S) > 0 then
    Move(S[1], Result[0], Length(S));
end;

function BytesToUtf8(const B: TBytes): UTF8String;
begin
  SetLength(Result, Length(B));
  if Length(B) > 0 then
    Move(B[0], Result[1], Length(B));
end;

constructor TCT2LFClient.Create(const Endpoint, ServiceApp: string);
begin
  inherited Create;
  FEndpoint := Endpoint;
  FServiceApp := ServiceApp;
  FLock := TCritical.Create;
  FConnected := False;
  FPreparedAttempt := False;
  FWarm := True;
  FCallCount := 0;
end;

destructor TCT2LFClient.Destroy;
begin
  if FConnected or FPreparedAttempt then
    Disconnect;
  FLock.Free;
  inherited Destroy;
end;

function TCT2LFClient.Connect(SettleMs: Integer): Boolean;
var
  t0: QWord;
begin
  FLock.Acquire;
  try
    if FConnected then
      Exit(True);
    if CT2LFMeshPrepared then
      begin
        FConnected := True;
        Exit(True);
      end;

    LF.Set_Opt_Quiet(True);
    LF.Set_Opt_Wait_Connection_ReadyOk(False);
    LF.Set_Opt_Wait_Connection_Timeout(CT2LF_CONNECT_WAIT_MS);
    LF.ResetPrepare;
    FPreparedAttempt := True;
    if LF.PrepareClient(FEndpoint, nil) < 0 then
      begin
        FLastError := 'LF_PrepareClient rejected the address: ' + UTF8String(FEndpoint);
        Exit(False);
      end;
    if not LF.PrepareDone then
      begin
        FLastError := 'LF_PrepareDone failed: ' + UTF8String(FEndpoint);
        try LF.ExitMainThread; except end;
        try LF.Shutdown; except end;
        FPreparedAttempt := False;
        Exit(False);
      end;
    CT2LFMeshPrepared := True;
    if SettleMs > 0 then
      begin
        t0 := TickMs;
        while (TickMs - t0) < QWord(SettleMs) do
          begin
            LF.Sync;
            Sleep(20);
          end;
      end;
    FConnected := True;
    FLastError := '';
    Result := True;
  finally
    FLock.Release;
  end;
end;

procedure TCT2LFClient.Sync;
begin
  if FConnected then
    LF.Sync;
end;

procedure TCT2LFClient.Disconnect;
begin
  FLock.Acquire;
  try
    if FConnected or FPreparedAttempt then
      begin
        try
          LF.ExitMainThread;
          LF.Shutdown;
        except
        end;
        CT2LFMeshPrepared := False;
        FConnected := False;
        FPreparedAttempt := False;
        FWarm := True;
      end;
  finally
    FLock.Release;
  end;
end;

function TCT2LFClient.WaitForApi(const ApiName: string; TimeoutMs: Integer): Boolean;
var
  t0: QWord;
begin
  Result := False;
  if not Connect then Exit;
  t0 := TickMs;
  repeat
    LF.Sync;
    if LF.CheckApi(FServiceApp, ApiName) then
      Exit(True);
    Sleep(50);
  until (TickMs - t0) >= QWord(TimeoutMs);
end;

function TCT2LFClient.CallRaw(const ApiName: string; const RequestJson: UTF8String;
  TimeoutMs: uint64): UTF8String;
var
  hnd, res: LF.TDataHandle;
  resBytes: TBytes;
  attempt, attempts: Integer;
  isLeaving, gotIt: Boolean;
begin
  Result := '';
  if not Connect then Exit;

  isLeaving := (ApiName = 'shutdown');
  FLock.Acquire;
  try
    Inc(FCallCount);
    if FWarm and (not isLeaving) then
      attempts := CT2LF_WARM_RETRIES
    else
      attempts := 1;
    gotIt := False;
    for attempt := 1 to attempts do
      begin
        if FWarm then
          LF.Sync;
        hnd := LF.TDataHandle.Create(ApiName);
        try
          hnd.WriteStringBytes(Utf8ToBytes(RequestJson));
          res := LF.CallApp(FServiceApp, hnd, TimeoutMs);
          try
            if (res <> nil) and (res.Handle <> nil) then
              begin
                resBytes := res.ReadStringBytes();
                if Length(resBytes) > 0 then
                  begin
                    Result := BytesToUtf8(resBytes);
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
          Sleep(CT2LF_WARM_RETRY_DELAY_MS);
      end;
    if not gotIt then
      FLastError := 'call timed out or service vanished: ' + UTF8String(ApiName);
  finally
    FLock.Release;
  end;
end;

function TCT2LFClient.Translate(const Text: UTF8String; const Model: string): UTF8String;
var
  req: UTF8String;
begin
  req := '{"v":1,"data":{"text":"' + JsonEscape(Text) + '","model":"' + JsonEscape(UTF8String(Model)) + '"}}';
  Result := CallRaw('translate', req);
end;

function TCT2LFClient.TranslateBatch(const Texts: array of UTF8String; const Model: string): UTF8String;
var
  req: UTF8String;
  i: Integer;
begin
  req := '{"texts":[';
  for i := 0 to High(Texts) do
    begin
      if i > 0 then req := req + ',';
      req := req + '"' + JsonEscape(Texts[i]) + '"';
    end;
  req := req + '],"model":"' + JsonEscape(UTF8String(Model)) + '"}';
  Result := CallRaw('translate_batch', '{"data":' + req + '}');
end;

function TCT2LFClient.ListModels: UTF8String;
begin
  Result := CallRaw('list_models', '{}');
end;

function TCT2LFClient.Info: UTF8String;
begin
  Result := CallRaw('info', '{}');
end;

function TCT2LFClient.Tokenize(const Text: UTF8String; const Model: string): UTF8String;
var
  req: UTF8String;
begin
  req := '{"text":"' + JsonEscape(Text) + '","model":"' + JsonEscape(UTF8String(Model)) + '"}';
  Result := CallRaw('tokenize', req);
end;

function TCT2LFClient.Shutdown: UTF8String;
begin
  Result := CallRaw('shutdown', '{}');
end;

end.