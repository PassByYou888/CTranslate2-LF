unit _1499_CTranslate2_LCLForm;

{ Demo 1499 - CTranslate2 x LingoFuse translation service self check (LCL).

  What the user sees
    A header with the purpose and the click path, a backend selector
    (auto / cpu / gpu), eight PASS/FAIL check rows, a preview of backend info
    and translations, and the run log at the bottom.

  What the eight checks prove, in the order a deployment is verified
    1. service_start        manager finds/starts ct2_lf_service.exe, App CT2 answers
    2. info_backend         info reports the selected backend, device, compute type
    3. list_models          opus-mt-en-zh and opus-mt-zh-en are loaded
    4. translate_en_zh      auto model picks en-zh, output contains Chinese
    5. translate_zh_en      auto model picks zh-en, output contains English words
    6. tokenize             SentencePiece tokens + >>cmn_Hans<< prefix for en-zh
    7. translate_batch      3 English sentences in one call, 3 non-empty results
    8. error_model_not_found negative test: bad model returns ok=false + code

  Files beside the exe: <exe>_result.json, <exe>_run.log, <exe>_service.log,
  <exe>_screen.png. The service executable, its DLLs and models/ live beside the
  demo exe too: Binary\gpu, Binary\cpu, Binary\models.

  Command line:
    --auto              run all checks, screenshot, write files, exit
    --backend=cpu|gpu|auto   preselect the backend radio (default auto) }

{$mode objfpc}{$H+}
{$CODEPAGE UTF8}


interface

uses
  Classes, SysUtils, StrUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  Z.Core, Z.PascalStrings, Z.Json, Z.MemoryRaster,
  CTranslate2.Types, CTranslate2.Json, CTranslate2.Protocol, CTranslate2.Client,
  CTranslate2.Service.Manager, CT2Demo.Kit;

type
  TCT2CheckRow = record
    Name: string;
    Detail: string;
    Ok: Boolean;
    Ms: Int64;
  end;

  TCT2DemoForm = class(TForm)
    pnlHeader: TPanel;
    lblTitle: TLabel;
    lblPurpose: TLabel;
    btnRun: TButton;
    gbBackend: TGroupBox;
    rbAuto: TRadioButton;
    rbCpu: TRadioButton;
    rbGpu: TRadioButton;
    lblStatus: TLabel;
    pnlBottom: TPanel;
    lblLogCap: TLabel;
    memoLog: TMemo;
    pnlLeft: TPanel;
    lblChecksCap: TLabel;
    memoChecks: TMemo;
    pnlRight: TPanel;
    lblOutCap: TLabel;
    memoOut: TMemo;
    Timer1: TTimer;
    TimerAuto: TTimer;
    TimerClose: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure btnRunClick(Sender: TObject);
    procedure Timer1Timer(Sender: TObject);
    procedure TimerAutoTimer(Sender: TObject);
    procedure TimerCloseTimer(Sender: TObject);
  private
    FAuto: Boolean;
    FBackend: string;
    FBusy: Boolean;
    FRows: array of TCT2CheckRow;
    FClient: TCT2Client;
    FMgr: TCT2ServiceManager;
    FLog: TCT2RunLog;
    FInfo: TCT2ServiceInfo;
    FOutText: string;
    FExePath: string;
    FRunOk: Boolean;
    procedure Log(const S: string);
    procedure AddRow(const AName: string; AOk: Boolean; const ADetail: string; AMs: Int64);
    procedure SkipRow(const AName: string);
    procedure Pump(Ms: Integer);
    procedure StartRun;
    procedure RunChecks;
    procedure RenderRows;
    procedure AppendOut(const S: string);
    function ChosenBackend: string;
    procedure SaveResult;
    procedure FinishRun;
  end;

var
  CT2DemoForm: TCT2DemoForm;

implementation

{$R *.lfm}

const
  C_Demo_Name = '1499_CTranslate2_LCL';
  C_Check_Count = 8;

function CheckNameByIndex(AIndex: Integer): string; forward;

function ContainsHan(const S: string): Boolean;
var
  i, n: Integer;
  b0, b1, b2: Byte;
  cp: Cardinal;
