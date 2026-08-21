param(
    [string]$Device = 'vm',
    [switch]$OpenReport,
    [switch]$FailFast
)
$ErrorActionPreference = 'Continue'
function cGreen  { Write-Host @args -ForegroundColor Green  }
function cRed    { Write-Host @args -ForegroundColor Red    }
function cYellow { Write-Host @args -ForegroundColor Yellow }
function cCyan   { Write-Host @args -ForegroundColor Cyan   }
function cWhite  { Write-Host @args -ForegroundColor White  }
$timestamp  = Get-Date -Format 'yyyyMMdd_HHmmss'
$reportDir  = 'test\reports\views'
$mdReport   = "$reportDir\views_report_$timestamp.md"
$htmlReport = "$reportDir\views_report_$timestamp.html"
$jsonReport = "$reportDir\views_report_$timestamp.json"
$rawLog     = "$reportDir\views_raw_$timestamp.txt"
if (-not (Test-Path $reportDir)) { New-Item -ItemType Directory -Path $reportDir -Force | Out-Null }
Write-Host '' ; Write-Host '  VALIDACION DE VISTAS - FUTBOL MANAGER' -ForegroundColor Cyan
Write-Host "  Fecha  : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -ForegroundColor White
Write-Host "  Device : $Device" -ForegroundColor White ; Write-Host ''
$flutterArgs = @('test', 'test/all_views_validation_test.dart', '--reporter', 'expanded')
if ($Device -eq 'android') {
    $devOut = flutter devices 2>&1 | Out-String
    if ($devOut -match 'emulator-(\d+)') { $deviceId = "emulator-$($Matches[1])"; Write-Host "  Emulador: $deviceId" -ForegroundColor White; $flutterArgs += @('-d', $deviceId) }
    else { Write-Host '  AVISO: Sin emulador Android. Usando VM.' -ForegroundColor Yellow }
} elseif ($Device -eq 'chrome') { $flutterArgs += @('-d', 'chrome') }
if ($FailFast) { $flutterArgs += '--fail-fast' }
Write-Host '  Ejecutando tests...' -ForegroundColor Yellow
$startTime = Get-Date
$rawOutput = & flutter @flutterArgs 2>&1
$exitCode  = $LASTEXITCODE
$rawOutput | Out-File -FilePath $rawLog -Encoding utf8
$duration  = ((Get-Date) - $startTime).TotalSeconds
$totalOut  = $rawOutput | Out-String
$passedCount = 0; $failedCount = 0; $skippedCount = 0
if ($totalOut -match '(\d+) passed')  { $passedCount  = [int]$Matches[1] }
if ($totalOut -match '(\d+) failed')  { $failedCount  = [int]$Matches[1] }
if ($totalOut -match '(\d+) skipped') { $skippedCount = [int]$Matches[1] }
$totalCount = $passedCount + $failedCount + $skippedCount
Write-Host '' ; if ($passedCount -gt 0) { Write-Host "  OK  Pasados : $passedCount" -ForegroundColor Green }
if ($failedCount -gt 0)  { Write-Host "  XX  Fallidos: $failedCount" -ForegroundColor Red }
Write-Host "  Duracion : $([math]::Round($duration,1))s" -ForegroundColor White
Write-Host '' ; $rawOutput | ForEach-Object { Write-Host $_ } ; Write-Host ''
$failureDetails = @()
$lines = $rawOutput -split "\
"; $inFail = $false; $failBuf = @(); $failName = ''
foreach ($line in $lines) { $t = $line.Trim()
    if ($t -match '\[E\]$') { if ($inFail -and $failName -ne '') { $failureDetails += @{name=$failName;details=($failBuf -join "\
").Trim()} }; $failName = $t -replace '\[E\]','' -replace '^\s+|\s+$',''; $failBuf = @(); $inFail = $true } elseif ($inFail) { $failBuf += $t } }
if ($inFail -and $failName -ne '') { $failureDetails += @{name=$failName;details=($failBuf -join "\
").Trim()} }
$sc = if ($failedCount -eq 0) { '#22c55e' } else { '#ef4444' }
$sl = if ($failedCount -eq 0) { 'TODOS LOS TESTS PASARON' } else { "HAY $failedCount TEST(S) FALLIDO(S)" }
$re = [System.Net.WebUtility]::HtmlEncode(($rawOutput | Out-String))
$html = "<!DOCTYPE html><html><head><meta charset='UTF-8'><title>Reporte Vistas</title><style>body{font-family:Segoe UI,Arial;background:#0f172a;color:#e2e8f0;padding:20px}h1{color:#38bdf8}.status{padding:12px 18px;border-radius:8px;font-weight:bold;background:${sc}22;border:2px solid $sc;color:$sc;margin:16px 0}.cards{display:flex;gap:12px;flex-wrap:wrap;margin:16px 0}.card{background:#1e293b;border-radius:8px;padding:14px 20px;text-align:center}.num{font-size:1.8em;font-weight:900}.lbl{font-size:.8em;color:#94a3b8}.rawlog{background:#0a0f1e;border:1px solid #334155;border-radius:6px;padding:12px;font-family:monospace;font-size:.72em;white-space:pre-wrap;max-height:350px;overflow-y:auto;color:#94a3b8}details summary{cursor:pointer;color:#38bdf8;margin:16px 0 8px}</style></head><body><h1>Reporte Validacion de Vistas</h1><div class='status'>$sl</div><div class='cards'><div class='card'><div class='num' style='color:#22c55e'>$passedCount</div><div class='lbl'>Pasados</div></div><div class='card'><div class='num' style='color:#ef4444'>$failedCount</div><div class='lbl'>Fallidos</div></div><div class='card'><div class='num' style='color:#38bdf8'>$totalCount</div><div class='lbl'>Total</div></div><div class='card'><div class='num' style='color:#38bdf8'>$([math]::Round($duration,1))s</div><div class='lbl'>Duracion</div></div></div><details><summary>Ver log completo</summary><div class='rawlog'>$re</div></details><p style='color:#475569;font-size:.8em'>Device: $Device</p></body></html>"
$html | Out-File -FilePath $htmlReport -Encoding utf8
$md = "# Reporte Vistas\
\
**Estado:** $sl\
**Fecha:** $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')\
**Duracion:** $([math]::Round($duration,1))s\
\
| OK | $passedCount | XX | $failedCount | Total | $totalCount |\
"
$md | Out-File -FilePath $mdReport -Encoding utf8
@{timestamp=(Get-Date -Format 'yyyy-MM-dd HH:mm:ss');device=$Device;duration_s=[math]::Round($duration,1);passed=$passedCount;failed=$failedCount;skipped=$skippedCount;total=$totalCount;success=($failedCount -eq 0)} | ConvertTo-Json -Depth 3 | Out-File -FilePath $jsonReport -Encoding utf8
Write-Host "  Reporte HTML: $htmlReport" -ForegroundColor Cyan
if ($OpenReport -and (Test-Path $htmlReport)) { Start-Process $htmlReport }
if ($failedCount -gt 0) { Write-Host "  $failedCount test(s) fallido(s). Ver: $htmlReport" -ForegroundColor Red; exit 1 }
else { Write-Host '  Todos los tests de vistas pasaron.' -ForegroundColor Green; exit 0 }
