program _1499_CTranslate2_LCL;

{ Demo 1499 - CTranslate2 x LingoFuse translation service self check
  (LCL version of the Q porting series).

  Eight checks, in deployment order:
    1. service_start        ct2_lf_service.exe launched/attached via CTranslate2.Service.Manager
    2. info_backend         backend / device / compute type reported by the service
    3. list_models          opus-mt-en-zh and opus-mt-zh-en loaded
    4. translate_en_zh      auto model picks en-zh and returns Chinese
    5. translate_zh_en      auto model picks zh-en and returns English
    6. tokenize             SentencePiece tokens + >>cmn_Hans<< prefix
    7. translate_batch      three sentences in one batch call
    8. error_model_not_found  unknown model yields ok=false / model_not_found

  Service layout beside the exe (Binary folder):
    gpu\ct2_lf_service.exe   CUDA 12.6 build (auto falls back to CPU)
    cpu\ct2_lf_service.exe   CPU/Ruy build
    models\opus-mt-en-zh, models\opus-mt-zh-en

  Command line:
    --auto                         run everything, write <exe>_result.json,
                                   <exe>_run.log, <exe>_service.log, <exe>_screen.png, exit
    --backend=cpu|gpu|auto         preselect the backend radio }

{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  SysUtils, Classes, Interfaces, Forms,
  _1499_CTranslate2_LCLForm;

var
  Path, Msg: string;
begin
  Path := ExtractFilePath(ParamStr(0)) + '_1499_CTranslate2_LCL_boot_error.txt';
  if FileExists(Path) then
    try
      DeleteFile(Path);
    except
    end;

  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'CTranslate2 1499 自检台';
  try
    Application.CreateForm(TCT2DemoForm, CT2DemoForm);
    Application.Run;
  except
    on e: Exception do
      begin
        try
          with TFileStream.Create(Path, fmCreate) do
            try
              Msg := e.ClassName + ': ' + e.Message + #13#10;
              WriteBuffer(Msg[1], Length(Msg));
            finally
              Free;
            end;
        except
        end;
      end;
  end;
end.