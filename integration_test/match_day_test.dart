import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/views/dashboard/dashboard_screen.dart';
import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Dos jornadas consecutivas y persistencia de los resultados', (
    t,
  ) async {
    // Este recorrido crea una carrera nueva. Proteger partidas normales.
    final dataDir = await getApplicationSupportDirectory();
    expect(
      dataDir.path.split('/'),
      contains('com.futbolmanager.app.qa20261221'),
      reason: 'Usar el paquete Android aislado de QA.',
    );
    // Evitar que miles de trazas de escritura oculten los fallos de Flutter.
    final oldPrint = debugPrint;
    addTearDown(() => debugPrint = oldPrint);
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message?.contains('💾 DATA |') == true) return;
      debugPrintSynchronously(message, wrapWidth: wrapWidth);
    };
    await cleanLocalState();
    await bootAndLogin(t);
    await selectTeamAndSeed(t);
    final dm = DataManager();
    final initial = (await dm.gameStateRepository.getGameState())!;
    expect(initial.currentGameweek, 1);
    final league = initial.leagueId!;
    for (var week = 1; week <= 2; week++) {
      final scheduled = await dm.matchRepository.getMatchesByGameweek(
        league,
        week,
      );
      expect(scheduled, hasLength(10));
      expect(scheduled.every((m) => m.status != 'finished'), isTrue);
      debugPrint('QA: calendario semanal correcto');
      await tapNavIcon(t, Icons.sports_soccer_rounded);
      final start = find.text('INICIAR PARTIDO');
      await waitFor(t, start, reason: 'inicio de partido');
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(start);
      debugPrint('QA: partido iniciado');
      final next = find.text('Continuar');
      await waitFor(t, next, reason: 'final de partido');
      await t.pump(const Duration(milliseconds: 500));
      final watch = Stopwatch()..start();
      await t.tap(next);
      await waitFor(
        t,
        find.byType(DashboardScreen),
        reason: 'regreso a inicio',
      );
      final dashboardMs = watch.elapsedMilliseconds;
      await t.pump(const Duration(seconds: 1));
      final state = (await dm.gameStateRepository.getGameState())!;
      debugPrint(
        'QA: avance en ${watch.elapsedMilliseconds} ms, jornada ${state.currentGameweek}, inicio visible en ${dashboardMs} ms',
      );
      expect(state.currentGameweek, week + 1);
      expect(state.teamId, initial.teamId);
      final results = await dm.matchRepository.getMatchesByGameweek(
        league,
        week,
      );
      expect(
        results.map((m) => m.id),
        unorderedEquals(scheduled.map((m) => m.id)),
      );
      expect(results.every((m) => m.status == 'finished'), isTrue);
      expect(
        results.where(
          (m) => m.homeTeamId == state.teamId || m.awayTeamId == state.teamId,
        ),
        hasLength(1),
      );
      expect(t.takeException(), isNull);
      debugPrint('QA: jornada $week, diez partidos finalizados');
    }
    final active = await dm.playerRepository.getAllPlayers(limit: 10000);
    expect(active.length, greaterThan(2500));
    expect(
      active
          .where((p) => p.transferStatus != 'retired')
          .every(
            (p) =>
                p.speed != null &&
                p.physical != null &&
                p.technique != null &&
                p.rating >= 1 &&
                p.rating <= 99 &&
                p.currentForm.isFinite,
          ),
      isTrue,
      reason: 'Atributos completos tras dos jornadas',
    );
  });
}
