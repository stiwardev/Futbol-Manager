#!/usr/bin/env pwsh
# ═══════════════════════════════════════════════════════════════════════════
# 🔍 Script para ejecutar Test Comprehensivo
# ═══════════════════════════════════════════════════════════════════════════
#
# Este script ejecuta el test master comprehensivo que revisa TODO el sistema
# y genera reportes detallados de bugs encontrados.
#
# USO:
#   .\scripts\run_comprehensive_test.ps1
#
# OPCIONES:
#   -Coverage    Ejecutar con coverage
#   -Verbose     Mostrar output detallado
#   -Quick       Solo ejecutar tests rápidos
# ═══════════════════════════════════════════════════════════════════════════

param(
    [switch]$Coverage,
    [switch]$Verbose,
    [switch]$Quick
)

# Colores para output
$ColorReset = "`e[0m"
$ColorGreen = "`e[32m"
$ColorYellow = "`e[33m"
$ColorBlue = "`e[34m"
$ColorRed = "`e[31m"
$ColorCyan = "`e[36m"

function Write-Header {
    param([string]$Text)
    Write-Host ""
    Write-Host "╔═══════════════════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
    Write-Host "║  $Text" -ForegroundColor Cyan
    Write-Host "╚═══════════════════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan
    Write-Host ""
}

function Write-Step {
    param([string]$Text)
    Write-Host "  ➜ $Text" -ForegroundColor Yellow
}

function Write-Success {
    param([string]$Text)
    Write-Host "  ✅ $Text" -ForegroundColor Green
}

function Write-Error {
    param([string]$Text)
    Write-Host "  ❌ $Text" -ForegroundColor Red
}

function Write-Info {
    param([string]$Text)
    Write-Host "  ℹ️  $Text" -ForegroundColor Blue
}

# ═══════════════════════════════════════════════════════════════════════════
# INICIO
# ═══════════════════════════════════════════════════════════════════════════

Clear-Host

Write-Header "🔍 TEST COMPREHENSIVO - FUTBOL MANAGER"

Write-Info "Fecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
Write-Info "Directorio: $PWD"
Write-Host ""

# ═══════════════════════════════════════════════════════════════════════════
# 1. CREAR DIRECTORIOS NECESARIOS
# ═══════════════════════════════════════════════════════════════════════════

Write-Step "Creando directorios de reportes..."

$reportDir = "test/reports"
if (-not (Test-Path $reportDir)) {
    New-Item -ItemType Directory -Path $reportDir -Force | Out-Null
    Write-Success "Directorio de reportes creado: $reportDir"
} else {
    Write-Success "Directorio de reportes ya existe"
}

# ═══════════════════════════════════════════════════════════════════════════
# 2. LIMPIAR TESTS ANTERIORES
# ═══════════════════════════════════════════════════════════════════════════

Write-Step "Limpiando datos de tests anteriores..."

if (Test-Path "test/test.db") {
    Remove-Item "test/test.db" -Force
    Write-Success "Base de datos de test eliminada"
}

# ═══════════════════════════════════════════════════════════════════════════
# 3. EJECUTAR TESTS
# ═══════════════════════════════════════════════════════════════════════════

Write-Header "🚀 EJECUTANDO TESTS COMPREHENSIVOS"

# GEN-30-FIX: renombrado a *_test.dart para que `flutter test` lo ejecute
# (antes no acababa en _test.dart y la suite lo ignoraba en silencio).
$testFile = "test/master_comprehensive_v2_test.dart"

if (-not (Test-Path $testFile)) {
    Write-Error "Archivo de test no encontrado: $testFile"
    exit 1
}

Write-Step "Ejecutando: $testFile"
Write-Host ""

$startTime = Get-Date

# Construir comando
$command = "flutter test $testFile"

if ($Verbose) {
    $command += " --reporter expanded"
} else {
    $command += " --reporter compact"
}

if ($Coverage) {
    $command += " --coverage"
    Write-Info "Modo: Con coverage"
}

if ($Quick) {
    Write-Info "Modo: Quick (solo tests rápidos)"
}

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

# Ejecutar tests
$output = & cmd /c $command 2>&1

$exitCode = $LASTEXITCODE
$endTime = Get-Date
$duration = $endTime - $startTime

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

# ═══════════════════════════════════════════════════════════════════════════
# 4. ANALIZAR RESULTADOS
# ═══════════════════════════════════════════════════════════════════════════

