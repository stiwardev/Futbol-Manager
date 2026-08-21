#!/usr/bin/env pwsh
# ═══════════════════════════════════════════════════════════════════════════
# Script para actualizar Golden Test Files
# ═══════════════════════════════════════════════════════════════════════════
#
# Este script regenera todas las imágenes de referencia de los golden tests.
# Úsalo cuando:
# - Hagas cambios visuales intencionales en la UI
# - Añadas nuevos golden tests
# - Los tests fallen por cambios visuales que quieres aceptar
#
# Uso:
#   .\scripts\update_goldens.ps1                    # Actualizar todos
#   .\scripts\update_goldens.ps1 dashboard          # Actualizar solo dashboard
#

param(
    [string]$TestFile = ""
)

Write-Host "╔════════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║       ACTUALIZAR GOLDEN TEST FILES                             ║" -ForegroundColor Cyan
Write-Host "╚════════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan
Write-Host ""

if ($TestFile -eq "") {
    Write-Host "📸 Actualizando TODOS los golden tests..." -ForegroundColor Yellow
    Write-Host ""
    
    flutter test --update-goldens test/golden/
    
} else {
    Write-Host "📸 Actualizando golden tests de: $TestFile" -ForegroundColor Yellow
    Write-Host ""
    
    $testPath = "test/golden/${TestFile}_golden_test.dart"
    
    if (Test-Path $testPath) {
        flutter test --update-goldens $testPath
    } else {
        Write-Host "❌ Error: No se encontró el archivo de test: $testPath" -ForegroundColor Red
        Write-Host ""
        Write-Host "Archivos disponibles:" -ForegroundColor Yellow
        Get-ChildItem test/golden/*_golden_test.dart | ForEach-Object {
            Write-Host "  - $($_.Name)" -ForegroundColor Gray
        }
        exit 1
    }
}

Write-Host ""
Write-Host "✅ Golden tests actualizados correctamente" -ForegroundColor Green
Write-Host ""
Write-Host "Los archivos de referencia están en:" -ForegroundColor Cyan
Write-Host "  test/golden/goldens/" -ForegroundColor Gray
Write-Host ""
Write-Host "Recuerda:" -ForegroundColor Yellow
Write-Host "  1. Revisar visualmente las imágenes generadas" -ForegroundColor Gray
Write-Host "  2. Commitear los archivos .png al repositorio" -ForegroundColor Gray
Write-Host "  3. Correr los tests normalmente para verificar" -ForegroundColor Gray
Write-Host ""
