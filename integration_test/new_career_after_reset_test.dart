import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:futbol_manager/main.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/views/main_navigation_screen.dart';
import 'package:futbol_manager/views/dashboard/dashboard_screen.dart';
import 'package:futbol_manager/core/ui/fm_bottom_nav_bar.dart';

/// Reproducción del bug: tras "Empezar nueva partida" (restablecer cuenta),
/// elegir un nuevo equipo y CONFIRMAR no navega al juego.
Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(minutes: 3),
  String? reason,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (finder.evaluate().isNotEmpty) return;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  }
  fail(
    'Timeout (${timeout.inSeconds}s) esperando por '
    '${reason ?? finder.toString()}',
  );
}

Future<void> _selectSpainTeam(
  WidgetTester tester,
  String teamName,
) async {
  await tester.tap(find.text('España'));
  await _waitFor(tester, find.text('La Liga'), reason: 'pestañas de división');
  await tester.tap(find.text('La Liga'));
  await _waitFor(tester, find.text(teamName), reason: 'grid de equipos');
  await tester.ensureVisible(find.text(teamName));
  await tester.tap(find.text(teamName));
  await _waitFor(
    tester,
    find.text('CONFIRMAR SELECCIÓN'),
    reason: 'botón de confirmación',
  );
  await tester.tap(find.text('CONFIRMAR SELECCIÓN'));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Restablecer cuenta y empezar con otro equipo funciona',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final dm = DataManager();
      await dm.initialize();
      await dm.database.clearAllData();

      // ── 1) Carrera inicial con Real Madrid ────────────────────────────
      await tester.pumpWidget(const FutbolManagerAppLoader());
      await _waitFor(tester, find.text('Empezar a jugar'));
      await tester.tap(find.text('Empezar a jugar'));
      await _waitFor(tester, find.text('España'), reason: 'selección de país');
      await _selectSpainTeam(tester, 'Real Madrid CF');
      await _waitFor(
        tester,
        find.byType(MainNavigationScreen),
        timeout: const Duration(minutes: 6),
        reason: 'primera carrera creada',
      );
      await _waitFor(tester, find.text('Comenzar Temporada'));
      await tester.tap(find.text('Comenzar Temporada'));
      await tester.pump(const Duration(milliseconds: 400));

      // ── 2) Restablecer: Ajustes → Cuenta → Empezar nueva partida ─────
      final navBar = find.byType(FmBottomNavBar);
      await tester.tap(
        find.descendant(of: navBar, matching: find.byIcon(Icons.settings_rounded)),
      );
      await _waitFor(tester, find.text('AJUSTES'), reason: 'pantalla AJUSTES');
      await tester.tap(find.text('Cuenta'));
      await _waitFor(
        tester,
        find.text('Empezar nueva partida'),
        reason: 'pantalla CUENTA',
      );
      await tester.ensureVisible(find.text('Empezar nueva partida'));
      await tester.tap(find.text('Empezar nueva partida'));
      await _waitFor(
        tester,
        find.text('Borrar y empezar'),
        reason: 'diálogo de confirmación',
      );
      await tester.tap(find.text('Borrar y empezar'));
      await _waitFor(
        tester,
        find.text('ELIGE TU PAÍS'),
        reason: 'retorno a selección de país',
      );

      // ── 3) Nueva carrera con FC Barcelona ─────────────────────────────
      await _selectSpainTeam(tester, 'FC Barcelona');
      await _waitFor(
        tester,
        find.byType(MainNavigationScreen),
        timeout: const Duration(minutes: 6),
        reason: 'segunda carrera creada (BUG: aquí se queda colgado)',
      );

      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
