/// ═══════════════════════════════════════════════════════════════════════════
/// CONFIGURACIÓN GLOBAL DE TESTS
/// ═══════════════════════════════════════════════════════════════════════════
///
/// Este archivo configura el comportamiento de todos los tests del proyecto.
/// Se ejecuta automáticamente antes de correr cualquier test.
///
/// Configuraciones:
/// - Golden tests con soporte multi-dispositivo
/// - Carga de fuentes personalizadas
/// - Tamaños de pantalla estándar para tests visuales
library;

import 'dart:async';
import 'package:golden_toolkit/golden_toolkit.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  return GoldenToolkit.runWithConfiguration(
    () async {
      // Cargar fuentes de Material Icons para renderizado correcto
      await loadAppFonts();

      // Ejecutar los tests
      await testMain();
    },
    config: GoldenToolkitConfiguration(
      // Habilitar comparación de píxeles más tolerante
      // (útil para diferencias mínimas entre plataformas)
      skipGoldenAssertion: () => false,

      // Tamaños de dispositivos estándar para testing
      // Puedes añadir más si necesitas probar tablets, etc.
      defaultDevices: const [Device.phone, Device.tabletPortrait],
    ),
  );
}
