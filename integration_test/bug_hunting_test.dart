import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:futbol_manager/views/dashboard/dashboard_screen.dart';
import 'package:futbol_manager/core/ui/fm_bottom_nav_bar.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('El estado no se pierde al navegar entre pestañas repetidamente', (
    WidgetTester tester,
  ) async {
    await cleanLocalState();
    await bootAndLogin(tester);
    await selectTeamAndSeed(tester);

    expect(find.byType(DashboardScreen), findsOneWidget);

    // Navegar Buzón ↔ Inicio varias veces: el dashboard debe seguir intacto.
    for (var i = 0; i < 3; i++) {
      await tapNavIcon(tester, Icons.mail_outline_rounded);
      await waitFor(tester, find.text('BUZÓN'), reason: 'Buzón (vuelta $i)');
      await tapNavIcon(tester, Icons.home_rounded);
      await waitFor(
        tester,
        find.byType(DashboardScreen),
        reason: 'Dashboard (vuelta $i)',
      );
    }

    // Los datos del dashboard se conservan tras el vaivén.
    expect(find.text('PRÓXIMO PARTIDO'), findsOneWidget);
    expect(find.textContaining('J1/38'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Taps rápidos (double tap) en la bottom nav no crashean', (
    WidgetTester tester,
  ) async {
    await cleanLocalState();
    await bootAndLogin(tester);
    await selectTeamAndSeed(tester);

    // Doble tap inmediato sobre los iconos de la barra inferior.
    await tester.tap(
      find.descendant(
        of: find.byType(FmBottomNavBar),
        matching: find.byIcon(Icons.mail_outline_rounded),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(
      find.descendant(
        of: find.byType(FmBottomNavBar),
        matching: find.byIcon(Icons.mail_outline_rounded),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(
      find.descendant(
        of: find.byType(FmBottomNavBar),
        matching: find.byIcon(Icons.home_rounded),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(
      find.descendant(
        of: find.byType(FmBottomNavBar),
        matching: find.byIcon(Icons.home_rounded),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await waitFor(
      tester,
      find.byType(DashboardScreen),
      reason: 'dashboard tras doble tap',
    );
    expect(tester.takeException(), isNull);
  });
}
