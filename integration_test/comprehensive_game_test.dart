import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:futbol_manager/views/dashboard/dashboard_screen.dart';
import 'package:futbol_manager/views/squad/squad_screen.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Validación completa: seed, plantilla, tácticas y clasificación', (
    WidgetTester tester,
  ) async {
    await cleanLocalState();
    await bootAndLogin(tester);
    await selectTeamAndSeed(tester);

    // ── 1) Dashboard tras el seed ───────────────────────────────────────────
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.text('PRÓXIMO PARTIDO'), findsOneWidget);
    expect(find.textContaining('J1/38'), findsWidgets);

    // ── 2) Plantilla: se abre y muestra la pantalla de squad ───────────────
    await tester.ensureVisible(find.text('Plantilla'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Plantilla'));
    await waitFor(
      tester,
      find.byType(SquadScreen),
      reason: 'pantalla de plantilla',
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull, reason: 'en plantilla');
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await waitFor(
      tester,
      find.byType(DashboardScreen),
      reason: 'vuelta de plantilla',
    );
    await tester.pump(const Duration(milliseconds: 400));

    // ── 3) Tácticas ─────────────────────────────────────────────────────────
    await tester.ensureVisible(find.text('Tácticas'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Tácticas'));
    await waitFor(tester, find.text('TÁCTICAS'), reason: 'pantalla de tácticas');
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull, reason: 'en tácticas');
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await waitFor(
      tester,
      find.byType(DashboardScreen),
      reason: 'vuelta de tácticas',
    );
    await tester.pump(const Duration(milliseconds: 400));

    // ── 4) Clasificación: la tabla debe contener los equipos de la liga ─────
    await tester.ensureVisible(find.text('Liga'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Liga'));
    await waitFor(
      tester,
      find.text('CLASIFICACIÓN'),
      reason: 'pantalla de clasificación',
    );
    await tester.pump(const Duration(milliseconds: 400));
    // Los nombres completos de los equipos vienen del seed. 'FC Barcelona'
    // solo existe en la tabla, así que su aparición garantiza que la tabla
    // terminó de cargar (evita el falso positivo con el header del dashboard).
    await waitFor(
      tester,
      find.text('FC Barcelona'),
      reason: 'tabla de clasificación cargada',
    );
    expect(find.text('Real Madrid CF'), findsWidgets);
    expect(tester.takeException(), isNull, reason: 'en clasificación');
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await waitFor(
      tester,
      find.byType(DashboardScreen),
      reason: 'vuelta de clasificación',
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
  });
}
