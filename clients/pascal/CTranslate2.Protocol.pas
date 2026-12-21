unit CTranslate2.Protocol;
{ ============================================================================
  CTranslate2.Protocol - request builders and response parsers for the CT2-LF
  v1 JSON envelope (ct2_lf_service.exe, App "CT2", protocol v1).

  Envelope (JSON objects, shown here without braces):
      success  ok=true, v=1, api, data, meta
      failure  ok=false, v=1, api, error.code, error.message, meta

  Parsers never raise: a malformed payload fills Ok=False with
  ErrorCode/ErrorMessage so a demo can always show what went wrong.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  CTranslate2.Types, CTranslate2.Json;

(* Wrap a params object into the v/seq/data envelope. Params is cloned. *)
function CT2WrapRequest(const Params: TZ_JsonObject; Seq: Integer = 0): TZ_JsonObject;

function CT2BuildTranslateRequest(const Text: TPascalString; const Model: string = 'auto';
  const Options: TZ_JsonObject = nil; Seq: Integer = 0): TZ_JsonObject;
function CT2BuildBatchRequest(Texts: TStrings; const Model: string = 'auto';
  const Options: TZ_JsonObject = nil; Seq: Integer = 0): TZ_JsonObject;
function CT2BuildBatchRequestA(const Texts: array of TPascalString; const Model: string = 'auto';
  const Options: TZ_JsonObject = nil; Seq: Integer = 0): TZ_JsonObject;
function CT2BuildTokenizeRequest(const Text: TPascalString; const Model: string = 'auto';
  Seq: Integer = 0): TZ_JsonObject;

{ Copy an options object (beam_size / max_decoding_length / repetition_penalty). }
procedure CT2CopyOptions(Dst, Options: TZ_JsonObject);

{ Envelope helpers. }
function CT2EnvelopeOk(root: TZ_JsonObject): Boolean;
procedure CT2ReadError(root: TZ_JsonObject; out Code, Msg: TPascalString);
procedure CT2ErrorFromRaw(const Raw: TPascalString; out Code, Msg: TPascalString);

{ Parsers. WallMs is measured by the client and only stored for status lines. }
function CT2ParseTranslate(root: TZ_JsonObject; WallMs: Double;
  const Raw: TPascalString): TCT2TranslateResult;
function CT2ParseBatch(root: TZ_JsonObject; WallMs: Double;
  const Raw: TPascalString): TCT2BatchResult;
function CT2ParseInfo(root: TZ_JsonObject; const Raw: TPascalString): TCT2ServiceInfo;
function CT2ParseModelList(root: TZ_JsonObject; const Raw: TPascalString): TCT2ModelList;
function CT2ParseTokenize(root: TZ_JsonObject; const Raw: TPascalString): TCT2TokenizeResult;

implementation

{ ---------------------------------------------------------------- builders }

function CT2WrapRequest(const Params: TZ_JsonObject; Seq: Integer): TZ_JsonObject;
var
  inner: TZ_JsonString;
  dataObj: TZ_JsonObject;
begin
  Result := TZ_JsonObject.Create;
  Result.I['v'] := CT2_PROTOCOL_VERSION;
  Result.I['seq'] := Seq;
  if Params = nil then
    Exit;
  // Clone through compact JSON: children are never shared between roots.
  inner := Params.ToJSONString(False);
  dataObj := Result.O['data'];
  dataObj.ParseText(inner, True);
end;

procedure CT2CopyOptions(Dst, Options: TZ_JsonObject);
var
  inner: TZ_JsonString;
  optObj: TZ_JsonObject;
begin
  if (Dst = nil) or (Options = nil) then
    Exit;
  inner := Options.ToJSONString(False);
  optObj := Dst.O['options'];
  optObj.ParseText(inner, True);
end;

function CT2BuildTranslateRequest(const Text: TPascalString; const Model: string;
  const Options: TZ_JsonObject; Seq: Integer): TZ_JsonObject;
var
  params: TZ_JsonObject;
begin
  params := TZ_JsonObject.Create;
  try
    CT2SetS(params, 'text', Text);
    CT2SetS(params, 'model', Model);
    CT2CopyOptions(params, Options);
    Result := CT2WrapRequest(params, Seq);
  finally
    DisposeObject(params);
  end;
end;

function CT2BuildBatchRequest(Texts: TStrings; const Model: string;
  const Options: TZ_JsonObject; Seq: Integer): TZ_JsonObject;
var
  params: TZ_JsonObject;
  arr: TZ_JsonArray;
  i: Integer;
begin
  params := TZ_JsonObject.Create;
  try
    arr := params.A['texts'];
    if Texts <> nil then
      for i := 0 to Texts.Count - 1 do
        arr.S[i] := Texts[i];
    CT2SetS(params, 'model', Model);
    CT2CopyOptions(params, Options);
    Result := CT2WrapRequest(params, Seq);
  finally
    DisposeObject(params);
  end;
end;

function CT2BuildBatchRequestA(const Texts: array of TPascalString; const Model: string;
  const Options: TZ_JsonObject; Seq: Integer): TZ_JsonObject;
var
  params: TZ_JsonObject;
  arr: TZ_JsonArray;
  i: Integer;
begin
  params := TZ_JsonObject.Create;
  try
    arr := params.A['texts'];
    for i := 0 to High(Texts) do
      arr.S[i] := Texts[i].Text;
    CT2SetS(params, 'model', Model);
    CT2CopyOptions(params, Options);
    Result := CT2WrapRequest(params, Seq);
  finally
    DisposeObject(params);
  end;
end;

function CT2BuildTokenizeRequest(const Text: TPascalString; const Model: string;
  Seq: Integer): TZ_JsonObject;
var
  params: TZ_JsonObject;
begin
  params := TZ_JsonObject.Create;
  try
    CT2SetS(params, 'text', Text);
    CT2SetS(params, 'model', Model);
    Result := CT2WrapRequest(params, Seq);
  finally
    DisposeObject(params);
  end;
end;

{ ---------------------------------------------------------------- envelope }

function CT2EnvelopeOk(root: TZ_JsonObject): Boolean;
begin
  Result := (root <> nil) and CT2GetB(root, 'ok', False);
end;

procedure CT2ReadError(root: TZ_JsonObject; out Code, Msg: TPascalString);
var
  errObj: TZ_JsonObject;
begin
  Code := 'protocol_error';
  Msg := 'service returned ok=false without an error object';
  if root = nil then
    begin
      Code := 'transport_error';
      Msg := 'empty or unparseable response';
      Exit;
    end;
  errObj := CT2Obj(root, 'error');
  if errObj <> nil then
    begin
      Code := CT2GetS(errObj, 'code', 'unknown_error');
      Msg := CT2GetS(errObj, 'message', '');
    end;
end;

procedure CT2ErrorFromRaw(const Raw: TPascalString; out Code, Msg: TPascalString);
var
  root: TZ_JsonObject;
begin
  Code := 'transport_error';
  Msg := 'empty response (service not running or call timed out)';
  if Raw = '' then
    Exit;
  root := CT2ParseText(Raw);
  if root = nil then
    begin
      Code := 'protocol_error';
      Msg := 'response is not JSON';
      Exit;
    end;
  try
    CT2ReadError(root, Code, Msg);
  finally
    DisposeObject(root);
  end;
end;

{ ---------------------------------------------------------------- parsers }

function CT2ParseTranslate(root: TZ_JsonObject; WallMs: Double;
  const Raw: TPascalString): TCT2TranslateResult;
var
  data: TZ_JsonObject;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  Result.WallMs := WallMs;
  if root = nil then
    begin
      Result.ErrorCode := 'transport_error';
      Result.ErrorMessage := 'empty or unparseable response';
      Exit;
    end;
  if not CT2EnvelopeOk(root) then
    begin
      CT2ReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := CT2Obj(root, 'data');
  if data = nil then
    begin
      Result.ErrorCode := 'protocol_error';
      Result.ErrorMessage := 'response has no data object';
      Exit;
    end;
  Result.Ok := True;
  Result.Text := CT2GetS(data, 'text');
  Result.Model := CT2GetS(data, 'model');
  Result.Direction := CT2GetS(data, 'direction');
  Result.SourceTokens := CT2GetI(data, 'source_tokens', 0);
  Result.TargetTokens := CT2GetI(data, 'target_tokens', 0);
  Result.ElapsedMs := CT2GetF(data, 'elapsed_ms', 0);
end;

function CT2ParseBatch(root: TZ_JsonObject; WallMs: Double;
  const Raw: TPascalString): TCT2BatchResult;
var
  data, item: TZ_JsonObject;
  arr: TZ_JsonArray;
  i: Integer;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  Result.WallMs := WallMs;
  if root = nil then
    begin
      Result.ErrorCode := 'transport_error';
      Result.ErrorMessage := 'empty or unparseable response';
      Exit;
    end;
  if not CT2EnvelopeOk(root) then
    begin
      CT2ReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := CT2Obj(root, 'data');
  if data = nil then
    begin
      Result.ErrorCode := 'protocol_error';
      Result.ErrorMessage := 'response has no data object';
      Exit;
    end;
  arr := CT2Arr(data, 'results');
  if arr = nil then
    begin
      Result.ErrorCode := 'protocol_error';
      Result.ErrorMessage := 'response data has no results array';
      Exit;
    end;
  Result.Ok := True;
  SetLength(Result.Items, arr.Count);
  for i := 0 to arr.Count - 1 do
    begin
      item := arr.O[i];
      if item = nil then
        Continue;
      Result.Items[i].Text := CT2GetS(item, 'text');
      Result.Items[i].Model := CT2GetS(item, 'model');
      Result.Items[i].Direction := CT2GetS(item, 'direction');
      Result.Items[i].SourceTokens := CT2GetI(item, 'source_tokens', 0);
      Result.Items[i].TargetTokens := CT2GetI(item, 'target_tokens', 0);
      Result.Items[i].ElapsedMs := CT2GetF(item, 'elapsed_ms', 0);
    end;
end;

function CT2ParseInfo(root: TZ_JsonObject; const Raw: TPascalString): TCT2ServiceInfo;
var
  data: TZ_JsonObject;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'transport_error';
      Result.ErrorMessage := 'empty or unparseable response';
      Exit;
    end;
  if not CT2EnvelopeOk(root) then
    begin
      CT2ReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := CT2Obj(root, 'data');
  if data = nil then
    begin
      Result.ErrorCode := 'protocol_error';
      Result.ErrorMessage := 'response has no data object';
      Exit;
    end;
  Result.Ok := True;
  Result.Service := CT2GetS(data, 'service');
  Result.Version := CT2GetS(data, 'version');
  Result.Ct2 := CT2GetS(data, 'ct2');
  Result.Protocol := CT2GetI(data, 'protocol', 0);
  Result.Backend := CT2GetS(data, 'backend');
  Result.BackendVariant := CT2GetS(data, 'backend_variant');
  Result.BackendRequested := CT2GetS(data, 'backend_requested');
  Result.BackendNote := CT2GetS(data, 'backend_note');
  Result.Device := CT2GetS(data, 'device');
  Result.DeviceIndex := CT2GetI(data, 'device_index', 0);
  Result.CudaDeviceCount := CT2GetI(data, 'cuda_device_count', 0);
  Result.AvailableBackends := CT2GetStrArray(data, 'available_backends');
  Result.ComputeType := CT2GetS(data, 'compute_type');
  Result.ComputeTypeRequested := CT2GetS(data, 'compute_type_requested');
  Result.MaxConcurrent := CT2GetI(data, 'max_concurrent', 0);
  Result.InterThreads := CT2GetI(data, 'inter_threads', 0);
  Result.IntraThreads := CT2GetI(data, 'intra_threads', 0);
  Result.ModelsLoaded := CT2GetI(data, 'models_loaded', 0);
  Result.Endpoint := CT2GetS(data, 'endpoint');
  Result.App := CT2GetS(data, 'app');
  Result.UptimeS := CT2GetF(data, 'uptime_s', 0);
  Result.Requests := CT2GetI64(data, 'requests', 0);
  Result.Errors := CT2GetI64(data, 'errors', 0);
end;

function CT2ParseModelList(root: TZ_JsonObject; const Raw: TPascalString): TCT2ModelList;
var
  data, item: TZ_JsonObject;
  arr: TZ_JsonArray;
  i: Integer;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'transport_error';
      Result.ErrorMessage := 'empty or unparseable response';
      Exit;
    end;
  if not CT2EnvelopeOk(root) then
    begin
      CT2ReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := CT2Obj(root, 'data');
  if data = nil then
    begin
      Result.ErrorCode := 'protocol_error';
      Result.ErrorMessage := 'response has no data object';
      Exit;
    end;
  arr := CT2Arr(data, 'models');
  if arr = nil then
    begin
      Result.ErrorCode := 'protocol_error';
      Result.ErrorMessage := 'response data has no models array';
      Exit;
    end;
  Result.Ok := True;
  Result.DefaultModel := CT2GetS(data, 'default', 'auto');
  SetLength(Result.Models, arr.Count);
  for i := 0 to arr.Count - 1 do
    begin
      item := arr.O[i];
      if item = nil then
        Continue;
      Result.Models[i].Id := CT2GetS(item, 'id');
      Result.Models[i].Direction := CT2GetS(item, 'direction');
      Result.Models[i].Prefix := CT2GetS(item, 'prefix');
      Result.Models[i].Aliases := CT2GetStrArray(item, 'aliases');
      Result.Models[i].Loaded := CT2GetB(item, 'loaded', False);
      Result.Models[i].Device := CT2GetS(item, 'device');
      Result.Models[i].ComputeType := CT2GetS(item, 'compute_type');
      Result.Models[i].Path_ := CT2GetS(item, 'path');
    end;
end;

function CT2ParseTokenize(root: TZ_JsonObject; const Raw: TPascalString): TCT2TokenizeResult;
var
  data: TZ_JsonObject;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'transport_error';
      Result.ErrorMessage := 'empty or unparseable response';
      Exit;
    end;
  if not CT2EnvelopeOk(root) then
    begin
      CT2ReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := CT2Obj(root, 'data');
  if data = nil then
    begin
      Result.ErrorCode := 'protocol_error';
      Result.ErrorMessage := 'response has no data object';
      Exit;
    end;
  Result.Ok := True;
  Result.Model := CT2GetS(data, 'model');
  Result.Direction := CT2GetS(data, 'direction');
  Result.Prefix := CT2GetS(data, 'prefix');
  Result.Tokens := CT2GetStrArray(data, 'tokens');
end;

end.