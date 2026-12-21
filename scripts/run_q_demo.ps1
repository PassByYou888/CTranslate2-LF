param(
    [ValidateSet('auto', 'cpu', 'gpu')]
    [string]$Backend = 'auto',
    [string]$DemoDir = 'Q:\CTranslate2Pascal_Demo',
    [int]$TimeoutSec = 180,
    [switch]$NoAuto
)

# Launch the Lazarus/FPC demo (_1499_CTranslate2_LCL.exe) placed under
# Q:\CTranslate2Pascal_Demo\Binary. The demo starts its own ct2_lf_service from
# Binary\gpu (preferred) or Binary\cpu, runs eight checks, writes
# _result.json / _run.log / _service.log / _screen.png and closes itself.
#
# ProcessStartInfo with UseShellExecute=$false is used on purpose: Start-Process
# on an exe located on a mapped network drive (Q:\) goes through ShellExecute
# and raises the Windows "Open File - Security Warning" dialog, which blocks
# unattended runs until a human clicks Run.
$exe = Join-Path $DemoDir 'Binary\_1499_CTranslate2_LCL.exe'
if (-not (Test-Path -LiteralPath $exe)) {
    throw "demo exe not found: $exe (build _1499_CTranslate2_LCL.lpi with lazbuild first)"
}

$argList = @("--backend=$Backend")
if (-not $NoAuto) { $argList += '--auto' }

$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.Arguments = ($argList -join ' ')
$psi.WorkingDirectory = Split-Path $exe -Parent
$psi.UseShellExecute = $false
$proc = [System.Diagnostics.Process]::Start($psi)
if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
    try { $proc.Kill() } catch {}
    throw "demo did not exit within $TimeoutSec s (pid $($proc.Id))"
}

$base = Join-Path $DemoDir 'Binary\_1499_CTranslate2_LCL'
$resultFile = $base + '_result.json'
Write-Output "demo exit=$($proc.ExitCode) result=$resultFile"
if (Test-Path -LiteralPath $resultFile) {
    Get-Content -LiteralPath $resultFile -Encoding UTF8 -Raw
}
exit $proc.ExitCode