unit CTranslate2.Json;
{ ============================================================================
  CTranslate2.Json - the only place in the CTranslate2 bridge that touches
  JSON internals.

  Z.Json is powerful but has sharp edges: reading a missing object/array key
  silently creates it, ParseText/Parae must only run on a fresh root object,
  and TZ_JsonString is UTF-16 on FPC but TPascalString on Delphi. Every access
  here is written once against those rules so the client and protocol units
  never repeat the mistakes:

    * lookups are non-mutating: Exists() first, then descend;
    * parsing always creates a fresh root;
    * wire bytes never pass through a native `string` - TZ_JsonString.Bytes is
      UTF-8, TZ_JsonString.Text is only for a Delphi VCL/FMX control.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  CTranslate2.Types;

{ Parse UTF-8 bytes into a fresh root object. nil on any failure. Caller owns. }
function CT2ParseBytes(const buff: TBytes): TZ_JsonObject;
function CT2ParseText(const s: TPascalString): TZ_JsonObject;

{ Serialize a root object to compact UTF-8 bytes (no trailing NUL). }
function CT2JsonBytes(root: TZ_JsonObject): TBytes;

{ Non-mutating typed readers: the default when the key is absent/wrong type. }
function CT2GetS(root: TZ_JsonObject; const Name: string): TPascalString; overload;
function CT2GetS(root: TZ_JsonObject; const Name: string; const Def: TPascalString): TPascalString; overload;
function CT2GetF(root: TZ_JsonObject; const Name: string; Def: Double = 0): Double;
function CT2GetI(root: TZ_JsonObject; const Name: string; Def: Integer = 0): Integer;
function CT2GetI64(root: TZ_JsonObject; const Name: string; Def: Int64 = 0): Int64;
function CT2GetB(root: TZ_JsonObject; const Name: string; Def: Boolean = False): Boolean;

{ Non-mutating child lookup: nil when the key is missing or not the right type. }
function CT2Obj(root: TZ_JsonObject; const Name: string): TZ_JsonObject;
function CT2Arr(root: TZ_JsonObject; const Name: string): TZ_JsonArray;

{ Fill a list with the string elements of an array key. Missing key => empty. }
procedure CT2StrList(root: TZ_JsonObject; const Name: string; List: TListPascalString);
{ Dynamic-array flavour used by the typed records. }
function CT2GetStrArray(root: TZ_JsonObject; const Name: string): TCT2StringArray;

{ Request builders. }
function CT2NewObject: TZ_JsonObject;
procedure CT2SetS(root: TZ_JsonObject; const Name: string; const Value: TPascalString); overload;
procedure CT2SetS(root: TZ_JsonObject; const Name: string; const Value: string); overload;
procedure CT2SetF(root: TZ_JsonObject; const Name: string; Value: Double);
procedure CT2SetI(root: TZ_JsonObject; const Name: string; Value: Integer);
procedure CT2SetB(root: TZ_JsonObject; const Name: string; Value: Boolean);

implementation

function CT2ParseBytes(const buff: TBytes): TZ_JsonObject;
begin
  Result := nil;
  if Length(buff) = 0 then
    Exit;
  Result := TZ_JsonObject.Create;
  try
    // Parae is root-only; this object is a fresh root.
    Result.Parae(buff);
    if Result.Count < 0 then
      FreeAndNil(Result);
  except
    FreeAndNil(Result);
  end;
end;

function CT2ParseText(const s: TPascalString): TZ_JsonObject;
begin
  Result := CT2ParseBytes(s.Bytes);
end;

function CT2JsonBytes(root: TZ_JsonObject): TBytes;
var
  js: TZ_JsonString;
begin
  Result := nil;
  if root = nil then
    Exit;
  js := root.ToJSONString(False);   // compact form
  Result := js.Bytes;               // lossless UTF-8, no NUL terminator
end;

function CT2GetS(root: TZ_JsonObject; const Name: string): TPascalString;
begin
  Result := CT2GetS(root, Name, '');
end;

function CT2GetS(root: TZ_JsonObject; const Name: string; const Def: TPascalString): TPascalString;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.S[Name]
  else
    Result := Def;
end;

function CT2GetF(root: TZ_JsonObject; const Name: string; Def: Double): Double;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.F[Name]
  else
    Result := Def;
end;

function CT2GetI(root: TZ_JsonObject; const Name: string; Def: Integer): Integer;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.I[Name]
  else
    Result := Def;
end;

function CT2GetI64(root: TZ_JsonObject; const Name: string; Def: Int64): Int64;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.L[Name]
  else
    Result := Def;
end;

function CT2GetB(root: TZ_JsonObject; const Name: string; Def: Boolean): Boolean;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.B[Name]
  else
    Result := Def;
end;

function CT2Obj(root: TZ_JsonObject; const Name: string): TZ_JsonObject;
begin
  Result := nil;
  if (root = nil) or (not root.Exists(Name)) then
    Exit;
  // O[] auto-creates, so only touch it after Exists() and guard wrong types.
  try
    Result := root.O[Name];
  except
    Result := nil;
  end;
end;

function CT2Arr(root: TZ_JsonObject; const Name: string): TZ_JsonArray;
begin
  Result := nil;
  if (root = nil) or (not root.Exists(Name)) then
    Exit;
  try
    Result := root.A[Name];
  except
    Result := nil;
  end;
end;

procedure CT2StrList(root: TZ_JsonObject; const Name: string; List: TListPascalString);
var
  arr: TZ_JsonArray;
  i: Integer;
begin
  if List = nil then
    Exit;
  List.Clear;
  arr := CT2Arr(root, Name);
  if arr = nil then
    Exit;
  for i := 0 to arr.Count - 1 do
    List.Add(TPascalString(arr.S[i]));
end;

function CT2GetStrArray(root: TZ_JsonObject; const Name: string): TCT2StringArray;
var
  arr: TZ_JsonArray;
  i: Integer;
begin
  Result := nil;
  arr := CT2Arr(root, Name);
  if arr = nil then
    Exit;
  SetLength(Result, arr.Count);
  for i := 0 to arr.Count - 1 do
    Result[i] := TPascalString(arr.S[i]);
end;

function CT2NewObject: TZ_JsonObject;
begin
  Result := TZ_JsonObject.Create;
end;

procedure CT2SetS(root: TZ_JsonObject; const Name: string; const Value: TPascalString);
begin
  if root <> nil then
    root.S[Name] := Value.Text;
end;

procedure CT2SetS(root: TZ_JsonObject; const Name: string; const Value: string);
begin
  if root <> nil then
    root.S[Name] := Value;
end;

procedure CT2SetF(root: TZ_JsonObject; const Name: string; Value: Double);
begin
  if root <> nil then
    root.F[Name] := Value;
end;

procedure CT2SetI(root: TZ_JsonObject; const Name: string; Value: Integer);
begin
  if root <> nil then
    root.I[Name] := Value;
end;

procedure CT2SetB(root: TZ_JsonObject; const Name: string; Value: Boolean);
begin
  if root <> nil then
    root.B[Name] := Value;
end;

end.