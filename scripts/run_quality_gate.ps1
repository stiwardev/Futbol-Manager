#!/usr/bin/env pwsh

param(
    [switch]$SkipCoverage,
    [switch]$SkipIntegration,
    [int]$MaxAnalyzeIssues = 200,
    [int]$MinCoverage = 70
)

function Write-Section {
    param([string]$Title)
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  $Title" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
}

function Write-Ok {
    param([string]$Text)
    Write-Host "[OK] $Text" -ForegroundColor Green
}

function Write-Warn {
    param([string]$Text)
    Write-Host "[WARN] $Text" -ForegroundColor Yellow
}

function Write-Fail {
    param([string]$Text)
    Write-Host "[FAIL] $Text" -ForegroundColor Red
}

function Run-Command {
    param(
        [string]$Label,
        [string]$Command
    )

    Write-Host ""
    Write-Host "> $Label" -ForegroundColor Yellow
    Write-Host "  $Command" -ForegroundColor DarkGray

    $output = & cmd /c $Command 2>&1
    $code = $LASTEXITCODE

    return [PSCustomObject]@{
        Output = $output
        ExitCode = $code
    }
}

function Get-IssueCount {
    param([object[]]$Lines)

    $text = ($Lines | Out-String)
    # GEN-25-FIX: 'flutter analyze' imprime "No issues found!" cuando está
    # limpio; el regex anterior ('(\d+)\s+issues found\.') no matcheaba y
    # devolvía -1 → el gate marcaba FAIL con un analyze LIMPIO.
    if ($text -match 'No issues found') {
        return 0
    }
    # '1 issue found' / '3 issues found (in 12ms).' (sin exigir el punto final)
    $match = [regex]::Match($text, '(\d+)\s+issues? found')
    if ($match.Success) {
        return [int]$match.Groups[1].Value
    }
    return -1
}

function Get-CoveragePercent {
    param([string]$LcovPath)

    if (-not (Test-Path $LcovPath)) {
        return -1
    }

    $covered = 0
    $total = 0

    Get-Content $LcovPath | ForEach-Object {
        if ($_ -match '^DA:\d+,(\d+)$') {
            $total++
            if ([int]$Matches[1] -gt 0) {
                $covered++
            }
        }
    }

    if ($total -eq 0) {
        return 0
    }

    return [math]::Round(($covered / $total) * 100, 2)
}

$startTime = Get-Date

Write-Section "Futbol Manager - Quality Gate"
Write-Host "Fecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -ForegroundColor Gray
Write-Host "Objetivo: validar si el proyecto esta en madurez media-alta" -ForegroundColor Gray

$gatePassed = $true
$results = @()

# 1) Unit/Widget tests
$testRun = Run-Command -Label "Suite principal de tests" -Command "flutter test --reporter compact"
$testsPassed = ($testRun.ExitCode -eq 0)
if ($testsPassed) {
    Write-Ok "Tests: PASS"
} else {
    Write-Fail "Tests: FAIL"
    $gatePassed = $false
}
$results += [PSCustomObject]@{ Check = "Tests"; Value = $(if ($testsPassed) {"PASS"} else {"FAIL"}); Threshold = "PASS"; Status = $(if ($testsPassed) {"PASS"} else {"FAIL"}) }

# 2) Static analysis
$analyzeRun = Run-Command -Label "Analisis estatico" -Command "flutter analyze"
$issueCount = Get-IssueCount -Lines $analyzeRun.Output

if ($issueCount -lt 0) {
    Write-Warn "No se pudo detectar el numero de issues de flutter analyze"
    $gatePassed = $false
    $results += [PSCustomObject]@{ Check = "Analyze issues"; Value = "N/A"; Threshold = "<= $MaxAnalyzeIssues"; Status = "FAIL" }
} elseif ($issueCount -le $MaxAnalyzeIssues) {
    Write-Ok "Analyze issues: $issueCount"
    $results += [PSCustomObject]@{ Check = "Analyze issues"; Value = $issueCount; Threshold = "<= $MaxAnalyzeIssues"; Status = "PASS" }
} else {
    Write-Fail "Analyze issues: $issueCount"
    $gatePassed = $false
    $results += [PSCustomObject]@{ Check = "Analyze issues"; Value = $issueCount; Threshold = "<= $MaxAnalyzeIssues"; Status = "FAIL" }
}

# 3) Coverage
if ($SkipCoverage) {
    Write-Warn "Coverage omitido por parametro -SkipCoverage"
    $results += [PSCustomObject]@{ Check = "Coverage"; Value = "SKIPPED"; Threshold = ">= $MinCoverage%"; Status = "WARN" }
} else {
    $coverageRun = Run-Command -Label "Cobertura de codigo" -Command "flutter test --coverage --reporter compact"
    $coverage = Get-CoveragePercent -LcovPath "coverage/lcov.info"

    if ($coverageRun.ExitCode -ne 0) {
        Write-Fail "No se pudo generar cobertura"
        $gatePassed = $false
        $results += [PSCustomObject]@{ Check = "Coverage"; Value = "ERROR"; Threshold = ">= $MinCoverage%"; Status = "FAIL" }
    } elseif ($coverage -ge $MinCoverage) {
        Write-Ok "Coverage: $coverage%"
        $results += [PSCustomObject]@{ Check = "Coverage"; Value = "$coverage%"; Threshold = ">= $MinCoverage%"; Status = "PASS" }
    } else {
        Write-Fail "Coverage: $coverage%"
        $gatePassed = $false
        $results += [PSCustomObject]@{ Check = "Coverage"; Value = "$coverage%"; Threshold = ">= $MinCoverage%"; Status = "FAIL" }
    }
}

# 4) Integration tests
if ($SkipIntegration) {
    Write-Warn "Integracion omitida por parametro -SkipIntegration"
    $results += [PSCustomObject]@{ Check = "Integration"; Value = "SKIPPED"; Threshold = "PASS"; Status = "WARN" }
} else {
    $integrationRun = Run-Command -Label "Tests de integracion" -Command "flutter test integration_test --reporter compact"
    $integrationPassed = ($integrationRun.ExitCode -eq 0)

    if ($integrationPassed) {
        Write-Ok "Integration: PASS"
        $results += [PSCustomObject]@{ Check = "Integration"; Value = "PASS"; Threshold = "PASS"; Status = "PASS" }
    } else {
        Write-Fail "Integration: FAIL"
        $gatePassed = $false
        $results += [PSCustomObject]@{ Check = "Integration"; Value = "FAIL"; Threshold = "PASS"; Status = "FAIL" }
    }
}

$duration = (Get-Date) - $startTime

Write-Section "Resumen del Gate"
$results | Format-Table -AutoSize

Write-Host "" 
Write-Host "Tiempo total: $([math]::Round($duration.TotalMinutes, 2)) min" -ForegroundColor Gray

if ($gatePassed) {
    Write-Host "" 
    Write-Host "QUALITY GATE: PASS" -ForegroundColor Green
    exit 0
}

Write-Host "" 
Write-Host "QUALITY GATE: FAIL" -ForegroundColor Red
Write-Host "Tip: usa -SkipCoverage o -SkipIntegration para una revision rapida local." -ForegroundColor Yellow
exit 1
