unit CT2Demo.Kit;

{ ******************************************************************************
  CT2Demo.Kit - shared LCL plumbing of the CTranslate2 demo port
  (Q:\CTranslate2Pascal_Demo).

  The demo unit keeps only what makes this demo different; everything a Q port
  needs in every project lives here:

    * "<exe folder>\<exe base><suffix>" path rule (CT2SideFile) and command
      line switches (--auto, --backend=cpu|gpu|auto, --endpoint=...)
    * TCT2RunLog: thread safe append-only UTF-8 run log next to the exe,
      drained into the on-screen memo by the form's timer
    * CT2CaptureForm: PrintWindow(PW_RENDERFULLCONTENT) DIB -> PNG with a
      screen BitBlt fallback (the demo uses plain LCL controls, no OpenGL)
    * CT2WriteFileText / CT2ReadFileBytes helpers

  Everything resolves paths from ParamStr(0); no absolute path is compiled in.
  ****************************************************************************** }

{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, StrUtils, SyncObjs, StdCtrls, Controls, Forms, Graphics,
  Z.Core, Z.PascalStrings, Z.Geometry2D, Z.MemoryRaster,
  Windows;

const
  { Rule 15: text is at least 12 pt. LCL Font.Height is negative: -16 = 12 pt. }
  C_KitFontPt     = 12;
  C_KitFontHeight = -16;
  C_KitMemoLines  = 800;

{ Folder of the running exe, always with a trailing delimiter. }
function CT2ExeDir: string;
{ File name of the running exe without extension - the runtime file prefix. }
function CT2ExeBase: string;
{ "<exe folder>\<exe base><Suffix>"; an underscore is added when missing. }
function CT2SideFile(const Suffix: string): string;

{ "--name=value" from the command line, or ADefault when absent. }
function CmdValue(const AName, ADefault: string): string;
function CmdInt(const AName: string; const ADefault: Integer): Integer;
function HasCmd(const AName: string): Boolean;
function BoolWord(const V: Boolean): string;

type
  { One run log: "<exe>_run.log" next to the exe. Note() may be called from any
    thread; the memo is only touched by DrainTo() on the GUI thread. }
  TCT2RunLog = class
  private
    FLock: SyncObjs.TCriticalSection;
    FPath: string;
    FStream: TFileStream;
    FPending: TStringList;
    procedure OpenStream;
  public
    constructor Create(const APath: string);
    destructor Destroy; override;
    procedure Note(const S: string);
    procedure CloseFile;
    procedure DrainTo(AMemo: TMemo; const AMaxLines: Integer = C_KitMemoLines);
    property Path: string read FPath;
  end;

{ Capture the whole window of AForm into a PNG file via PrintWindow, falling
  back to a screen BitBlt when PrintWindow returns False. }
function CT2CaptureForm(AForm: TForm; const AFileName: string;
  out ADetail: string): Boolean;

{ Write AText as UTF-8; returns False instead of raising. }
function CT2WriteFileText(const AFile, AText: string): Boolean;
{ Whole file as raw bytes, nil when it cannot be read. }
function CT2ReadFileBytes(const AFile: string): TBytes;
{ Write raw bytes; returns False instead of raising. }
function CT2WriteFileBytes(const AFile: string; const Bytes: TBytes): Boolean;

implementation

{ FPC's Windows unit does not declare PrintWindow (FPC 3.2.2). }
function PrintWindow(hWnd: HWND; hdcBlt: HDC; nFlags: Cardinal): BOOL; stdcall;
  external 'user32.dll' name 'PrintWindow';

const
  C_PW_RENDERFULLCONTENT = 2;

function CT2ExeDir: string;
begin
  Result := ExtractFilePath(ParamStr(0));
end;

function CT2ExeBase: string;
begin
  Result := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
end;

function CT2SideFile(const Suffix: string): string;
begin
  if (Suffix = '') or (Suffix[1] = '_') then
    Result := CT2ExeDir + CT2ExeBase + Suffix
  else
    Result := CT2ExeDir + CT2ExeBase + '_' + Suffix;
end;

function CmdValue(const AName, ADefault: string): string;
var
  i: Integer;
  a, prefix, value: string;
begin
  Result := ADefault;
  prefix := '--' + LowerCase(AName) + '=';
  for i := 1 to ParamCount do
    begin
      a := ParamStr(i);
      if LowerCase(a) = '--' + LowerCase(AName) then
        begin
          if (i < ParamCount) and (Copy(ParamStr(i + 1), 1, 2) <> '--') then
            Exit(ParamStr(i + 1));
          Exit('1');
        end;
      if Copy(LowerCase(a), 1, Length(prefix)) = prefix then
        begin
          value := Copy(a, Length(prefix) + 1, MaxInt);
          Exit(value);
        end;
    end;
end;

function CmdInt(const AName: string; const ADefault: Integer): Integer;
begin
  Result := StrToIntDef(CmdValue(AName, IntToStr(ADefault)), ADefault);
end;

function HasCmd(const AName: string): Boolean;
var
  i: Integer;
  a, low: string;
begin
  Result := False;
  low := LowerCase(AName);
  for i := 1 to ParamCount do
    begin
      a := ParamStr(i);
      if (LowerCase(a) = '--' + low) or
         (Copy(LowerCase(a), 1, Length(low) + 3) = '--' + low + '=') then
        Exit(True);
    end;
end;

function BoolWord(const V: Boolean): string;
begin
  if V then
    Result := 'true'
  else
    Result := 'false';
end;

{ ------------------------------------------------------------------ run log }

constructor TCT2RunLog.Create(const APath: string);
begin
  inherited Create;
  FPath := APath;
  FLock := SyncObjs.TCriticalSection.Create;
  FPending := TStringList.Create;
  FStream := nil;
end;

destructor TCT2RunLog.Destroy;
begin
  CloseFile;
  FreeAndNil(FPending);
  FreeAndNil(FLock);
  inherited Destroy;
end;

procedure TCT2RunLog.OpenStream;
begin
  if FStream <> nil then
    Exit;
  try
    { fmCreate truncates: a fresh run starts with a fresh log. }
    FStream := TFileStream.Create(FPath, fmCreate or fmShareDenyWrite);
  except
    FStream := nil;
  end;
end;

procedure TCT2RunLog.CloseFile;
begin
  if FStream <> nil then
    FreeAndNil(FStream);
end;

procedure TCT2RunLog.Note(const S: string);
var
  line: RawByteString;
  stamp: string;
begin
  stamp := FormatDateTime('hh:nn:ss.zzz', Now);
  line := RawByteString(stamp + '  ' + S + #13#10);
  FLock.Enter;
  try
    OpenStream;
    if FStream <> nil then
      try
        FStream.WriteBuffer(line[1], Length(line));
      except
      end;
    if FPending.Count < 8000 then
      FPending.Add(stamp + '  ' + S);
  finally
    FLock.Leave;
  end;
end;

procedure TCT2RunLog.DrainTo(AMemo: TMemo; const AMaxLines: Integer);
var
  i: Integer;
begin
  if (AMemo = nil) or (FPending.Count = 0) then
    Exit;
  FLock.Enter;
  try
    AMemo.Lines.BeginUpdate;
    try
      for i := 0 to FPending.Count - 1 do
        AMemo.Lines.Add(FPending[i]);
      FPending.Clear;
      while AMemo.Lines.Count > AMaxLines do
        AMemo.Lines.Delete(0);
    finally
      AMemo.Lines.EndUpdate;
    end;
  finally
    FLock.Leave;
  end;
end;

{ ------------------------------------------------------------------ capture }

function CT2CaptureForm(AForm: TForm; const AFileName: string;
  out ADetail: string): Boolean;
var
  wr: TRect;
  w, h, x, y: Integer;
  screenDC, memDC: HDC;
  bmi: TBitmapInfo;
  bits: Pointer;
  hbm: HBITMAP;
  oldObj: HGDIOBJ;
  raster: TMRaster;
  src: PByte;
  dstLine: PRColorArray;
  printed: Boolean;
begin
  Result := False;
  ADetail := '';
  if (AForm = nil) or (not AForm.HandleAllocated) then
    begin
      ADetail := 'form has no window handle';
      Exit;
    end;
  if not GetWindowRect(AForm.Handle, wr) then
    begin
      ADetail := 'GetWindowRect failed';
      Exit;
    end;
  w := wr.Right - wr.Left;
  h := wr.Bottom - wr.Top;
  if (w <= 0) or (h <= 0) then
    begin
      ADetail := 'window has no area';
      Exit;
    end;

  screenDC := GetDC(0);
  if screenDC = 0 then
    begin
      ADetail := 'GetDC(0) failed';
      Exit;
    end;
  memDC := CreateCompatibleDC(screenDC);
  if memDC = 0 then
    begin
      ReleaseDC(0, screenDC);
      ADetail := 'CreateCompatibleDC failed';
      Exit;
    end;

  ZeroMemory(@bmi, SizeOf(bmi));
  bmi.bmiHeader.biSize := SizeOf(TBitmapInfoHeader);
  bmi.bmiHeader.biWidth := w;
  { negative height: top-down DIB, the same row order the raster keeps. }
  bmi.bmiHeader.biHeight := -h;
  bmi.bmiHeader.biPlanes := 1;
  bmi.bmiHeader.biBitCount := 32;
  bmi.bmiHeader.biCompression := BI_RGB;

  bits := nil;
  hbm := CreateDIBSection(screenDC, bmi, DIB_RGB_COLORS, bits, 0, 0);
  if (hbm = 0) or (bits = nil) then
    begin
      DeleteDC(memDC);
      ReleaseDC(0, screenDC);
      ADetail := 'CreateDIBSection failed';
      Exit;
    end;

  raster := nil;
  oldObj := SelectObject(memDC, hbm);
  try
    printed := PrintWindow(AForm.Handle, memDC, C_PW_RENDERFULLCONTENT);
    if not printed then
      BitBlt(memDC, 0, 0, w, h, screenDC, wr.Left, wr.Top, SRCCOPY);

    raster := NewRaster();
    raster.SetSize(w, h, RColor(0, 0, 0));
    { DIB pixels are BGRA, Z.MemoryRaster is RGBA: swap red and blue and force
      alpha opaque so the PNG is not transparent. }
    for y := 0 to h - 1 do
      begin
        src := PByte(NativeUInt(bits) + NativeUInt(y) * NativeUInt(w * 4));
        dstLine := raster.ScanLine[y];
        for x := 0 to w - 1 do
          dstLine^[x] := RColor(src[x * 4 + 2], src[x * 4 + 1], src[x * 4 + 0], 255);
      end;

    ADetail := Format('path=%s size=%dx%d',
      [IfThen(printed, 'printwindow', 'bitblt'), w, h]);
    try
      raster.SaveToPNGFile(AFileName);
      Result := True;
    except
      on e: Exception do
        ADetail := ADetail + ' save_failed=' + e.Message;
    end;
  finally
    if raster <> nil then
      DisposeObject(raster);
    SelectObject(memDC, oldObj);
    DeleteObject(hbm);
    DeleteDC(memDC);
    ReleaseDC(0, screenDC);
  end;
end;

{ ------------------------------------------------------------------ files }

function CT2WriteFileText(const AFile, AText: string): Boolean;
var
  fs: TFileStream;
  bytes: RawByteString;
begin
  Result := False;
  bytes := RawByteString(AText);
  try
    fs := TFileStream.Create(AFile, fmCreate);
    try
      if Length(bytes) > 0 then
        fs.WriteBuffer(bytes[1], Length(bytes));
      Result := True;
    finally
      fs.Free;
    end;
  except
    Result := False;
  end;
end;

function CT2ReadFileBytes(const AFile: string): TBytes;
var
  fs: TFileStream;
  n: Int64;
begin
  Result := nil;
  if not FileExists(AFile) then
    Exit;
  try
    fs := TFileStream.Create(AFile, fmOpenRead or fmShareDenyNone);
    try
      n := fs.Size;
      SetLength(Result, n);
      if n > 0 then
        fs.ReadBuffer(Result[0], n);
    finally
      fs.Free;
    end;
  except
    Result := nil;
  end;
end;

function CT2WriteFileBytes(const AFile: string; const Bytes: TBytes): Boolean;
var
  fs: TFileStream;
begin
  Result := False;
  try
    fs := TFileStream.Create(AFile, fmCreate);
    try
      if Length(Bytes) > 0 then
        fs.WriteBuffer(Bytes[0], Length(Bytes));
      Result := True;
    finally
      fs.Free;
    end;
  except
    Result := False;
  end;
end;

end.