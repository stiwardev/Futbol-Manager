#!/usr/bin/env pwsh
# ═══════════════════════════════════════════════════════════════════════════
# Script para ejecutar simulación de jugador real
# ═══════════════════════════════════════════════════════════════════════════
#
# Este script simula a un jugador real navegando por todas las vistas del juego
# y detecta bugs, crashes y problemas de UX.
#

Write-Host "╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║    🎮 SIMULACIÓN DE JUGADOR REAL - FUTBOL MANAGER             ║" -ForegroundColor Cyan
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan
Write-Host ""
Write-Host "🎯 Este test va a simular a una persona jugando tu juego..." -ForegroundColor Yellow
Write-Host "   Se van a probar TODAS las vistas y funcionalidades" -ForegroundColor Gray
Write-Host ""
Write-Host "⏱️  Esto puede tomar unos minutos..." -ForegroundColor Yellow
Write-Host ""

flutter test test/real_player_simulation_test.dart --reporter expanded

$exitCode = $LASTEXITCODE

Write-Host ""
if ($exitCode -eq 0) {
    Write-Host "✅ Simulación completada" -ForegroundColor Green
    Write-Host ""
    Write-Host "📄 Revisa el reporte generado en:" -ForegroundColor Cyan
    Write-Host "   test/reports/player_simulation_*.txt" -ForegroundColor Gray
} else {
    Write-Host "⚠️  Simulación completada con errores" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "📄 Revisa el reporte para ver todos los bugs encontrados" -ForegroundColor Cyan
    Write-Host "   test/reports/player_simulation_*.txt" -ForegroundColor Gray
}

Write-Host ""
exit $exitCode
