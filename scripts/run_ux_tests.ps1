# Script para ejecutar pruebas de UX del Football Manager
# =============================================================================

Write-Host "=================================" -ForegroundColor Cyan
Write-Host " PRUEBAS UX - FOOTBALL MANAGER" -ForegroundColor Cyan  
Write-Host "=================================" -ForegroundColor Cyan
Write-Host ""

# Función para mostrar menú
function Show-Menu {
    Write-Host "Selecciona una opción:" -ForegroundColor Yellow
    Write-Host "1. Ejecutar todas las pruebas UX" -ForegroundColor White
    Write-Host "2. Ejecutar con reporte expandido" -ForegroundColor White
    Write-Host "3. Ejecutar con reporte compacto" -ForegroundColor White
    Write-Host "4. Ejecutar pruebas de accesibilidad únicamente" -ForegroundColor White
    Write-Host "5. Ver cobertura de pruebas UX" -ForegroundColor White
    Write-Host "6. Salir" -ForegroundColor White
    Write-Host ""
}

# Función para ejecutar pruebas
function Run-UXTests {
    param(
        [string]$ReportType = "expanded",
        [string]$TestPattern = ""
    )
    
    Write-Host "`n🧪 Ejecutando pruebas UX..." -ForegroundColor Green
    Write-Host "Reporte: $ReportType`n" -ForegroundColor Gray
    
    $command = "flutter test test/user_experience_test.dart --reporter $ReportType"
    
    if ($TestPattern) {
        $command += " --name `"$TestPattern`""
    }
    
    Invoke-Expression $command
}

# Función principal
function Main {
    do {
        Show-Menu
        $choice = Read-Host "Opción"
        
        switch ($choice) {
            "1" {
                Run-UXTests -ReportType "expanded"
            }
            "2" {
                Run-UXTests -ReportType "expanded"
            }
            "3" {
                Run-UXTests -ReportType "compact"
            }
            "4" {
                Write-Host "`n🔍 Ejecutando pruebas de accesibilidad..." -ForegroundColor Green
                flutter test test/user_experience_test.dart --reporter expanded --name "ACCESIBILIDAD"
            }
            "5" {
                Write-Host "`n📊 Generando reporte de cobertura..." -ForegroundColor Green
                flutter test test/user_experience_test.dart --coverage
                Write-Host "`n✅ Ver cobertura en: coverage/lcov.info" -ForegroundColor Cyan
            }
            "6" {
                Write-Host "`n👋 ¡Hasta luego!" -ForegroundColor Cyan
                return
            }
            default {
                Write-Host "`n❌ Opción inválida. Intenta de nuevo.`n" -ForegroundColor Red
            }
        }
        
        if ($choice -ne "6") {
            Write-Host "`nPresiona Enter para continuar..." -ForegroundColor Gray
            Read-Host
            Clear-Host
        }
    } while ($choice -ne "6")
}

# Ejecutar
Main
