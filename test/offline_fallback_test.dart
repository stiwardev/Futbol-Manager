import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/data/firebase/firebase_config.dart';
import 'package:futbol_manager/main.dart';
import 'package:futbol_manager/views/auth/auth_start_screen.dart';

void main() {
  // FIX-OFFLINE-FALLBACK: regresiones del arranque degradado sin nube.
  group('FirebaseConfig (placeholders)', () {
    test('detecta credenciales placeholder y deshabilita la nube', () {
      FirebaseConfig.resetCache();
      addTearDown(FirebaseConfig.resetCache);

      // El repo no tiene credenciales reales commiteadas: en un entorno de
      // CI/test las opciones son siempre placeholders → nube OFF.
      expect(FirebaseConfig.platformConfigured, isFalse);
      expect(FirebaseConfig.isCloudAvailable, isFalse);
    });

    test('platformOptions es determinista y tiene projectId', () {
      expect(FirebaseConfig.platformOptions.projectId, isNotEmpty);
    });
  });

  group('Modo offline en AuthStartScreen', () {
    late DataManager dataManager;

    setUp(() async {
      dataManager = DataManager.test();
      await dataManager.initialize();
    });

    tearDown(() async {
      try {
        await dataManager.database.clearAllData();
      } catch (_) {}
      try {
        await dataManager.dispose();
      } catch (_) {}
    });

    testWidgets(
      'muestra aviso no bloqueante cuando cloudAvailable=false',
      (tester) async {
        await tester.pumpWidget(
          FutbolManagerApp(dataManager: dataManager, cloudAvailable: false),
        );
        await tester.pumpAndSettle(const Duration(seconds: 1));

        // La app arranca normal (no hay ErrorApp bloqueante)…
        expect(find.byType(AuthStartScreen), findsOneWidget);
        // …con el banner de modo sin conexión visible…
        expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
        expect(find.textContaining('Modo sin conexión'), findsOneWidget);
        // …y el botón de invitado sigue disponible.
        expect(find.text('Continuar como invitado'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'NO muestra el aviso cuando la nube está disponible',
      (tester) async {
        await tester.pumpWidget(
          FutbolManagerApp(dataManager: dataManager, cloudAvailable: true),
        );
        await tester.pumpAndSettle(const Duration(seconds: 1));

        expect(find.byType(AuthStartScreen), findsOneWidget);
        expect(find.byIcon(Icons.cloud_off_rounded), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
