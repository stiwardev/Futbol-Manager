library;

import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/state/game_state.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:futbol_manager/views/dashboard/dashboard_screen.dart';
import 'package:futbol_manager/views/inbox/inbox_screen.dart';
import 'package:futbol_manager/views/market/market_screen.dart';

import 'helpers/test_data_builder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Bug Regression Visual - Pantallas Clave', () {
    late DataManager dataManager;
    late String teamId;
    late String competitionId;

    Future<void> pumpForRender(WidgetTester tester) async {
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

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
          state: GameState(fundsMillions: 50, energyPct: 95, approvalPct: 85),
          child: MaterialApp(theme: ThemeData.dark(), home: screen),
        ),
      );
    }

    setUp(() async {
      dataManager = DataManager.test();
      await dataManager.initialize();

      teamId = 'visual_team_001';
      competitionId = 'visual_competition_001';

      await dataManager.database
          .into(dataManager.database.competitions)
          .insert(
            db.CompetitionsCompanion(
              id: drift.Value(competitionId),
              name: const drift.Value('Visual Test League'),
              type: const drift.Value('league'),
              country: const drift.Value('España'),
              tier: const drift.Value(1),
              currentSeason: const drift.Value('2026/2027'),
              createdAt: drift.Value(DateTime.now()),
            ),
          );

      await dataManager.database.insertTeam(
        db.TeamsCompanion(
          id: drift.Value(teamId),
          name: const drift.Value('Visual FC'),
          shortName: const drift.Value('VFC'),
          leagueId: drift.Value(competitionId),
          stadiumName: const drift.Value('Visual Stadium'),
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
      await dataManager.database.clearAllData();
      await dataManager.dispose();
    });

    testWidgets('no hay errores visuales en tamaños críticos', (tester) async {
      final screenSizes = <Size>[
        const Size(320, 568),
        const Size(360, 640),
        const Size(768, 1024),
      ];

      final screens = <Widget>[
        const DashboardScreen(),
        const MarketScreen(),
        const InboxScreen(),
      ];

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final size in screenSizes) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        for (final screen in screens) {
          await tester.pumpWidget(wrapScreen(screen));
          await pumpForRender(tester);

          expect(
            tester.takeException(),
            isNull,
            reason:
                '${screen.runtimeType} no debe tener overflow ni errores en ${size.width}x${size.height}',
          );

          await cleanupWidgetTree(tester);
        }
      }
    });
  });
}