Write-Header "📊 RESULTADOS"

Write-Info "Duración total: $($duration.TotalSeconds) segundos"
Write-Host ""

if ($exitCode -eq 0) {
    Write-Success "TODOS LOS TESTS PASARON ✅"
    Write-Host ""
    Write-Info "No se encontraron bugs críticos"
} else {
    Write-Error "ALGUNOS TESTS FALLARON ❌"
    Write-Host ""
    Write-Info "Revisa el reporte detallado para más información"
}

# ═══════════════════════════════════════════════════════════════════════════
# 5. BUSCAR REPORTES GENERADOS
# ═══════════════════════════════════════════════════════════════════════════

Write-Host ""
Write-Step "Buscando reportes generados..."

$reports = Get-ChildItem -Path $reportDir -Filter "test_report_*.txt" | Sort-Object LastWriteTime -Descending

if ($reports.Count -gt 0) {
    $latestReport = $reports[0]
    Write-Success "Reporte generado: $($latestReport.Name)"
    Write-Info "Ubicación: $($latestReport.FullName)"
    Write-Host ""
    
    # Preguntar si quiere ver el reporte
    Write-Host "¿Deseas ver el reporte ahora? (S/N): " -NoNewline -ForegroundColor Yellow
    $response = Read-Host
    
    if ($response -eq 'S' -or $response -eq 's') {
        Write-Host ""
        Get-Content $latestReport.FullName
        Write-Host ""
    }
    
    # Opción para abrir en editor
    Write-Host "¿Deseas abrir el reporte en el editor? (S/N): " -NoNewline -ForegroundColor Yellow
    $response = Read-Host
    
    if ($response -eq 'S' -or $response -eq 's') {
        code $latestReport.FullName
    }
} else {
    Write-Error "No se encontraron reportes generados"
}

# ═══════════════════════════════════════════════════════════════════════════
# 6. COVERAGE (si se solicitó)
# ═══════════════════════════════════════════════════════════════════════════

if ($Coverage -and (Test-Path "coverage/lcov.info")) {
    Write-Host ""
    Write-Header "📈 COVERAGE REPORT"
    
    Write-Step "Generando reporte HTML de coverage..."
    
    # Generar HTML coverage (requiere genhtml de lcov)
    if (Get-Command genhtml -ErrorAction SilentlyContinue) {
        genhtml coverage/lcov.info -o coverage/html
        Write-Success "Reporte HTML generado en: coverage/html/index.html"
        
        Write-Host "¿Deseas abrir el reporte de coverage? (S/N): " -NoNewline -ForegroundColor Yellow
        $response = Read-Host
        
        if ($response -eq 'S' -or $response -eq 's') {
            Start-Process "coverage/html/index.html"
        }
    } else {
        Write-Info "genhtml no está instalado. Puedes ver coverage/lcov.info"
    }
}

# ═══════════════════════════════════════════════════════════════════════════
# 7. RESUMEN FINAL
# ═══════════════════════════════════════════════════════════════════════════

Write-Host ""
Write-Header "✨ RESUMEN FINAL"

Write-Host "  📝 Tests ejecutados:       master_comprehensive_v2_test.dart" -ForegroundColor White
Write-Host "  ⏱️  Tiempo total:          $($duration.TotalSeconds)s" -ForegroundColor White
Write-Host "  📊 Código de salida:       $exitCode" -ForegroundColor White

if ($exitCode -eq 0) {
    Write-Host "  🎉 Estado:                 EXITOSO ✅" -ForegroundColor Green
} else {
    Write-Host "  ⚠️  Estado:                 CON ERRORES ❌" -ForegroundColor Red
}

Write-Host ""

# ═══════════════════════════════════════════════════════════════════════════
# 8. LIMPIEZA
# ═══════════════════════════════════════════════════════════════════════════

# Limpiar reportes antiguos (mantener solo los últimos 10)
$oldReports = Get-ChildItem -Path $reportDir -Filter "test_report_*.txt" | 
              Sort-Object LastWriteTime -Descending | 
              Select-Object -Skip 10

if ($oldReports.Count -gt 0) {
    Write-Step "Limpiando reportes antiguos..."
    $oldReports | ForEach-Object {
        Remove-Item $_.FullName -Force
    }
    Write-Success "Se eliminaron $($oldReports.Count) reportes antiguos"
}

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

exit $exitCode
