/// ═══════════════════════════════════════════════════════════════════════════
/// CONFIGURACIÓN GLOBAL DE TESTS
/// ═══════════════════════════════════════════════════════════════════════════
///
/// Este archivo configura el comportamiento de todos los tests del proyecto.
/// Se ejecuta automáticamente antes de correr cualquier test.
///
/// MIGRACIÓN: antes envolvía los tests con GoldenToolkit.runWithConfiguration
/// + loadAppFonts de golden_toolkit (paquete descontinuado). Los golden tests
/// ahora usan la API nativa de flutter_test y las fuentes se cargan aquí de
/// forma nativa vía FontLoader.
///
/// ¿Por qué cargar fuentes? Sin esto, los ICONOS se renderizan con la fuente
/// de prueba como cajas de tamaño fijo más anchas que el glifo real → falsos
/// RenderFlex overflow en tests responsive y goldens irreproducibles.
///
/// NOTA: es imprescindible llamar a TestWidgetsFlutterBinding
/// .ensureInitialized() ANTES de tocar rootBundle; testExecutable corre antes
/// de que exista el binding y sin esto la carga falla en silencio.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Carga todas las fuentes declaradas en FontManifest.json (p. ej.
/// MaterialIcons) con la API nativa [FontLoader].
///
/// Reemplazo directo de `loadAppFonts()` de golden_toolkit.
Future<void> _loadAppFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();

  String manifestContent;
  try {
    manifestContent = await rootBundle.loadString(
      'FontManifest.json',
      cache: false,
    );
  } catch (e) {
    debugPrint('⚠️ test_config: FontManifest.json ilegible '
        '(no habrá fuentes reales): $e');
    return;
  }

  final fonts = (json.decode(manifestContent) as List<dynamic>).cast<Map>();
  for (final font in fonts) {
    final family = font['family'] as String?;
    final styles = (font['fonts'] as List<dynamic>?) ?? const [];
    if (family == null || styles.isEmpty) continue;

    final loader = FontLoader(family);
    var added = 0;
    for (final style in styles) {
      final assetPath = style['asset'] as String?;
      if (assetPath == null) continue;
      try {
        loader.addFont(rootBundle.load(assetPath));
        added++;
      } catch (e) {
        debugPrint('⚠️ test_config: fuente "$assetPath" no cargable: $e');
      }
    }
    if (added > 0) await loader.load();
  }
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await _loadAppFonts();
  await testMain();
}
