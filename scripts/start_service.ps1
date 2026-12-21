param(
    [ValidateSet('auto', 'cpu', 'gpu')]
    [string]$Backend = 'auto',
    [string]$Endpoint = 'ipc:ct2',
    [string]$App = 'CT2',
    [string]$Deploy = (Join-Path (Split-Path $PSScriptRoot -Parent) 'deploy'),
    [string]$Models = '',
    [ValidateSet('auto', 'int8', 'int8_float16', 'float16', 'float32')]
    [string]$ComputeType = 'auto',
    [int]$GpuIndex = 0,
    [int]$InterThreads = 2,
    [int]$IntraThreads = 4,
    [switch]$Foreground
)

# Select the backend variant directory:
#   cpu  -> deploy\cpu\ct2_lf_service.exe with --backend cpu
#   gpu  -> deploy\gpu\ct2_lf_service.exe with --backend gpu (exit 7 when no CUDA)
#   auto -> prefer deploy\gpu when present, launch it with --backend auto so a
#           machine without an NVIDIA GPU still falls back to CPU/Ruy
$variant = $Backend
if ($Backend -eq 'auto') {
    if (Test-Path -LiteralPath (Join-Path $Deploy 'gpu\ct2_lf_service.exe')) { $variant = 'gpu' } else { $variant = 'cpu' }
}
$variantDir = Join-Path $Deploy $variant
$exe = Join-Path $variantDir 'ct2_lf_service.exe'
if (-not (Test-Path -LiteralPath $exe)) {
    throw "service exe not found: $exe (deploy the $variant variant, see docs\MODEL_DEPLOYMENT.md)"
}
if (-not $Models) { $Models = Join-Path $Deploy 'models' }

$argsList = @('--endpoint', $Endpoint, '--app', $App, '--models', $Models,
              '--backend', $Backend, '--compute-type', $ComputeType, '--gpu-index', "$GpuIndex",
              '--inter-threads', "$InterThreads", '--intra-threads', "$IntraThreads")

if ($Foreground) {
    & $exe @argsList
    exit $LASTEXITCODE
}

$logDir = Join-Path $Deploy 'logs'
if (-not (Test-Path -LiteralPath $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
$outLog = Join-Path $logDir "ct2_lf_service.$variant.out.log"
$errLog = Join-Path $logDir "ct2_lf_service.$variant.err.log"
$p = Start-Process -FilePath $exe -ArgumentList $argsList -WorkingDirectory $variantDir `
    -RedirectStandardOutput $outLog -RedirectStandardError $errLog -PassThru -WindowStyle Hidden
Write-Output "started pid=$($p.Id) variant=$variant backend=$Backend compute=$ComputeType endpoint=$Endpoint app=$App"
Write-Output "logs: $outLog / $errLog"