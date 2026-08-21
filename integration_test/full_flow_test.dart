import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:futbol_manager/main.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/views/main_navigation_screen.dart';
import 'package:futbol_manager/views/dashboard/dashboard_screen.dart';
import 'package:futbol_manager/core/ui/fm_bottom_nav_bar.dart';

/// Espera (en tiempo real) hasta que [finder] encuentre al menos un widget.
/// Usamos pump manual en vez de pumpAndSettle porque hay animaciones
/// infinitas (spinners, StreamBuilders) que harían agotar el timeout de
/// pumpAndSettle durante el seed del mundo de juego.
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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Flujo completo: login → selección → dashboard → navegación',
    (WidgetTester tester) async {
      // ─────────────────────────────────────────────────────────────────────
      // 0) Estado limpio e independiente de ejecuciones previas del device:
      //    - SharedPreferences: sin id de invitado ni flags de bienvenida.
      //    - Base de datos local: sin partida antigua (si no, la app
      //      "reanudaría" y el flujo saltaría la selección de equipo).
      // DataManager es singleton, así que lo inicializamos y limpiamos antes
      // de arrancar la app; el loader reutilizará esta instancia.
      // ─────────────────────────────────────────────────────────────────────
      SharedPreferences.setMockInitialValues({});
      final dm = DataManager();
      await dm.initialize();
      await dm.database.clearAllData();

      // ── 1) Arrancar la app ───────────────────────────────────────────────
      await tester.pumpWidget(const FutbolManagerAppLoader());
      await _waitFor(
        tester,
        find.text('Continuar como invitado'),
        reason: 'pantalla de login',
      );

      // ── 2) Login como invitado → selección de país ───────────────────────
      await tester.tap(find.text('Continuar como invitado'));
      await _waitFor(
        tester,
        find.text('España'),
        reason: 'pantalla de selección de país',
      );

      // ── 3) Seleccionar país, división y equipo ───────────────────────────
      await tester.tap(find.text('España'));
      // Tras elegir país se cargan los JSON de ligas (spinner infinito),
      // así que esperamos a que aparezca la pestaña de división.
      await _waitFor(
        tester,
        find.text('La Liga'),
        reason: 'pestañas de división',
      );
      await tester.tap(find.text('La Liga'));
      await _waitFor(
        tester,
        find.text('Real Madrid CF'),
        reason: 'grid de equipos de La Liga',
      );
      await tester.ensureVisible(find.text('Real Madrid CF'));
      await tester.tap(find.text('Real Madrid CF'));
      await _waitFor(
        tester,
        find.text('CONFIRMAR SELECCIÓN'),
        reason: 'botón de confirmación de equipo',
      );
      // El botón vive en el header fijo (siempre visible), sin scroll.
      await tester.tap(find.text('CONFIRMAR SELECCIÓN'));

      // ── 4) Creación del mundo de juego (diálogo no descartable) ──────────
      // El diálogo muestra un CircularProgressIndicator infinito, por lo que
      // pumpAndSettle agotaría su timeout; esperamos la navegación final.
      await _waitFor(
        tester,
        find.byType(MainNavigationScreen),
        timeout: const Duration(minutes: 6),
        reason: 'navegación principal tras el seed',
      );

      // ── 5) Dashboard + diálogo de bienvenida de la Directiva ─────────────
      expect(find.byType(DashboardScreen), findsOneWidget);
      await _waitFor(
        tester,
        find.text('Comenzar Temporada'),
        reason: 'diálogo de bienvenida',
      );
      await tester.tap(find.text('Comenzar Temporada'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(DashboardScreen), findsOneWidget);

      // ── 6) Navegación entre pestañas (iconos reales de la bottom nav) ────
      final navBar = find.byType(FmBottomNavBar);
      expect(navBar, findsOneWidget);

      // Ir al Buzón (icono real: Icons.mail_outline_rounded)
      await tester.tap(
        find.descendant(
          of: navBar,
          matching: find.byIcon(Icons.mail_outline_rounded),
        ),
      );
      await _waitFor(
        tester,
        find.text('BUZÓN'),
        reason: 'pantalla de buzón',
      );

      // Volver al Inicio (icono real: Icons.home_rounded)
      await tester.tap(
        find.descendant(
          of: navBar,
          matching: find.byIcon(Icons.home_rounded),
        ),
      );
      await _waitFor(
        tester,
        find.byType(DashboardScreen),
        reason: 'vuelta al dashboard',
      );

      expect(tester.takeException(), isNull);
    },
  );
}