begin
  Result := False;
  i := 1;
  n := Length(S);
  while i <= n do
    begin
      b0 := Ord(S[i]);
      if b0 < $80 then
        Inc(i)
      else if (b0 and $E0) = $C0 then
        Inc(i, 2)
      else if (b0 and $F0) = $E0 then
        begin
          if i + 2 > n then
            Exit;
          b1 := Ord(S[i + 1]);
          b2 := Ord(S[i + 2]);
          cp := ((Cardinal(b0 and $0F) shl 12) or (Cardinal(b1 and $3F) shl 6) or Cardinal(b2 and $3F));
          if (cp >= $4E00) and (cp <= $9FFF) then
            Exit(True);
          Inc(i, 3);
        end
      else
        Inc(i, 4);
    end;
end;

function ContainsLatinWord(const S: string): Boolean;
var
  i, run: Integer;
  c: Char;
begin
  Result := False;
  run := 0;
  for i := 1 to Length(S) do
    begin
      c := S[i];
      if ((c >= 'A') and (c <= 'Z')) or ((c >= 'a') and (c <= 'z')) then
        Inc(run)
      else
        begin
          if run >= 3 then
            Exit(True);
          run := 0;
        end;
    end;
  Result := run >= 3;
end;

function JoinStrArray(const A: TCT2StringArray): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(A) do
    begin
      if i > 0 then
        Result := Result + ',';
      Result := Result + string(A[i].Text);
    end;
end;

{ ------------------------------------------------------------------ form }

procedure TCT2DemoForm.FormCreate(Sender: TObject);
var
  b: string;
begin
  FAuto := HasCmd('auto');
  FBusy := False;
  FClient := nil;
  FMgr := nil;
  FLog := nil;
  FRunOk := False;
  FOutText := '';
  SetLength(FRows, 0);

  b := LowerCase(Trim(CmdValue('backend', 'auto')));
  if b = '' then
    b := 'auto';
  if (b <> 'auto') and (b <> 'cpu') and (b <> 'gpu') then
    b := 'auto';
  if b = 'cpu' then
    rbCpu.Checked := True
  else if b = 'gpu' then
    rbGpu.Checked := True
  else
    rbAuto.Checked := True;

  lblStatus.Caption := '就绪：选择后端后点【开始自检】';
  memoChecks.Clear;
  memoOut.Clear;
  memoLog.Clear;
  memoOut.Lines.Add('等待自检。');
  Timer1.Enabled := True;
  TimerClose.Enabled := False;
  if FAuto then
    TimerAuto.Enabled := True
  else
    TimerAuto.Enabled := False;
end;

procedure TCT2DemoForm.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  Timer1.Enabled := False;
  TimerAuto.Enabled := False;
  TimerClose.Enabled := False;
  if FMgr <> nil then
    begin
      // Release the client connection first so the service has no live links
      // while the shutdown request is travelling through LingoFuse.
      if FClient <> nil then
        begin
          DisposeObject(FClient);
          FClient := nil;
        end;
      if FMgr.StartedByUs then
        begin
          if FLog <> nil then
            Log('stopping service started by this demo...');
          FMgr.StopService(8000);
          if FLog <> nil then
            Log('stop_service: ' + string(FMgr.LastMessage.Text) +
              ' running=' + BoolWord(FMgr.ProcessRunning));
        end;
      DisposeObject(FMgr);
      FMgr := nil;
    end
  else if FClient <> nil then
    begin
      DisposeObject(FClient);
      FClient := nil;
    end;
  if FLog <> nil then
    begin
      Log('=== demo closed ===');
      DisposeObject(FLog);
      FLog := nil;
    end;
end;

function TCT2DemoForm.ChosenBackend: string;
begin
  if rbCpu.Checked then
    Result := 'cpu'
  else if rbGpu.Checked then
    Result := 'gpu'
  else
    Result := 'auto';
end;

procedure TCT2DemoForm.Log(const S: string);
begin
  if FLog <> nil then
    FLog.Note(S);
end;

procedure TCT2DemoForm.AppendOut(const S: string);
begin
  FOutText := FOutText + S + #13#10;
end;

procedure TCT2DemoForm.AddRow(const AName: string; AOk: Boolean; const ADetail: string; AMs: Int64);
var
  n: Integer;
