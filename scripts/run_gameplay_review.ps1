#!/usr/bin/env pwsh
# ═══════════════════════════════════════════════════════════════════════════
#  🎮 RUN GAMEPLAY REVIEW TEST — Revisión Completa de Jugabilidad
# ═══════════════════════════════════════════════════════════════════════════
#
#  Ejecuta el test de revisión de jugabilidad en el dispositivo disponible.
#  Verifica partidos, jugadores, liga y UI de gameplay.
#
#  Uso:
#    .\scripts\run_gameplay_review.ps1
#    .\scripts\run_gameplay_review.ps1 -Device chrome
#    .\scripts\run_gameplay_review.ps1 -Device emulator-5554
# ═══════════════════════════════════════════════════════════════════════════

param(
    [string]$Device = ""
)

$ErrorActionPreference = "Continue"

Write-Host ""
Write-Host "╔══════════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║   🎮  GAMEPLAY REVIEW TEST — Futbol Manager                      ║" -ForegroundColor Cyan
Write-Host "╚══════════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan
Write-Host ""

# Detectar dispositivo si no se especificó
if ($Device -eq "") {
    Write-Host "🔍 Detectando dispositivo disponible..." -ForegroundColor Yellow
    $devicesOutput = flutter devices 2>&1
    
    if ($devicesOutput -match "chrome") {
        $Device = "chrome"
        Write-Host "  ✅ Chrome detectado" -ForegroundColor Green
    } elseif ($devicesOutput -match "emulator-(\d+)") {
        $Device = $Matches[0]
        Write-Host "  ✅ Emulador detectado: $Device" -ForegroundColor Green
    } elseif ($devicesOutput -match "(\w{8,})") {
        $Device = $Matches[0]
        Write-Host "  ✅ Dispositivo detectado: $Device" -ForegroundColor Green
    } else {
        Write-Host "  ⚠️  No se detectó dispositivo automáticamente" -ForegroundColor Yellow
        Write-Host "  Intenta: .\scripts\run_gameplay_review.ps1 -Device chrome" -ForegroundColor Yellow
        Write-Host ""
        flutter devices
        exit 1
    }
}

Write-Host ""
Write-Host "📱 Dispositivo: $Device" -ForegroundColor Cyan
Write-Host "🧪 Test: integration_test/gameplay_review_test.dart" -ForegroundColor Cyan
Write-Host "⏱️  Duración estimada: 8-15 minutos" -ForegroundColor Cyan
Write-Host ""
Write-Host "─────────────────────────────────────────────────────────────────" -ForegroundColor DarkGray
Write-Host "Iniciando test..." -ForegroundColor White
Write-Host "─────────────────────────────────────────────────────────────────" -ForegroundColor DarkGray
Write-Host ""

$startTime = Get-Date

flutter test integration_test/gameplay_review_test.dart -d $Device --reporter=expanded 2>&1

$exitCode = $LASTEXITCODE
$duration = (Get-Date) - $startTime

Write-Host ""
Write-Host "─────────────────────────────────────────────────────────────────" -ForegroundColor DarkGray
Write-Host "⏱️  Duración total: $([math]::Floor($duration.TotalMinutes))m $($duration.Seconds % 60)s" -ForegroundColor Cyan

if ($exitCode -eq 0) {
    Write-Host "✅ TEST COMPLETADO EXITOSAMENTE" -ForegroundColor Green
} else {
    Write-Host "❌ TEST FALLÓ (código $exitCode)" -ForegroundColor Red
    Write-Host "   Revisa el reporte de jugabilidad arriba para ver los bugs detectados." -ForegroundColor Yellow
}

Write-Host "─────────────────────────────────────────────────────────────────" -ForegroundColor DarkGray
Write-Host ""

exit $exitCode
