#!/usr/bin/env pwsh
# ═══════════════════════════════════════════════════════════════════════════
# Script para ejecutar tests E2E con Flutter Widget Tests
# ═══════════════════════════════════════════════════════════════════════════

param(
    [switch]$BugHunting,         # Ejecutar solo tests de bug hunting
    [switch]$Verbose,            # Mostrar output detallado
    [switch]$Coverage            # Generar reporte de cobertura
)

Write-Host "═══════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "🧪 EJECUTANDO TESTS E2E - FLUTTER WIDGET TESTS" -ForegroundColor Cyan
Write-Host "═══════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

# Verificar que Flutter esté instalado
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    Write-Host "❌ ERROR: Flutter no está instalado o no está en PATH" -ForegroundColor Red
    exit 1
}

# Limpiar builds anteriores
Write-Host "🧹 Limpiando builds anteriores..." -ForegroundColor Yellow
flutter clean | Out-Null
flutter pub get | Out-Null

Write-Host "✅ Dependencias actualizadas`n" -ForegroundColor Green

# Determinar qué tests ejecutar
$testFiles = @()
if ($BugHunting) {
    Write-Host "🐛 Modo: Bug Hunting (detección específica de bugs)" -ForegroundColor Magenta
    $testFiles += "integration_test/bug_hunting_test.dart"
} else {
    Write-Host "🎯 Modo: Tests E2E completos" -ForegroundColor Magenta
    $testFiles += "integration_test/app_e2e_test.dart"
    $testFiles += "integration_test/bug_hunting_test.dart"
}


Write-Host ""

# Ejecutar tests
foreach ($testFile in $testFiles) {
    if (Test-Path $testFile) {
        Write-Host "▶️  Ejecutando: $testFile" -ForegroundColor White
        Write-Host "───────────────────────────────────────────────────" -ForegroundColor DarkGray
        
        $startTime = Get-Date
        
        if ($Verbose) {
            flutter test $testFile --verbose
        } else {
            flutter test $testFile
        }
        
        $duration = (Get-Date) - $startTime
        $exitCode = $LASTEXITCODE
        
        Write-Host "───────────────────────────────────────────────────" -ForegroundColor DarkGray
        
        if ($exitCode -eq 0) {
            Write-Host "✅ PASADO en $($duration.TotalSeconds.ToString('F2'))s`n" -ForegroundColor Green
        } else {
            Write-Host "❌ FALLIDO en $($duration.TotalSeconds.ToString('F2'))s`n" -ForegroundColor Red
        }
    } else {
        Write-Host "⚠️  Archivo no encontrado: $testFile" -ForegroundColor Yellow
    }
}

# Generar reporte de cobertura si se solicita
if ($Coverage) {
    Write-Host "`n📊 Generando reporte de cobertura..." -ForegroundColor Cyan
    flutter test --coverage
    
    if (Get-Command genhtml -ErrorAction SilentlyContinue) {
        genhtml coverage/lcov.info -o coverage/html
        Write-Host "✅ Reporte HTML generado en: coverage/html/index.html" -ForegroundColor Green
    } else {
        Write-Host "⚠️  'genhtml' no instalado. Instalar lcov para reportes HTML" -ForegroundColor Yellow
    }
}

Write-Host ""
Write-Host "═══════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "✅ TESTS E2E COMPLETADOS" -ForegroundColor Cyan
Write-Host "═══════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""
Write-Host "💡 Comandos útiles:" -ForegroundColor Yellow
Write-Host "   - Solo bug hunting:    .\scripts\run_e2e_tests.ps1 -BugHunting" -ForegroundColor White
Write-Host "   - Con cobertura:       .\scripts\run_e2e_tests.ps1 -Coverage" -ForegroundColor White
Write-Host "   - Dispositivo Android: .\scripts\run_e2e_tests.ps1 -Device android" -ForegroundColor White
Write-Host "   - Modo verbose:        .\scripts\run_e2e_tests.ps1 -Verbose" -ForegroundColor White
Write-Host ""
