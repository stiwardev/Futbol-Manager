# Script para ejecutar tests con reportes mejorados
# Uso: .\run_tests.ps1 [archivo_especifico]

param(
    [string]$TestFile = "",
    [switch]$Coverage = $false,
    [switch]$Verbose = $false
)

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "  🧪 FUTBOL MANAGER - SISTEMA DE TESTING" -ForegroundColor Cyan
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

# Función para mostrar encabezado
function Show-Header {
    param([string]$Title)
    Write-Host ""
    Write-Host "─────────────────────────────────────────────────────────────" -ForegroundColor Yellow
    Write-Host "  $Title" -ForegroundColor Yellow
    Write-Host "─────────────────────────────────────────────────────────────" -ForegroundColor Yellow
}

# Verificar que Flutter está instalado
Show-Header "📋 Verificando entorno"
Write-Host "  Verificando Flutter..." -NoNewline

try {
    $flutterVersion = flutter --version 2>&1 | Select-Object -First 1
    Write-Host " ✅" -ForegroundColor Green
    Write-Host "  $flutterVersion" -ForegroundColor Gray
} catch {
    Write-Host " ❌" -ForegroundColor Red
    Write-Host "  ERROR: Flutter no está instalado o no está en el PATH" -ForegroundColor Red
    exit 1
}

# Limpiar builds anteriores
Show-Header "🧹 Limpiando caché"
Write-Host "  Eliminando builds antiguos..." -NoNewline
flutter clean | Out-Null
Write-Host " ✅" -ForegroundColor Green

# Obtener dependencias
Show-Header "📦 Instalando dependencias"
Write-Host "  Ejecutando flutter pub get..." -NoNewline
flutter pub get | Out-Null
if ($LASTEXITCODE -eq 0) {
    Write-Host " ✅" -ForegroundColor Green
} else {
    Write-Host " ❌" -ForegroundColor Red
    Write-Host "  ERROR: Falló la instalación de dependencias" -ForegroundColor Red
    exit 1
}

# Preparar comando de test
Show-Header "🧪 Ejecutando tests"

$testCommand = "flutter test"

# Si se especificó un archivo, ejecutar solo ese
if ($TestFile -ne "") {
    $testCommand += " $TestFile"
    Write-Host "  Archivo: $TestFile" -ForegroundColor Cyan
} else {
    Write-Host "  Ejecutando TODOS los tests" -ForegroundColor Cyan
}

# Agregar flags
if ($Verbose) {
    $testCommand += " --verbose"
}

if ($Coverage) {
    $testCommand += " --coverage"
    Write-Host "  Cobertura: ACTIVADA" -ForegroundColor Cyan
}

Write-Host ""
Write-Host "  Comando: $testCommand" -ForegroundColor Gray
Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

# Ejecutar tests y capturar resultado
$testOutput = Invoke-Expression $testCommand 2>&1
$testExitCode = $LASTEXITCODE

# Mostrar output
$testOutput | ForEach-Object {
    $line = $_.ToString()
    
    # Colorear según el contenido
    if ($line -match "✓|✅|PASS|All tests passed") {
        Write-Host $line -ForegroundColor Green
    }
    elseif ($line -match "✗|❌|FAIL|Error|Exception") {
        Write-Host $line -ForegroundColor Red
    }
    elseif ($line -match "SKIP|skip") {
        Write-Host $line -ForegroundColor Yellow
    }
    elseif ($line -match "^\+\d+") {
        Write-Host $line -ForegroundColor Cyan
    }
    else {
        Write-Host $line
    }
}

# Resumen final
Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan

if ($testExitCode -eq 0) {
    Write-Host "  ✅ TODOS LOS TESTS PASARON" -ForegroundColor Green
    Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
    Write-Host ""
    
    # Si hay cobertura, mostrar cómo verla
    if ($Coverage) {
        Write-Host "📊 Reporte de cobertura generado en: coverage/lcov.info" -ForegroundColor Cyan
        Write-Host "   Para ver el reporte HTML:" -ForegroundColor Gray
        Write-Host "   1. Instalar genhtml: choco install lcov" -ForegroundColor Gray
        Write-Host "   2. Generar HTML: genhtml coverage/lcov.info -o coverage/html" -ForegroundColor Gray
        Write-Host "   3. Abrir: coverage/html/index.html" -ForegroundColor Gray
        Write-Host ""
    }
    
    exit 0
} else {
    Write-Host "  ❌ ALGUNOS TESTS FALLARON" -ForegroundColor Red
    Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "💡 Consejos para debugging:" -ForegroundColor Yellow
    Write-Host "   • Revisa los mensajes de error arriba" -ForegroundColor Gray
    Write-Host "   • Ejecuta un test específico: .\run_tests.ps1 test/match_engine_test.dart" -ForegroundColor Gray
    Write-Host "   • Usa modo verbose: .\run_tests.ps1 -Verbose" -ForegroundColor Gray
    Write-Host "   • Verifica que los datos de prueba sean correctos" -ForegroundColor Gray
    Write-Host ""
    
    exit 1
}
