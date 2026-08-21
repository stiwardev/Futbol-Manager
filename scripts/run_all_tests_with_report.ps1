#!/usr/bin/env pwsh
# Script para ejecutar todos los tests y generar reporte completo

Write-Host ""
Write-Host "===============================================================" -ForegroundColor Cyan
Write-Host "   GENERANDO REPORTE COMPREHENSIVO DE TODOS LOS TESTS" -ForegroundColor Cyan
Write-Host "===============================================================" -ForegroundColor Cyan
Write-Host ""

# Crear directorio de reportes
$reportDir = "test/reports"
if (-not (Test-Path $reportDir)) {
    New-Item -ItemType Directory -Path $reportDir -Force | Out-Null
}

# Generar nombre de archivo con timestamp
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$reportFile = "$reportDir/full_test_report_$timestamp.txt"

# Inicializar contenido del reporte
$reportLines = @()
$reportLines += "==============================================================="
$reportLines += "REPORTE COMPREHENSIVO DE TESTS - FUTBOL MANAGER"
$reportLines += "==============================================================="
$reportLines += ""
$reportLines += ("Fecha: {0}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
$reportLines += ("Sistema: {0}" -f $env:OS)
$reportLines += ("Directorio: {0}" -f $PWD)
$reportLines += ""
$reportLines += "==============================================================="
$reportLines += "EJECUTANDO TESTS"
$reportLines += "==============================================================="
$reportLines += ""

# Guardar header del reporte
$reportLines -join [System.Environment]::NewLine | Out-File -FilePath $reportFile -Encoding utf8

Write-Host "Ejecutando tests existentes..." -ForegroundColor Yellow
Write-Host ""

# Define tests a ejecutar
$tests = @(
    @{Name="All Views Validation"; File="test/all_views_validation_test.dart"},
    @{Name="Business Logic Validation"; File="test/business_logic_validation_test.dart"},
    @{Name="Core Engines"; File="test/core_engines_test.dart"},
    @{Name="Match Engine"; File="test/match_engine_test.dart"},
    @{Name="Player Repository"; File="test/player_repository_test.dart"},
    @{Name="Engines Coherence"; File="test/engines_coherence_test.dart"}
)

$totalTests = 0
$totalPassed = 0
$totalFailed = 0
$startTime = Get-Date

# Ejecutar cada test
foreach ($test in $tests) {
    Write-Host "  -> Ejecutando: $($test.Name)..." -ForegroundColor Cyan
    
    if (-not (Test-Path $test.File)) {
        Write-Host "    ! Archivo no encontrado: $($test.File)" -ForegroundColor Yellow
        continue
    }
    
    # Ejecutar test y capturar output
    $output = flutter test $test.File --reporter expanded 2>&1 | Out-String
    
    # Contar tests pasados y fallidos
    if ($output -match '(\d+) passed') {
        $passed = [int]$Matches[1]
        $totalPassed += $passed
        $totalTests += $passed
    }
    
    if ($output -match '(\d+) failed') {
        $failed = [int]$Matches[1]
        $totalFailed += $failed
        $totalTests += $failed
    }
    
    # Agregar resultado al reporte
    $testSection = @()
    $testSection += ""
    $testSection += "-----------------------------------------------------------"
    $testSection += $test.Name
    $testSection += "-----------------------------------------------------------"
    $testSection += $output
    $testSection += ""
    
    $testSection -join [System.Environment]::NewLine | Add-Content -Path $reportFile -Encoding utf8
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "    [OK]" -ForegroundColor Green
    } else {
        Write-Host "    [ERRORES ENCONTRADOS]" -ForegroundColor Red
    }
}

# Calcular duracion y porcentajes
$endTime = Get-Date
$duration = $endTime - $startTime
$passedPct = if($totalTests -gt 0) { ($totalPassed / $totalTests * 100).ToString("F1") } else { "0.0" }
$failedPct = if($totalTests -gt 0) { ($totalFailed / $totalTests * 100).ToString("F1") } else { "0.0" }

# Crear líneas del resumen
$summaryLines = @()
$summaryLines += ""
$summaryLines += "==============================================================="
$summaryLines += "RESUMEN FINAL"
$summaryLines += "==============================================================="
$summaryLines += ""
$summaryLines += ("Duracion total: {0} segundos" -f $duration.TotalSeconds)
$summaryLines += ""
$summaryLines += "Estadisticas:"
$summaryLines += ("  Total de tests:    {0}" -f $totalTests)
$summaryLines += ("  Aprobados:         {0} ({1}%)" -f $totalPassed, $passedPct)
$summaryLines += ("  Fallidos:          {0} ({1}%)" -f $totalFailed, $failedPct)
$summaryLines += ""
$summaryLines += "==============================================================="
$summaryLines += "CONCLUSION"
$summaryLines += "==============================================================="
$summaryLines += ""

if ($totalFailed -eq 0) {
    $summaryLines += "STATUS: EXITO - Todos los tests pasaron exitosamente"
    $summaryLines += "El sistema esta funcionando correctamente y listo para produccion."
} else {
    $summaryLines += ("STATUS: ADVERTENCIA - Se detectaron {0} tests fallidos" -f $totalFailed)
    $summaryLines += ""
    $summaryLines += "ACTION ITEMS:"
    $summaryLines += "  1. Revisa la salida de los tests fallidos arriba"
    $summaryLines += "  2. Corrige los problemas identificados"
    $summaryLines += "  3. Ejecuta este script nuevamente para verificar"
}

$summaryLines += ""
$summaryLines += "==============================================================="
$summaryLines += ""

# Guardar resumen
$summaryLines -join [System.Environment]::NewLine | Add-Content -Path $reportFile -Encoding utf8

# Mostrar resumen en pantalla
Write-Host ""
Write-Host "===============================================================" -ForegroundColor Cyan
Write-Host "   RESUMEN FINAL" -ForegroundColor Cyan
Write-Host "===============================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host ("  Total de tests:    {0}" -f $totalTests) -ForegroundColor White

if ($totalPassed -gt 0) {
    Write-Host ("  Aprobados:         {0} ({1}%)" -f $totalPassed, $passedPct) -ForegroundColor Green
}

if ($totalFailed -gt 0) {
    Write-Host ("  Fallidos:          {0} ({1}%)" -f $totalFailed, $failedPct) -ForegroundColor Red
}

Write-Host ("  Duracion:          {0}s" -f $duration.TotalSeconds) -ForegroundColor White
Write-Host ""

if ($totalFailed -eq 0) {
    Write-Host "  [OK] Todos los tests pasaron!" -ForegroundColor Green
} else {
    Write-Host "  [WARNING] Hay tests fallidos. Revisa el reporte." -ForegroundColor Yellow
}

Write-Host ""
Write-Host ("  Reporte guardado en: {0}" -f $reportFile) -ForegroundColor Yellow
Write-Host ""

# Preguntar si quiere abrir el reporte
$response = Read-Host -Prompt "Deseas abrir el reporte ahora? (S/N)"
if ($response -eq "S" -or $response -eq "s") {
    code $reportFile
}
