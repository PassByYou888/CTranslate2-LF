unit CTranslate2.Types;
{ ============================================================================
  CTranslate2.Types - value types shared by every unit of X:\CTranslate2.

  The records here are what a Pascal program touches: service health
  (TCT2ServiceInfo), the model catalog (TCT2ModelInfo / TCT2ModelList), one
  translation (TCT2TranslateResult), a batch (TCT2BatchResult) and the
  SentencePiece view (TCT2TokenizeResult). Nothing here knows about LingoFuse,
  JSON or a GUI, so the unit compiles unchanged under Delphi and FPC/Lazarus.

  Text fields are TPascalString (the Z family string). For an LCL control use
  .Text (native string); for bytes on the wire or a UTF-8 file use .Bytes.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings;

const
  { Default LingoFuse address published by ct2_lf_service.exe. }
  CT2_DEFAULT_ENDPOINT = 'ipc:ct2';
  CT2_SERVICE_APP_NAME = 'CT2';
  CT2_PROTOCOL_VERSION = 1;
  CT2_SERVICE_VERSION  = '0.3.0';

  { API names (the App "CT2" registers exactly these). }
  CT2_API_TRANSLATE       = 'translate';
  CT2_API_TRANSLATE_BATCH = 'translate_batch';
  CT2_API_LIST_MODELS     = 'list_models';
  CT2_API_INFO            = 'info';
  CT2_API_TOKENIZE        = 'tokenize';
  CT2_API_SHUTDOWN        = 'shutdown';

  { --backend values understood by the service. }
  CT2_BACKEND_AUTO = 'auto';
  CT2_BACKEND_CPU  = 'cpu';
  CT2_BACKEND_GPU  = 'gpu';

  { Suggested client-side timeouts. }
  CT2_TIMEOUT_FAST_MS      = 15000;
  CT2_TIMEOUT_INFO_MS      = 10000;
  CT2_TIMEOUT_TRANSLATE_MS = 120000;
  CT2_TIMEOUT_STARTUP_MS   = 90000;

  { Exit code the service uses when --backend gpu was asked on a machine or
    build without a usable CUDA device. }
  CT2_EXIT_BACKEND_UNAVAILABLE = 7;

type
  TCT2StringArray = array of TPascalString;

  { One entry of the model catalog (list_models). Direction is "<src>-<dst>"
    (e.g. "en-zh"); empty for a model addressed only by Id or an alias. }
  TCT2ModelInfo = record
    Id: TPascalString;
    Direction: TPascalString;
    Prefix: TPascalString;
    Aliases: TCT2StringArray;
    Loaded: Boolean;
    Device: TPascalString;
    ComputeType: TPascalString;
    Path_: TPascalString;
    function Summary: TPascalString;
  end;

  TCT2ModelList = record
    Ok: Boolean;
    Models: array of TCT2ModelInfo;
    DefaultModel: TPascalString;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Count: Integer;
    { Index of the model registered under IdOrDirection (id, direction or
      alias), or -1. }
    function IndexOf(const IdOrDirection: string): Integer;
    function HasDirection(const Direction: string): Boolean;
  end;

  { Service health and backend description (info). Backend is the selected
    compute backend ("cpu" or "cuda"); BackendVariant is which exe is running
    ("cpu" or "gpu"); BackendRequested is what the launcher asked for
    ("auto" / "cpu" / "gpu"). }
  TCT2ServiceInfo = record
    Ok: Boolean;
    Service: TPascalString;
    Version: TPascalString;
    Ct2: TPascalString;
    Protocol: Integer;
    Backend: TPascalString;
    BackendVariant: TPascalString;
    BackendRequested: TPascalString;
    BackendNote: TPascalString;
    Device: TPascalString;
    DeviceIndex: Integer;
    CudaDeviceCount: Integer;
    AvailableBackends: TCT2StringArray;
    ComputeType: TPascalString;
    ComputeTypeRequested: TPascalString;
    MaxConcurrent: Integer;
    InterThreads: Integer;
    IntraThreads: Integer;
    ModelsLoaded: Integer;
    Endpoint: TPascalString;
    App: TPascalString;
    UptimeS: Double;
    Requests: Int64;
    Errors: Int64;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function HasBackend(const Name: string): Boolean;
    function UsingGPU: Boolean;
    function Summary: TPascalString;
  end;

  TCT2TranslateItem = record
    Text: TPascalString;
    Model: TPascalString;
    Direction: TPascalString;
    SourceTokens: Integer;
    TargetTokens: Integer;
    ElapsedMs: Double;
  end;

  { One translate call. Ok=False carries ErrorCode/ErrorMessage from the
    envelope instead of raising. }
  TCT2TranslateResult = record
    Ok: Boolean;
    Text: TPascalString;
    Model: TPascalString;
    Direction: TPascalString;
    SourceTokens: Integer;
    TargetTokens: Integer;
    ElapsedMs: Double;      // service-side elapsed_ms inside the result
    WallMs: Double;         // measured by the client
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Summary: TPascalString;
  end;

  TCT2BatchResult = record
    Ok: Boolean;
    Items: array of TCT2TranslateItem;
    WallMs: Double;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Count: Integer;
  end;

  TCT2TokenizeResult = record
    Ok: Boolean;
    Model: TPascalString;
    Direction: TPascalString;
    Prefix: TPascalString;
    Tokens: TCT2StringArray;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function TokenCount: Integer;
  end;

implementation

{ ---------------------------------------------------------------- records }

function TCT2ModelInfo.Summary: TPascalString;
begin
  Result := Id;
  if Direction <> '' then
    Result := Result + '  [' + Direction + ']';
  if Loaded then
    Result := Result + '  loaded=' + Device + '/' + ComputeType
  else
    Result := Result + '  not loaded';
end;

function TCT2ModelList.Count: Integer;
begin
  Result := Length(Models);
end;

function TCT2ModelList.IndexOf(const IdOrDirection: string): Integer;
var
  i, k: Integer;
begin
  Result := -1;
  for i := 0 to High(Models) do
    begin
      if (Models[i].Id = IdOrDirection) or (Models[i].Direction = IdOrDirection) then
        Exit(i);
      for k := 0 to High(Models[i].Aliases) do
        if Models[i].Aliases[k] = IdOrDirection then
          Exit(i);
    end;
end;

function TCT2ModelList.HasDirection(const Direction: string): Boolean;
begin
  Result := IndexOf(Direction) >= 0;
end;

function TCT2ServiceInfo.HasBackend(const Name: string): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(AvailableBackends) do
    if SameText(string(AvailableBackends[i]), Name) then
      Exit(True);
  Result := False;
end;

function TCT2ServiceInfo.UsingGPU: Boolean;
begin
  Result := SameText(string(Backend), 'cuda') or SameText(string(Backend), 'gpu');
end;

function TCT2ServiceInfo.Summary: TPascalString;
begin
  if not Ok then
    begin
      Result := 'INFO FAILED: ' + ErrorCode + ': ' + ErrorMessage;
      Exit;
    end;
  Result := 'CT2-LF ' + Version + '  backend=' + Backend + ' (' + BackendRequested +
    ' -> ' + Device + ')  compute=' + ComputeType + '  threads=' +
    IntToStr(InterThreads) + 'x' + IntToStr(IntraThreads) +
    '  models=' + IntToStr(ModelsLoaded);
end;

function TCT2TranslateResult.Summary: TPascalString;
begin
  if not Ok then
    begin
      Result := 'FAILED: ' + ErrorCode + ': ' + ErrorMessage;
      Exit;
    end;
  Result := '[' + Model + ' ' + Direction + '] ' + Text +
    '  (src=' + IntToStr(SourceTokens) + ' tgt=' + IntToStr(TargetTokens) +
    ' ms=' + FormatFloat('0.0', ElapsedMs) + ')';
end;

function TCT2BatchResult.Count: Integer;
begin
  Result := Length(Items);
end;

function TCT2TokenizeResult.TokenCount: Integer;
begin
  Result := Length(Tokens);
end;

end.