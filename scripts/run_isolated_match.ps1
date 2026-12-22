# Ejecuta dos jornadas en un paquete Android separado sin modificar la app normal.
param([Parameter(Mandatory)][string]$Device, [switch]$Profile)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$qa = Join-Path $root ('build/qa-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $qa | Out-Null
Push-Location $root
try {
    Copy-Item -Path lib,assets,integration_test,pubspec.yaml,pubspec.lock,.metadata -Destination $qa -Recurse
    robocopy android "$qa/android" /E /XD .gradle build .cxx | Out-Null
    if ($LASTEXITCODE -ge 8) { throw 'Error copiando Android' }
    Set-Location $qa
    $id = 'com.futbolmanager.app.qa20261221'
    $gradle = 'android/app/build.gradle.kts'
    $manifest = 'android/app/src/main/AndroidManifest.xml'
    $activity = 'android/app/src/main/kotlin/com/futbolmanager/app/MainActivity.kt'
    $config = (Get-Content $gradle -Raw).Replace('"com.futbolmanager.app"', ('"' + $id + '"'))
    foreach ($key in 'namespace','applicationId') {
        if (!$config.Contains($key + ' = "' + $id + '"')) { throw 'Identidad QA sin confirmar' }
    }
    Set-Content $gradle $config -Encoding utf8
    (Get-Content $manifest -Raw).Replace('com.futbolmanager.app.MainActivity', "$id.MainActivity").Replace('android:label="Futbol Manager"', 'android:label="Futbol Manager QA"') | Set-Content $manifest -Encoding utf8
    $source = (Get-Content $activity -Raw).Replace('package com.futbolmanager.app', "package $id")
    # Mantener la pantalla activa únicamente mientras la copia QA está visible.
    $source.Replace('class MainActivity : FlutterActivity()', @'
class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }
}
'@) | Set-Content $activity -Encoding utf8
    flutter pub get --offline
    if ($LASTEXITCODE) { throw 'Faltan dependencias de Flutter' }
    if ($Profile) {
        @'
import 'package:integration_test/integration_test_driver.dart';
Future<void> main() => integrationDriver();
'@ | Set-Content phone_driver.dart -Encoding utf8
        flutter drive --profile --no-pub -d $Device --driver=phone_driver.dart --target=integration_test/match_day_test.dart
    } else {
        flutter test integration_test/match_day_test.dart --no-pub -d $Device -r expanded
    }
    if ($LASTEXITCODE) { throw 'Falló la jornada de prueba' }
} finally {
    Pop-Location
}
