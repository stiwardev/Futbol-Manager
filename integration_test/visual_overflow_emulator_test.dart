import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:futbol_manager/views/dashboard/dashboard_screen.dart';
import 'package:futbol_manager/views/squad/squad_screen.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Recorrido visual: pantallas sin overflow ni excepciones', (
    WidgetTester tester,
  ) async {
    await cleanLocalState();
    await bootAndLogin(tester);
    await selectTeamAndSeed(tester);

    expect(find.byType(DashboardScreen), findsOneWidget);

    // Recorrer las pantallas principales verificando que ninguna lanza
    // overflow (RenderFlex) ni excepciones durante el layout.
    final screens = <(String, Finder)>[
      ('Plantilla', find.byType(SquadScreen)),
      ('Tácticas', find.text('TÁCTICAS')),
      ('Mercado', find.text('MERCADO DE TRANSFERENCIAS')),
      ('Liga', find.text('CLASIFICACIÓN')),
      ('Finanzas', find.text('FINANZAS')),
      ('Calendario', find.text('CALENDARIO')),
      ('Competiciones', find.text('COMPETICIONES')),
      ('Objetivos', find.text('OBJETIVOS')),
    ];

    for (final (label, target) in screens) {
      await tester.ensureVisible(find.text(label));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text(label));
      await waitFor(tester, target, reason: 'pantalla "$label"');
      // Dar tiempo a que la transición y el layout completo se asienten
      // (captura overflows RenderFlex una vez estable).
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull, reason: 'overflow en "$label"');
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await waitFor(
        tester,
        find.byType(DashboardScreen),
        reason: 'vuelta tras "$label"',
      );
      await tester.pump(const Duration(milliseconds: 400));
    }

    expect(tester.takeException(), isNull);
  });
}
