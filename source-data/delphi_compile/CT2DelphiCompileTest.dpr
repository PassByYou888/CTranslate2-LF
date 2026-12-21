program CT2DelphiCompileTest;
{$APPTYPE CONSOLE}
uses
  System.SysUtils,
  CTranslate2.Types, CTranslate2.Json, CTranslate2.Protocol,
  CTranslate2.Client, CTranslate2.Service.Manager;
begin
  WriteLn(CT2_SERVICE_VERSION, ' ', CT2_DEFAULT_ENDPOINT, ' ', CT2_BACKEND_AUTO);
end.