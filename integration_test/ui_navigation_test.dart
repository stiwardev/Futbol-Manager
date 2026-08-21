import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:futbol_manager/views/dashboard/dashboard_screen.dart';
import 'package:futbol_manager/views/squad/squad_screen.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Navegación por todas las pantallas principales del dashboard', (
    WidgetTester tester,
  ) async {
    await cleanLocalState();
    await bootAndLogin(tester);
    await selectTeamAndSeed(tester);

    expect(find.byType(DashboardScreen), findsOneWidget);

    // Pares (etiqueta de la tarjeta/acción rápida, verificación del destino).
    // Para Plantilla verificamos por tipo; el resto por título de top bar.
    final targets = <(String, Finder)>[
      ('Plantilla', find.byType(SquadScreen)),
      ('Tácticas', find.text('TÁCTICAS')),
      ('Mercado', find.text('MERCADO DE TRANSFERENCIAS')),
      ('Liga', find.text('CLASIFICACIÓN')),
      ('Finanzas', find.text('FINANZAS')),
      ('Calendario', find.text('CALENDARIO')),
      ('Competiciones', find.text('COMPETICIONES')),
      ('Objetivos', find.text('OBJETIVOS')),
    ];

    for (final (label, target) in targets) {
      // Las tarjetas viven dentro de un SingleChildScrollView (no lazy):
      // ensureVisible las deja en pantalla sin importar la posición.
      await tester.ensureVisible(find.text(label));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text(label));
      await waitFor(tester, target, reason: 'pantalla "$label"');
      // Dejar que la transición de push termine antes de interactuar.
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull, reason: 'en "$label"');

      // Volver al dashboard usando el botón atrás de la top bar.
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await waitFor(
        tester,
        find.byType(DashboardScreen),
        reason: 'vuelta tras "$label"',
      );
      // Dejar que el pop termine antes de tocar la siguiente tarjeta.
      await tester.pump(const Duration(milliseconds: 400));
    }

    expect(tester.takeException(), isNull);
  });
}