begin
  n := Length(FRows);
  SetLength(FRows, n + 1);
  FRows[n].Name := AName;
  FRows[n].Ok := AOk;
  FRows[n].Detail := ADetail;
  FRows[n].Ms := AMs;
  Log(Format('[%s] %s  %d ms  %s', [IfThen(AOk, 'PASS', 'FAIL'), AName, AMs, ADetail]));
end;

procedure TCT2DemoForm.SkipRow(const AName: string);
begin
  AddRow(AName, False, 'skipped: prerequisite failed', 0);
end;

procedure TCT2DemoForm.Pump(Ms: Integer);
var
  t0: TTimeTick;
begin
  t0 := GetTimeTick;
  repeat
    Application.ProcessMessages;
    if (FClient <> nil) and FClient.Connected then
      FClient.Sync;
    Sleep(10);
  until GetTimeTickDiff(t0, GetTimeTick) >= Cardinal(Ms);
end;

procedure TCT2DemoForm.Timer1Timer(Sender: TObject);
begin
  if (FClient <> nil) and FClient.Connected then
    FClient.Sync;
  if FLog <> nil then
    FLog.DrainTo(memoLog);
end;

procedure TCT2DemoForm.TimerAutoTimer(Sender: TObject);
begin
  TimerAuto.Enabled := False;
  StartRun;
end;

procedure TCT2DemoForm.TimerCloseTimer(Sender: TObject);
begin
  TimerClose.Enabled := False;
  Close;
end;

procedure TCT2DemoForm.btnRunClick(Sender: TObject);
begin
  StartRun;
end;

{ ------------------------------------------------------------------ run }

