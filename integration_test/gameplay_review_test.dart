import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:futbol_manager/views/dashboard/dashboard_screen.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Revisión de jugabilidad: dashboard, finanzas, tabla e inbox', (
    WidgetTester tester,
  ) async {
    await cleanLocalState();
    await bootAndLogin(tester);
    await selectTeamAndSeed(tester);

    // ── FASE 2: Dashboard ───────────────────────────────────────────────────
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.text('PRÓXIMO PARTIDO'), findsOneWidget);
    expect(find.textContaining('J1/38'), findsWidgets);
    // Tarjeta de plantilla con el contador de jugadores (subtitle).
    await tester.ensureVisible(find.text('Plantilla'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('Jugadores'), findsWidgets);

    // ── FASE 11: Finanzas (acción rápida) ───────────────────────────────────
    await tester.ensureVisible(find.text('Finanzas'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Finanzas'));
    await waitFor(tester, find.text('FINANZAS'), reason: 'pantalla de finanzas');
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull, reason: 'en finanzas');
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await waitFor(
      tester,
      find.byType(DashboardScreen),
      reason: 'vuelta de finanzas',
    );
    await tester.pump(const Duration(milliseconds: 400));

    // ── FASE 5: Vista previa de la tabla en el dashboard ────────────────────
    await tester.ensureVisible(find.text('Tabla - Top 5'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Tabla - Top 5'), findsOneWidget);

    // ── FASE 14: Inbox ──────────────────────────────────────────────────────
    await tapNavIcon(tester, Icons.mail_outline_rounded);
    await waitFor(tester, find.text('BUZÓN'), reason: 'pantalla de buzón');
    expect(tester.takeException(), isNull, reason: 'en buzón');

    // Volver al inicio.
    await tapNavIcon(tester, Icons.home_rounded);
    await waitFor(
      tester,
      find.byType(DashboardScreen),
      reason: 'vuelta al dashboard',
    );

    expect(tester.takeException(), isNull);
  });
}
