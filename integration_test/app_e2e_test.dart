import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:futbol_manager/views/dashboard/dashboard_screen.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('E2E: arranque limpio, dashboard y navegación de pestañas', (
    WidgetTester tester,
  ) async {
    // Estado limpio + login como invitado + selección de equipo + seed.
    await cleanLocalState();
    await bootAndLogin(tester);
    await selectTeamAndSeed(tester);

    // ── Dashboard ───────────────────────────────────────────────────────────
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.text('PRÓXIMO PARTIDO'), findsOneWidget);
    // El header muestra la jornada actual (Jornada 1 tras el seed).
    expect(find.textContaining('J1/38'), findsWidgets);

    // ── Buzón ────────────────────────────────────────────────────────────────
    await tapNavIcon(tester, Icons.mail_outline_rounded);
    await waitFor(tester, find.text('BUZÓN'), reason: 'tab Buzón');

    // ── Mundo ────────────────────────────────────────────────────────────────
    await tapNavIcon(tester, Icons.leaderboard_rounded);
    await waitFor(tester, find.text('NOTICIAS'), reason: 'tab Mundo');

    // ── Ajustes ──────────────────────────────────────────────────────────────
    await tapNavIcon(tester, Icons.settings_rounded);
    await waitFor(tester, find.text('AJUSTES'), reason: 'tab Ajustes');

    // ── Volver al Inicio ─────────────────────────────────────────────────────
    await tapNavIcon(tester, Icons.home_rounded);
    await waitFor(
      tester,
      find.byType(DashboardScreen),
      reason: 'vuelta al dashboard',
    );

    expect(tester.takeException(), isNull);
  });
}
