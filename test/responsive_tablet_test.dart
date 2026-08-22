/// ═══════════════════════════════════════════════════════════════════════════
/// TEST RESPONSIVE MULTI-DISPOSITIVO - Tablet y Desktop
/// ═══════════════════════════════════════════════════════════════════════════
///
/// Las golden tests previas solo cubrían tamaños de móvil fijos. Este archivo
/// renderiza las pantallas principales en los breakpoints reales de hardware:
///
///   - 360x640    → móvil estándar
///   - 768x1024   → tablet vertical (iPad)
///   - 1024x768   → tablet horizontal (iPad girado)  ← antes sin cubrir
///   - 1280x800   → portátil / tablet grande
///   - 1920x1080  → desktop
///
/// Por cada combinación pantalla×tamaño se verifica que no haya excepciones
/// ni overflows de RenderFlex (takeException las captura vía FlutterError).
library;

import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/state/game_state.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:futbol_manager/main.dart';
import 'package:futbol_manager/views/calendar/season_calendar_screen.dart';
import 'package:futbol_manager/views/competitions/competitions_screen.dart';
import 'package:futbol_manager/views/dashboard/dashboard_screen.dart';
import 'package:futbol_manager/views/finances/finances_screen.dart';
import 'package:futbol_manager/views/inbox/inbox_screen.dart';
import 'package:futbol_manager/views/league/league_table_screen.dart';
import 'package:futbol_manager/views/market/market_screen.dart';
import 'package:futbol_manager/views/objectives/season_objectives_screen.dart';
import 'package:futbol_manager/views/squad/squad_screen.dart';
import 'package:futbol_manager/views/tactics/tactics_screen.dart';

import 'helpers/test_data_builder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('📱 RESPONSIVE: pantallas principales en tablet/desktop', () {
    late DataManager dataManager;

    Future<void> pumpForRender(WidgetTester tester) async {
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    /// Desmonta la pantalla actual y drena microtasks/timers pendientes.
    /// Sin esto, los streams de Drift / timers periódicos de alguna pantalla
    /// quedan vivos al cerrar el test → "Timer is still pending".
    Future<void> cleanupWidgetTree(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.idle();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
    }

    Widget wrapScreen(Widget screen) {
      return DataManagerProvider(
        dataManager: dataManager,
        child: GameStateScope(
          state: GameState(fundsMillions: 65, energyPct: 95, approvalPct: 85),
          child: MaterialApp(theme: ThemeData.dark(), home: screen),
        ),
      );
    }

    setUp(() async {
      db.AppDatabase.resetInstances();
      dataManager = DataManager.test();
      await dataManager.initialize();

      const teamId = 'responsive_team_001';
      const competitionId = 'responsive_competition_001';

      await dataManager.database
          .into(dataManager.database.competitions)
          .insert(
            db.CompetitionsCompanion(
              id: const drift.Value(competitionId),
              name: const drift.Value('Responsive Test League'),
              type: const drift.Value('league'),
              country: const drift.Value('España'),
              tier: const drift.Value(1),
              currentSeason: const drift.Value('2026/2027'),
              createdAt: drift.Value(DateTime.now()),
            ),
          );

      await dataManager.database.insertTeam(
        db.TeamsCompanion(
          id: const drift.Value(teamId),
          name: const drift.Value('Responsive FC'),
          shortName: const drift.Value('RFC'),
          leagueId: const drift.Value(competitionId),
          stadiumName: const drift.Value('Responsive Stadium'),
          city: const drift.Value('Test City'),
          country: const drift.Value('España'),
          overallRating: const drift.Value(78),
          reputation: const drift.Value(74),
          budgetMillions: const drift.Value(65),
          createdAt: drift.Value(DateTime.now()),
        ),
      );

      final players = TestTeamFactory.createAverageTeam(teamId);
      for (final player in players) {
        await dataManager.database
            .into(dataManager.database.players)
            .insertOnConflictUpdate(player.toCompanion(true));
      }

      await dataManager.gameStateRepository.saveGameState(
        fundsMillions: 65,
        energyPct: 95,
        approvalPct: 85,
        currentSeason: '2026/2027',
        currentGameweek: 5,
        teamId: teamId,
        leagueId: competitionId,
        triggerSync: false,
      );
    });

    tearDown(() async {
      try {
        await dataManager.database.clearAllData();
      } catch (_) {}
      try {
        await dataManager.dispose();
      } catch (_) {}
    });

    testWidgets('sin overflows ni errores en todos los tamaños', (
      tester,
    ) async {
      final sizes = <Size>[
        const Size(360, 640), // móvil
        const Size(768, 1024), // tablet vertical
        const Size(1024, 768), // tablet horizontal (antes sin cubrir)
        const Size(1280, 800), // portátil
        const Size(1920, 1080), // desktop
      ];

      final screens = <(String, Widget)>[
        ('DashboardScreen', const DashboardScreen()),
        ('SquadScreen', const SquadScreen()),
        ('TacticsScreen', const TacticsScreen()),
        ('MarketScreen', const MarketScreen()),
        ('LeagueTableScreen', const LeagueTableScreen()),
        ('FinancesScreen', const FinancesScreen()),
        ('InboxScreen', const InboxScreen()),
        ('CompetitionsScreen', const CompetitionsScreen()),
        ('SeasonCalendarScreen', const SeasonCalendarScreen()),
        ('SeasonObjectivesScreen', const SeasonObjectivesScreen()),
      ];

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final size in sizes) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        for (final (name, screen) in screens) {
          try {
            await tester.pumpWidget(wrapScreen(screen));
            await pumpForRender(tester);

            // takeException devuelve una por llamada: drenar todas.
            Object? error;
            var count = 0;
            while ((error = tester.takeException()) != null) {
              count++;
              expect(
                error,
                isNull,
                reason:
                    '$name en ${size.width}x${size.height}: $error '
                    '(error #$count)',
              );
            }
          } finally {
            // Siempre desmontar aunque falle un expect: si el árbol queda
            // montado, los streams de Drift / timers vivos bloquean el
            // teardown y el runner entero se cuelga sin terminar jamás.
            await cleanupWidgetTree(tester);
          }
        }
      }
    });
  });
}
