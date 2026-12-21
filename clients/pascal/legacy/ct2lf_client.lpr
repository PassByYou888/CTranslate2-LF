program ct2lf_client;
{ ============================================================================
  ct2lf_client - console demo / smoke client for the CT2-LF translation service.

  It speaks to ct2_lf_service.exe (App "CT2", endpoint "ipc:ct2") purely
  through the LingoFuse Pascal binding: PrepareClient -> PrepareDone ->
  LF.CallApp("CT2", api, ...).  No CTranslate2 DLL is linked on the Pascal
  side; the service does the translation and returns UTF-8 JSON.

  Modes:
    ct2lf_client.exe [--endpoint ipc:ct2] [--app CT2]
                     [--mode demo|info|list|tokenize|translate|batch|shutdown]
                     [--text <utf8>] [--text-file <path>]
  Default mode is demo (info + list + translate en->zh + zh->en + auto + batch
  + tokenize + error path).
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}{$H+}
  {$CODEPAGE UTF8}
{$ENDIF FPC}

uses
  SysUtils, Classes,
{$IFDEF MSWINDOWS}
  Windows,
{$ENDIF}
  CT2LF.Client;

var
  GPass, GFail: Integer;

procedure RawWriteLn(const S: UTF8String);
begin
  WriteLn(S);
end;

procedure Check(const Condition: Boolean; const Name: string; const Detail: UTF8String = '');
begin
  if Condition then
    begin
      Inc(GPass);
      RawWriteLn('[PASS] ' + UTF8String(Name));
    end
  else
    begin
      Inc(GFail);
      RawWriteLn('[FAIL] ' + UTF8String(Name) + ' :: ' + Detail);
    end;
end;

function Contains(const Haystack, Needle: UTF8String): Boolean;
begin
  Result := Pos(Needle, Haystack) > 0;
end;

procedure RunDemo(C: TCT2LFClient);
const
  EN_TEXT = 'Hello, world! This is a small local translation test.';
  ZH_TEXT = '知识库需要持续维护，每次工作完成后都要记录关键经验。';
var
  r: UTF8String;
begin
  RawWriteLn('=== CT2-LF Pascal client demo (LingoFuse, App=CT2) ===');

  r := C.Info;
  RawWriteLn('-- info --');
  RawWriteLn(r);
  Check(Contains(r, '"ok":true') and Contains(r, '"service":"CT2-LF"'), 'info ok + service name', r);

  r := C.ListModels;
  RawWriteLn('-- list_models --');
  RawWriteLn(r);
  Check(Contains(r, 'opus-mt-en-zh') and Contains(r, 'opus-mt-zh-en'), 'list_models lists both models', r);

  r := C.Translate(UTF8String(EN_TEXT), 'auto');
  RawWriteLn('-- translate en->zh (auto) --');
  RawWriteLn(r);
  Check(Contains(r, '"ok":true') and Contains(r, '"direction":"en-zh"') and
        Contains(r, '本地小翻译测试'), 'en->zh baseline translation', r);

  r := C.Translate(UTF8String(ZH_TEXT), 'auto');
  RawWriteLn('-- translate zh->en (auto) --');
  RawWriteLn(r);
  Check(Contains(r, '"ok":true') and Contains(r, '"direction":"zh-en"') and
        Contains(r, 'The knowledge base needs to be maintained'), 'zh->en baseline translation', r);

  r := C.Translate(UTF8String(EN_TEXT), 'opus-mt-en-zh');
  Check(Contains(r, '"ok":true') and Contains(r, '"model":"opus-mt-en-zh"'), 'explicit model id accepted', r);

  r := C.TranslateBatch([UTF8String(EN_TEXT), UTF8String(ZH_TEXT), UTF8String('Good morning!')], 'auto');
  RawWriteLn('-- translate_batch (mixed auto) --');
  RawWriteLn(r);
  Check(Contains(r, '"ok":true') and Contains(r, '"results":[') and
        Contains(r, '本地小翻译测试') and Contains(r, 'The knowledge base needs to be maintained'),
        'batch keeps order and auto direction per item', r);

  r := C.Tokenize(UTF8String(EN_TEXT), 'opus-mt-en-zh');
  RawWriteLn('-- tokenize --');
  RawWriteLn(r);
  Check(Contains(r, '"ok":true') and Contains(r, '"tokens":["▁Hello"'), 'tokenize returns sentencepiece pieces', r);

  r := C.Translate(UTF8String('hello'), 'no-such-model');
  RawWriteLn('-- error path: unknown model --');
  RawWriteLn(r);
  Check(Contains(r, '"ok":false') and Contains(r, '"code":"model_not_found"'), 'unknown model returns model_not_found', r);

  r := C.Translate('', 'auto');
  Check(Contains(r, '"ok":true') and Contains(r, '"text":""'), 'empty text is tolerated', r);

  RawWriteLn('=== demo finished: pass=' + UTF8String(IntToStr(GPass)) +
             ' fail=' + UTF8String(IntToStr(GFail)) + ' calls=' + UTF8String(IntToStr(C.CallCount)) + ' ===');
end;

var
  Endpoint, AppName, Mode, TextVal, TextFile: string;
  I: Integer;
  C: TCT2LFClient;
  R: UTF8String;
begin
{$IFDEF MSWINDOWS}
  SetConsoleOutputCP(65001);
{$ENDIF}
  Endpoint := 'ipc:ct2';
  AppName := 'CT2';
  Mode := 'demo';
  TextVal := '';
  TextFile := '';
  I := 1;
  while I <= ParamCount do
    begin
      if ParamStr(I) = '--endpoint' then begin Inc(I); Endpoint := ParamStr(I); end
      else if ParamStr(I) = '--app' then begin Inc(I); AppName := ParamStr(I); end
      else if ParamStr(I) = '--mode' then begin Inc(I); Mode := ParamStr(I); end
      else if ParamStr(I) = '--text' then begin Inc(I); TextVal := ParamStr(I); end
      else if ParamStr(I) = '--text-file' then begin Inc(I); TextFile := ParamStr(I); end;
      Inc(I);
    end;

  C := TCT2LFClient.Create(Endpoint, AppName);
  try
    RawWriteLn('endpoint=' + UTF8String(Endpoint) + ' app=' + UTF8String(AppName) + ' mode=' + UTF8String(Mode));
    if not C.WaitForApi('info', 15000) then
      begin
        RawWriteLn('[FAIL] service app/api not found: ' + C.LastError);
        ExitCode := 2;
        Exit;
      end;
    RawWriteLn('[OK] service discovered: ' + UTF8String(AppName));

    if Mode = 'demo' then
      RunDemo(C)
    else if Mode = 'info' then
      RawWriteLn(C.Info)
    else if Mode = 'list' then
      RawWriteLn(C.ListModels)
    else if Mode = 'tokenize' then
      RawWriteLn(C.Tokenize(UTF8String(TextVal)))
    else if Mode = 'translate' then
      begin
        if TextFile <> '' then
          RawWriteLn(C.Translate(ReadFileUtf8(TextFile)))
        else
          RawWriteLn(C.Translate(UTF8String(TextVal)));
      end
    else if Mode = 'batch' then
      RawWriteLn(C.TranslateBatch([UTF8String('Hello, world!'), UTF8String('Good morning!')], 'auto'))
    else if Mode = 'shutdown' then
      RawWriteLn(C.Shutdown)
    else
      RawWriteLn('[FAIL] unknown mode: ' + UTF8String(Mode));

    C.Disconnect;
  finally
    C.Free;
  end;
  if GFail > 0 then ExitCode := 1 else ExitCode := 0;
end.