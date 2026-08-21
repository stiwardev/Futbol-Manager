import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:futbol_manager/main.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/views/main_navigation_screen.dart';
import 'package:futbol_manager/core/ui/fm_bottom_nav_bar.dart';

/// Espera (en tiempo real) hasta que [finder] encuentre al menos un widget.
///
/// Usamos pump manual en vez de pumpAndSettle porque la app tiene
/// animaciones infinitas (spinners, StreamBuilders) que agotarían el timeout
/// de pumpAndSettle (p. ej. durante el seed del mundo de juego).
Future<void> waitFor(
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

/// Deja SharedPreferences y la BD local en blanco, independiente de
/// ejecuciones previas del dispositivo (si no, la app "reanudaría" una
/// partida antigua y el flujo saltaría la selección de equipo).
///
/// DataManager es singleton: lo inicializamos y limpiamos antes de arrancar
/// la app; el loader reutilizará esta misma instancia.
Future<void> cleanLocalState() async {
  SharedPreferences.setMockInitialValues({});
  final dm = DataManager();
  await dm.initialize();
  await dm.database.clearAllData();
}

/// Arranca la app y entra como invitado hasta la selección de país.
Future<void> bootAndLogin(WidgetTester tester) async {
  await tester.pumpWidget(const FutbolManagerAppLoader());
  await waitFor(
    tester,
    find.text('Continuar como invitado'),
    reason: 'pantalla de login',
  );
  await tester.tap(find.text('Continuar como invitado'));
  await waitFor(
    tester,
    find.text('España'),
    reason: 'selección de país',
  );
}

/// Selecciona país/división/equipo, confirma y espera hasta el
/// MainNavigationScreen, cerrando el diálogo de bienvenida si aparece.
Future<void> selectTeamAndSeed(
  WidgetTester tester, {
  String team = 'Real Madrid CF',
}) async {
  await tester.tap(find.text('España'));
  await waitFor(
    tester,
    find.text('La Liga'),
    reason: 'pestañas de división',
  );
  await tester.tap(find.text('La Liga'));
  await waitFor(tester, find.text(team), reason: 'equipos de La Liga');
  await tester.ensureVisible(find.text(team));
  await tester.tap(find.text(team));
  await waitFor(
    tester,
    find.text('CONFIRMAR SELECCIÓN'),
    reason: 'botón de confirmación',
  );
  // El botón vive en el header fijo (siempre visible), sin scroll.
  await tester.tap(find.text('CONFIRMAR SELECCIÓN'));
  await waitFor(
    tester,
    find.byType(MainNavigationScreen),
    timeout: const Duration(minutes: 6),
    reason: 'navegación principal tras el seed',
  );
  await dismissWelcomeDialog(tester);
}

/// Cierra el diálogo de bienvenida de la Directiva (aparece siempre en un
/// arranque con estado limpio).
Future<void> dismissWelcomeDialog(WidgetTester tester) async {
  await waitFor(
    tester,
    find.text('Comenzar Temporada'),
    timeout: const Duration(seconds: 60),
    reason: 'diálogo de bienvenida',
  );
  await tester.tap(find.text('Comenzar Temporada'));
  await tester.pump(const Duration(milliseconds: 400));
}

/// Toca un icono de la bottom nav (acotado a la barra para evitar
/// coincidencias con iconos iguales dentro de las pantallas).
Future<void> tapNavIcon(WidgetTester tester, IconData icon) async {
  await tester.tap(
    find.descendant(
      of: find.byType(FmBottomNavBar),
      matching: find.byIcon(icon),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
}
