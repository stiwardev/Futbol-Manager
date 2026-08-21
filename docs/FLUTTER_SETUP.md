# Instalacion de Flutter y comandos clave

Esta guia te deja listo para correr los golden tests, las validaciones visuales y la app en el dispositivo o emulador que prefieras.

## 1. Instalar Flutter en Windows

1. Descarga Flutter SDK estable desde https://docs.flutter.dev/get-started/install/windows/mobile
2. Descomprime en C:\src\flutter (evita rutas con espacios)
3. Anade al PATH: C:\src\flutter\bin
4. Abre PowerShell nuevo y verifica:

   flutter --version
   flutter doctor

5. flutter doctor te dira que falta. Lo habitual en Windows:
   - Android Studio + Android SDK (mas facil)
   - Visual Studio con workload 'Desktop development with C++' (para Windows)
   - Chrome (para web)

6. Acepta licencias:

   flutter doctor --android-licenses

## 2. Preparar este proyecto

Desde C:\Users\USUARIO\Documents\Futbol Manager

   flutter pub get
   dart run build_runner build --delete-conflicting-outputs   # regenera database.g.dart si hace falta

## 3. Ejecutar la app

   # Listar dispositivos disponibles
   flutter devices

   # Android (con emulador abierto o telefono por USB con depuracion)
   flutter run -d <device-id>

   # Web (mas rapido para iterar visual)
   flutter run -d chrome

   # Windows desktop
   flutter run -d windows

## 4. Ejecutar los tests

   # Suite completa
   flutter test

   # Solo golden tests visuales
   flutter test test/golden/

   # Solo validacion de todas las vistas
   flutter test test/all_views_validation_test.dart

   # Actualizar imagenes golden (cuando cambias UI intencionalmente)
   flutter test --update-goldens test/golden/
   # o solo uno:
   flutter test --update-goldens test/golden/gameplay_golden_test.dart

   # PowerShell helper (lo que ya tienes)
   .\scripts\run_golden_tests.ps1
   .\scripts\update_goldens.ps1
   .\scripts\run_all_tests_with_report.ps1

## 5. Capturas para auditoria visual

Como no tengo Flutter en este entorno, te dejo el flujo para que generes las capturas que necesito ver:

   # Capturar las 24 vistas en 4 tamanos de telefono:
   flutter test test/golden/visual_overflow_emulator_test.dart

   # Resultado en:
   #   test/golden/goldens/
   # Compara master vs test en:
   #   test/golden/failures/

## 6. Reportes de validacion ya generados

El proyecto ya tiene reportes historicos en test/reports/:
   - FULL_SYSTEM_VALIDATION_REPORT.md  (validacion 20/03/2026, dice PRODUCTION READY)
   - full_test_report_*.txt            (logs de ejecucion)
   - player_simulation_*.txt           (0 bugs, 0 UX issues, 0 perf issues)

Si vuelves a correr los tests, comparas el resultado nuevo contra esos reportes.

## 7. Limpieza recomendada

Hay archivos pesados que puedes borrar de vez en cuando (se regeneran):
   - build_output.log (660 KB)
   - test_output.txt (1.4 MB)
   - test_final_output.txt (1.4 MB)
   - build/ (carpeta entera)
   - .dart_tool/ (carpeta entera, se regenera con flutter pub get)

NO borrar: pubspec.yaml, pubspec.lock, .git/, lib/, test/, android/, ios/, web/, scripts/

## 8. Cuando termines una tanda de fixes

1. flutter test test/golden/      # ver que no se rompio nada
2. flutter run -d chrome           # smoke test rapido
3. flutter test test/all_views_validation_test.dart   # validar las 24 vistas
4. flutter build apk --debug      # asegurar que compila
5. Actualizar docs/VISUAL_AUDIT.md  (marcar bugs como arreglados)