procedure TCT2DemoForm.StartRun;
begin
  if FBusy then
    Exit;
  FBusy := True;
  FRunOk := False;
  FBackend := ChosenBackend;
  btnRun.Enabled := False;
  btnRun.Caption := '自检中...';
  lblStatus.Caption := '正在运行自检...';
  SetLength(FRows, 0);
  FOutText := '';
  memoChecks.Clear;
  memoOut.Clear;
  memoLog.Clear;
  memoOut.Lines.Add('自检进行中，请稍候（首次冷启动会加载两个模型，约数秒）。');
  Application.ProcessMessages;

  if FLog <> nil then
    DisposeObject(FLog);
  FLog := TCT2RunLog.Create(CT2SideFile('_run.log'));
  Log('=== demo ' + C_Demo_Name + ' (CTranslate2 x LingoFuse, LCL) ===');
  Log('exe: ' + ParamStr(0));
  Log('time: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Now));
  Log('backend choice: ' + FBackend);
  if FAuto then
    Log('mode: --auto (unattended)');

  try
    RunChecks;
  except
    on e: Exception do
      begin
        Log('EXCEPTION: ' + e.ClassName + ': ' + e.Message);
        AddRow('exception', False, e.ClassName + ': ' + e.Message, 0);
      end;
  end;

  try
    FLog.DrainTo(memoLog);
    Log('stage: render rows');
    RenderRows;
    Log('stage: save result');
    SaveResult;
    Log('stage: pump');
    Application.ProcessMessages;
    Pump(250);
    FLog.DrainTo(memoLog);
    memoLog.SelStart := memoLog.GetTextLen;
    memoLog.SelLength := 0;
    memoLog.ScrollBy(0, memoLog.Lines.Count);
    Application.ProcessMessages;
    Sleep(150);
    Application.ProcessMessages;
    Log('stage: finish');
    FinishRun;
  except
    on e: Exception do
      begin
        Log('EXCEPTION (post): ' + e.ClassName + ': ' + e.Message);
        FBusy := False;
        btnRun.Caption := '重新自检';
        btnRun.Enabled := True;
        if FAuto then
          TimerClose.Enabled := True;
      end;
  end;
end;

procedure TCT2DemoForm.RunChecks;
var
  cfg: TCT2ServiceConfig;
  msg: TPascalString;
  t0: TTimeTick;
  ms: Int64;
  list: TCT2ModelList;
  tr: TCT2TranslateResult;
  br: TCT2BatchResult;
  tk: TCT2TokenizeResult;
  model: TCT2ModelInfo;
  i, okCount, loadedCount: Integer;
  detail, src, dst: string;
  sl: TStringList;
  ok: Boolean;
  checked: Boolean;
begin
  FillChar(FInfo, SizeOf(FInfo), 0);
  Ms := 0;

  { --- 1. service start / attach --- }
  cfg := CT2DefaultServiceConfig('', FBackend, CT2SideFile('_service.log'));
  cfg.ComputeType := 'auto';
  cfg.StartupTimeoutMs := CT2_TIMEOUT_STARTUP_MS;
  FExePath := cfg.ExePath;
  Log('service exe: ' + cfg.ExePath);
  Log('service variant: ' + cfg.VariantLabel + '  backend: ' + cfg.Backend);
  Log('models root: ' + cfg.ModelsRoot);
  Log('service log: ' + cfg.LogFile);
  Log('command line: ' + cfg.CommandLine);
  if FMgr <> nil then
    begin
      if FMgr.StartedByUs then
        FMgr.StopService(12000);
      DisposeObject(FMgr);
      FMgr := nil;
    end;
  FMgr := TCT2ServiceManager.Create(cfg);

  t0 := GetTimeTick;
  ok := FMgr.EnsureRunning(msg);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  AddRow('service_start', ok, string(msg.Text), ms);
  if not ok then
    begin
      AppendOut('服务未能就绪：' + string(msg.Text));
      for i := 2 to C_Check_Count do
        SkipRow(CheckNameByIndex(i));
      Exit;
    end;

  if FClient <> nil then
    DisposeObject(FClient);
  FClient := TCT2Client.Create(cfg.Endpoint, cfg.App);
  if not FClient.Connect(200) then
    begin
      AppendOut('客户端连接失败：' + string(FClient.LastError.Text));
      for i := 2 to C_Check_Count do
        SkipRow(CheckNameByIndex(i));
      Exit;
    end;
  FClient.WaitForApi(CT2_API_INFO, 8000);

  { --- 2. info: backend / device / compute type --- }
  t0 := GetTimeTick;
  FInfo := FClient.Info(CT2_TIMEOUT_INFO_MS);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  ok := FInfo.Ok and (FInfo.Protocol = CT2_PROTOCOL_VERSION) and (FInfo.ModelsLoaded >= 1);
  checked := ok;
  if FBackend = 'cpu' then
    ok := ok and SameText(string(FInfo.Backend.Text), 'cpu');
  if FBackend = 'gpu' then
    ok := ok and FInfo.UsingGPU;
  detail := Format('service=%s version=%s backend=%s device=%s variant=%s requested=%s compute=%s ' +
    'available=[%s] models=%d threads=%dx%d',
    [string(FInfo.Service.Text), string(FInfo.Version.Text), string(FInfo.Backend.Text),
     string(FInfo.Device.Text), string(FInfo.BackendVariant.Text),
     string(FInfo.BackendRequested.Text), string(FInfo.ComputeType.Text),
     JoinStrArray(FInfo.AvailableBackends), FInfo.ModelsLoaded,
     FInfo.InterThreads, FInfo.IntraThreads]);
  AddRow('info_backend', ok, detail, ms);
  AppendOut('【服务与后端信息】');
  AppendOut('  service   : ' + string(FInfo.Service.Text) + ' ' + string(FInfo.Version.Text));
  AppendOut('  ct2 build : ' + string(FInfo.Ct2.Text));
  AppendOut('  backend   : ' + string(FInfo.Backend.Text) + '  (requested=' +
    string(FInfo.BackendRequested.Text) + ', variant=' + string(FInfo.BackendVariant.Text) + ')');
  AppendOut('  device    : ' + string(FInfo.Device.Text) + '   compute_type=' +
    string(FInfo.ComputeType.Text));
  AppendOut('  available : [' + JoinStrArray(FInfo.AvailableBackends) + ']   cuda_device_count=' +
    IntToStr(FInfo.CudaDeviceCount));
  AppendOut('  note      : ' + string(FInfo.BackendNote.Text));
  AppendOut('  endpoint  : ' + string(FInfo.Endpoint.Text) + '   app=' + string(FInfo.App.Text));

  { --- 3. list_models --- }
  t0 := GetTimeTick;
  list := FClient.ListModels;
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  loadedCount := 0;
  detail := '';
  if list.Ok then
    begin
      for i := 0 to list.Count - 1 do
        begin
          model := list.Models[i];
          if model.Loaded then
            Inc(loadedCount);
          if i > 0 then
            detail := detail + '; ';
          detail := detail + string(model.Summary.Text);
        end;
    end
  else
    detail := string(list.ErrorCode.Text) + ': ' + string(list.ErrorMessage.Text);
  ok := list.Ok and (list.Count >= 2) and list.HasDirection('en-zh') and list.HasDirection('zh-en')
    and (loadedCount >= 2);
  AddRow('list_models', ok, detail, ms);
  AppendOut('【模型目录】' + IntToStr(list.Count) + ' 个模型，已加载 ' + IntToStr(loadedCount));
  for i := 0 to list.Count - 1 do
    AppendOut('  - ' + string(list.Models[i].Summary.Text) + '  prefix=' +
      string(list.Models[i].Prefix.Text));

  { --- 4. translate en -> zh (auto) --- }
  src := 'Hello, world! Welcome to CTranslate2 with LingoFuse.';
  t0 := GetTimeTick;
  tr := FClient.Translate(TPascalString(src), 'auto', nil, CT2_TIMEOUT_TRANSLATE_MS);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  ok := tr.Ok and (string(tr.Direction.Text) = 'en-zh') and ContainsHan(string(tr.Text.Text));
  detail := string(tr.Summary.Text) + ' wall=' + IntToStr(ms) + ' ms';
  AddRow('translate_en_zh', ok, detail, ms);
  AppendOut('【英译中 auto】');
  AppendOut('  原句: ' + src);
  AppendOut('  译文: ' + string(tr.Text.Text));
  AppendOut('  模型: ' + string(tr.Model.Text) + ' (' + string(tr.Direction.Text) + ')  tokens ' +
    IntToStr(tr.SourceTokens) + ' -> ' + IntToStr(tr.TargetTokens) +
    '  service_ms=' + FormatFloat('0.0', tr.ElapsedMs));

  { --- 5. translate zh -> en (auto) --- }
  src := '今天天气很好，我们一起去公园散步吧。';
  t0 := GetTimeTick;
  tr := FClient.Translate(TPascalString(src), 'auto', nil, CT2_TIMEOUT_TRANSLATE_MS);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  ok := tr.Ok and (string(tr.Direction.Text) = 'zh-en') and ContainsLatinWord(string(tr.Text.Text));
  detail := string(tr.Summary.Text) + ' wall=' + IntToStr(ms) + ' ms';
  AddRow('translate_zh_en', ok, detail, ms);
  AppendOut('【中译英 auto】');
  AppendOut('  原句: ' + src);
  AppendOut('  译文: ' + string(tr.Text.Text));
  AppendOut('  模型: ' + string(tr.Model.Text) + ' (' + string(tr.Direction.Text) + ')  tokens ' +
    IntToStr(tr.SourceTokens) + ' -> ' + IntToStr(tr.TargetTokens) +
    '  service_ms=' + FormatFloat('0.0', tr.ElapsedMs));

  { --- 6. tokenize --- }
  src := 'CTranslate2 runs translation models behind LingoFuse.';
  t0 := GetTimeTick;
  tk := FClient.Tokenize(TPascalString(src), 'en-zh', CT2_TIMEOUT_FAST_MS);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  detail := Format('model=%s direction=%s prefix=%s tokens=%d',
    [string(tk.Model.Text), string(tk.Direction.Text), string(tk.Prefix.Text), tk.TokenCount]);
  if not tk.Ok then
    detail := string(tk.ErrorCode.Text) + ': ' + string(tk.ErrorMessage.Text);
  ok := tk.Ok and (tk.TokenCount >= 5) and (string(tk.Model.Text) = 'opus-mt-en-zh') and
    (string(tk.Prefix.Text) = '>>cmn_Hans<<');
  AddRow('tokenize', ok, detail, ms);
  AppendOut('【Tokenizer (en-zh)】输入: ' + src);
  AppendOut('  prefix=' + string(tk.Prefix.Text) + '  tokens(' + IntToStr(tk.TokenCount) + '): ' +
    JoinStrArray(tk.Tokens));

  { --- 7. translate_batch --- }
  sl := TStringList.Create;
  try
    sl.Add('The weather is nice today.');
    sl.Add('Please open the window.');
    sl.Add('Knowledge is power.');
    t0 := GetTimeTick;
    br := FClient.TranslateBatch(sl, 'auto', nil, CT2_TIMEOUT_TRANSLATE_MS);
    ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
    ok := br.Ok and (br.Count = 3);
    detail := Format('items=%d wall=%d ms', [br.Count, ms]);
    if br.Ok then
      begin
        for i := 0 to br.Count - 1 do
          begin
            if (Trim(string(br.Items[i].Text.Text)) = '') or
               (string(br.Items[i].Direction.Text) <> 'en-zh') then
              ok := False;
          end;
      end
    else
      detail := string(br.ErrorCode.Text) + ': ' + string(br.ErrorMessage.Text);
    AddRow('translate_batch', ok, detail, ms);
    AppendOut('【批量翻译 3 句 auto】');
    if br.Ok then
      for i := 0 to br.Count - 1 do
        AppendOut('  [' + IntToStr(i + 1) + '] ' + string(sl[i]) + '  =>  ' +
          string(br.Items[i].Text.Text) + '  (' + string(br.Items[i].Model.Text) + ', ' +
          IntToStr(br.Items[i].TargetTokens) + ' tgt tokens)')
    else
      AppendOut('  批量失败: ' + string(br.ErrorCode.Text) + ': ' + string(br.ErrorMessage.Text));
  finally
    sl.Free;
  end;

  { --- 8. negative: unknown model --- }
  t0 := GetTimeTick;
  tr := FClient.Translate(TPascalString('Hello.'), 'no-such-model', nil, CT2_TIMEOUT_FAST_MS);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  ok := (not tr.Ok) and (string(tr.ErrorCode.Text) = 'model_not_found');
  detail := Format('ok=%s code=%s message=%s',
    [BoolWord(tr.Ok), string(tr.ErrorCode.Text), string(tr.ErrorMessage.Text)]);
  AddRow('error_model_not_found', ok, detail, ms);
  AppendOut('【错误路径】model=no-such-model  =>  ok=' + BoolWord(tr.Ok) +
    '  code=' + string(tr.ErrorCode.Text) + '  message=' + string(tr.ErrorMessage.Text));

  { summary row for the screen and log }
  okCount := 0;
  for i := 0 to High(FRows) do
    if FRows[i].Ok then
      Inc(okCount);
  FRunOk := (okCount = C_Check_Count);
  Log(Format('=== summary: %d/%d PASS ===', [okCount, C_Check_Count]));
end;

function CheckNameByIndex(AIndex: Integer): string;
begin
  case AIndex of
    1: Result := 'service_start';
    2: Result := 'info_backend';
    3: Result := 'list_models';
    4: Result := 'translate_en_zh';
    5: Result := 'translate_zh_en';
    6: Result := 'tokenize';
    7: Result := 'translate_batch';
    8: Result := 'error_model_not_found';
  else
    Result := 'check_' + IntToStr(AIndex);
  end;
end;

procedure TCT2DemoForm.RenderRows;
var
  i, okCount: Integer;
  line: string;
begin
  memoChecks.Lines.BeginUpdate;
  try
    memoChecks.Lines.Clear;
    okCount := 0;
    for i := 0 to High(FRows) do
      begin
        if FRows[i].Ok then
          Inc(okCount);
        line := Format('[%s] %-22s %5d ms  %s',
          [IfThen(FRows[i].Ok, 'PASS', 'FAIL'), FRows[i].Name, FRows[i].Ms, FRows[i].Detail]);
        memoChecks.Lines.Add(line);
      end;
    memoChecks.Lines.Add('');
    memoChecks.Lines.Add(Format('合计 %d/%d PASS   backend=%s   exe=%s',
      [okCount, C_Check_Count, FBackend, ExtractFileName(FExePath)]));
  finally
    memoChecks.Lines.EndUpdate;
  end;

  memoOut.Lines.BeginUpdate;
  try
    memoOut.Lines.Clear;
    if Trim(FOutText) <> '' then
      memoOut.Lines.Text := FOutText
    else
      memoOut.Lines.Add('（暂无输出）');
  finally
    memoOut.Lines.EndUpdate;
  end;
end;

procedure TCT2DemoForm.SaveResult;
var
  root, svc, checks, item: TZ_JsonObject;
  arr: TZ_JsonArray;
  i, okCount: Integer;
  bytes: TBytes;
  okFile: Boolean;
begin
  okCount := 0;
  for i := 0 to High(FRows) do
    if FRows[i].Ok then
      Inc(okCount);
  root := TZ_JsonObject.Create;
  try
    root.S['demo'] := C_Demo_Name;
    root.S['time'] := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
    root.S['backend_choice'] := FBackend;
    root.S['exe'] := FExePath;
    root.B['all_pass'] := (okCount = C_Check_Count);
    root.I['passed'] := okCount;
    root.I['total'] := C_Check_Count;
    svc := root.O['service'];
    svc.B['ok'] := FInfo.Ok;
    svc.S['service'] := FInfo.Service.Text;
    svc.S['version'] := FInfo.Version.Text;
    svc.S['ct2'] := FInfo.Ct2.Text;
    svc.S['backend'] := FInfo.Backend.Text;
    svc.S['backend_variant'] := FInfo.BackendVariant.Text;
    svc.S['backend_requested'] := FInfo.BackendRequested.Text;
    svc.S['backend_note'] := FInfo.BackendNote.Text;
    svc.S['device'] := FInfo.Device.Text;
    svc.S['compute_type'] := FInfo.ComputeType.Text;
    svc.S['available_backends'] := JoinStrArray(FInfo.AvailableBackends);
    svc.I['cuda_device_count'] := FInfo.CudaDeviceCount;
    svc.I['models_loaded'] := FInfo.ModelsLoaded;
    svc.S['endpoint'] := FInfo.Endpoint.Text;
    svc.S['app'] := FInfo.App.Text;
    checks := root.O['checks'];
    arr := checks.A['items'];
    for i := 0 to High(FRows) do
      begin
        item := arr.AddObject;
        item.B['ok'] := FRows[i].Ok;
        item.S['name'] := FRows[i].Name;
        item.I64['ms'] := FRows[i].Ms;
        item.S['detail'] := FRows[i].Detail;
      end;
    root.S['output'] := FOutText;
    Log('save: json fields built');
    bytes := CT2JsonBytes(root);
    Log('save: json bytes=' + IntToStr(Length(bytes)));
    okFile := CT2WriteFileBytes(CT2SideFile('_result.json'), bytes);
    if okFile then
      Log('result written: ' + CT2SideFile('_result.json'))
    else
      Log('WARN: cannot write ' + CT2SideFile('_result.json'));
  finally
    DisposeObject(root);
  end;
end;

procedure TCT2DemoForm.FinishRun;
var
  okCount, i: Integer;
  shotDetail: string;
  shotOk: Boolean;
begin
  FLog.DrainTo(memoLog);
  okCount := 0;
  for i := 0 to High(FRows) do
    if FRows[i].Ok then
      Inc(okCount);
  FRunOk := (okCount = C_Check_Count);
  if FRunOk then
    lblStatus.Caption := Format('自检完成：%d/%d PASS  后端=%s', [okCount, C_Check_Count, FBackend])
  else
    lblStatus.Caption := Format('自检完成：%d/%d PASS  后端=%s（详见检查表）', [okCount, C_Check_Count, FBackend]);
  Log(lblStatus.Caption);
  Application.ProcessMessages;
  Sleep(120);
  Application.ProcessMessages;
  shotOk := CT2CaptureForm(Self, CT2SideFile('_screen.png'), shotDetail);
  Log('screenshot: ' + BoolWord(shotOk) + ' ' + shotDetail + ' -> ' + CT2SideFile('_screen.png'));
  FLog.DrainTo(memoLog);
  FBusy := False;
  btnRun.Caption := '重新自检';
  btnRun.Enabled := True;
  if FAuto then
    TimerClose.Enabled := True;
end;

end.
