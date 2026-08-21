#!/usr/bin/env pwsh
# ═══════════════════════════════════════════════════════════════════════════
# Script para ejecutar Golden Tests con reporte detallado
# ═══════════════════════════════════════════════════════════════════════════
#
# Este script ejecuta los golden tests y genera un reporte de las diferencias
# visuales encontradas.
#
# Uso:
#   .\scripts\run_golden_tests.ps1                  # Correr todos
#   .\scripts\run_golden_tests.ps1 dashboard        # Correr solo dashboard
#

param(
    [string]$TestFile = ""
)

Write-Host "╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║           EJECUTAR GOLDEN TESTS                                ║" -ForegroundColor Cyan
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan
Write-Host ""

if ($TestFile -eq "") {
    Write-Host "🧪 Ejecutando TODOS los golden tests..." -ForegroundColor Yellow
    Write-Host ""
    
    flutter test test/golden/
    
} else {
    Write-Host "🧪 Ejecutando golden tests de: $TestFile" -ForegroundColor Yellow
    Write-Host ""
    
    $testPath = "test/golden/${TestFile}_golden_test.dart"
    
    if (Test-Path $testPath) {
        flutter test $testPath
    } else {
        Write-Host "❌ Error: No se encontró el archivo de test: $testPath" -ForegroundColor Red
        Write-Host ""
        Write-Host "Archivos disponibles:" -ForegroundColor Yellow
        Get-ChildItem test/golden/*_golden_test.dart -ErrorAction SilentlyContinue | ForEach-Object {
            Write-Host "  - $($_.Name)" -ForegroundColor Gray
        }
        exit 1
    }
}

$exitCode = $LASTEXITCODE

Write-Host ""
if ($exitCode -eq 0) {
    Write-Host "✅ Todos los golden tests pasaron correctamente" -ForegroundColor Green
    Write-Host ""
    Write-Host "La apariencia visual de tu app es consistente 🎨" -ForegroundColor Cyan
} else {
    Write-Host "❌ Algunos golden tests fallaron" -ForegroundColor Red
    Write-Host ""
    Write-Host "Posibles causas:" -ForegroundColor Yellow
    Write-Host "  1. Cambios visuales no intencionados en la UI" -ForegroundColor Gray
    Write-Host "  2. Cambios intencionales que no actualizaste" -ForegroundColor Gray
    Write-Host ""
    Write-Host "Próximos pasos:" -ForegroundColor Cyan
    Write-Host "  - Revisa las diferencias en: test/failures/" -ForegroundColor Gray
    Write-Host "  - Si los cambios son correctos: .\scripts\update_goldens.ps1" -ForegroundColor Gray
    Write-Host "  - Si son bugs: corrige el código y vuelve a probar" -ForegroundColor Gray
}

Write-Host ""
exit $exitCode
