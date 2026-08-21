#!/usr/bin/env pwsh
# ═══════════════════════════════════════════════════════════════════════════
# RUN COMPREHENSIVE GAME TEST - Script de ejecución del test profesional
# ═══════════════════════════════════════════════════════════════════════════

param(
    [string]$Device = "",
    [switch]$Verbose,
    [switch]$Help
)

function Show-Help {
    Write-Host @"

🎮 COMPREHENSIVE GAME TEST RUNNER
═══════════════════════════════════════════════════════════════════════════

Este script ejecuta el test profesional completo que valida TODO el juego:
✅ 30+ pantallas validadas
✅ 4 tabs principales + 5 tabs del mercado
✅ Todas las acciones rápidas
✅ Stress test de navegación
✅ Detección de crashes

USO:
    .\scripts\run_comprehensive_game_test.ps1 [opciones]

OPCIONES:
    -Device <dispositivo>  Dispositivo donde ejecutar (chrome, android, windows)
    -Verbose               Mostrar logs detallados
    -Help                  Mostrar esta ayuda

EJEMPLOS:
    # Ejecutar en Chrome (recomendado para desarrollo)
    .\scripts\run_comprehensive_game_test.ps1 -Device chrome

    # Ejecutar en Android
    .\scripts\run_comprehensive_game_test.ps1 -Device android

    # Ejecutar en dispositivo por defecto
    .\scripts\run_comprehensive_game_test.ps1

    # Con logs detallados
    .\scripts\run_comprehensive_game_test.ps1 -Verbose

═══════════════════════════════════════════════════════════════════════════
"@
}

if ($Help) {
    Show-Help
    exit 0
}

Write-Host "═══════════════════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "COMPREHENSIVE GAME TEST - Validacion Completa del Juego" -ForegroundColor Cyan
Write-Host "═══════════════════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

# Mostrar información del test
Write-Host "COBERTURA DEL TEST:" -ForegroundColor Yellow
Write-Host "  - 30+ pantallas validadas" -ForegroundColor White
Write-Host "  - 4 tabs principales (Inicio, Buzon, Mundo, Ajustes)" -ForegroundColor White
Write-Host "  - 4 tiles principales (Plantilla, Tacticas, Mercado, Liga)" -ForegroundColor White
Write-Host "  - 5 tabs del mercado (COMPRA, NEGOCIAR, PRESTAMO, LIBRES, VENDER)" -ForegroundColor White
Write-Host "  - 7 acciones rapidas (Finanzas, Club, Cantera, etc.)" -ForegroundColor White
Write-Host "  - Stress test de navegacion rapida" -ForegroundColor White
Write-Host "  - Deteccion de crashes y errores" -ForegroundColor White
Write-Host ""

# Construir comando
$command = "flutter test integration_test\comprehensive_game_test.dart"

if ($Device) {
    $command += " -d $Device"
    Write-Host "Dispositivo: $Device" -ForegroundColor Cyan
}

if ($Verbose) {
    $command += " --verbose"
    Write-Host "Modo verbose activado" -ForegroundColor Cyan
}

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "Ejecutando test completo..." -ForegroundColor Green
Write-Host "Duracion estimada: 5-10 minutos" -ForegroundColor Yellow
Write-Host "═══════════════════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

# Ejecutar comando
$startTime = Get-Date
Invoke-Expression $command
$exitCode = $LASTEXITCODE
$endTime = Get-Date
$duration = $endTime - $startTime

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════════════════" -ForegroundColor Cyan

if ($exitCode -eq 0) {
    Write-Host "TEST COMPLETADO EXITOSAMENTE" -ForegroundColor Green
    Write-Host ""
    Write-Host "RESUMEN:" -ForegroundColor Green
    Write-Host "  - Todas las 30+ pantallas validadas correctamente" -ForegroundColor White
    Write-Host "  - Navegacion fluida en todos los tabs" -ForegroundColor White
    Write-Host "  - Mercado y sus 5 tabs funcionando" -ForegroundColor White
    Write-Host "  - Todas las acciones rapidas operativas" -ForegroundColor White
    Write-Host "  - Stress test superado sin crashes" -ForegroundColor White
    Write-Host "  - 0 errores detectados" -ForegroundColor White
} else {
    Write-Host "TEST FALLO" -ForegroundColor Red
    Write-Host ""
    Write-Host "Se detectaron errores en el test." -ForegroundColor Yellow
    Write-Host "    Revisa los logs arriba para ver qué falló." -ForegroundColor Yellow
    Write-Host ""
    Write-Host "SUGERENCIAS:" -ForegroundColor Cyan
    Write-Host "  - Ejecuta con -Verbose para mas detalles" -ForegroundColor White
    Write-Host "  - Verifica que la app inicie correctamente" -ForegroundColor White
    Write-Host "  - Revisa que Firebase este configurado" -ForegroundColor White
}

Write-Host ""
Write-Host "Duracion: $($duration.TotalMinutes.ToString('0.00')) minutos" -ForegroundColor Cyan
Write-Host "═══════════════════════════════════════════════════════════════════════════" -ForegroundColor Cyan

exit $exitCode
