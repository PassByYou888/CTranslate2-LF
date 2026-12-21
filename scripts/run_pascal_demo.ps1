# Legacy C++ JSON client demo (ct2lf_client.exe --mode demo) kept for API
# regression checks; the GUI Pascal/Lazarus demo lives in Q:\CTranslate2Pascal_Demo
# and is launched by scripts\run_q_demo.ps1.
param(
    [string]$Endpoint = 'ipc:ct2',
    [string]$App = 'CT2',
    [string]$Deploy = (Join-Path (Split-Path $PSScriptRoot -Parent) 'deploy'),
    [string]$Mode = 'demo'
)

$exe = Join-Path $Deploy 'ct2lf_client.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw "client exe not found: $exe" }
$outFile = Join-Path $Deploy "ct2lf_client_$Mode.out"
$cmd = "chcp 65001>nul & `"$exe`" --endpoint $Endpoint --app $App --mode $Mode > `"$outFile`" 2>&1"
$rc = (Start-Process -FilePath 'cmd.exe' -ArgumentList '/c', $cmd -WorkingDirectory $Deploy -Wait -PassThru).ExitCode
Write-Output "client exit=$rc output=$outFile"
Get-Content -LiteralPath $outFile -Encoding UTF8
exit $rc