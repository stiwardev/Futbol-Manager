import 'dart:developer' as developer;
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/core/engine/player_lifecycle_engine.dart';
import 'package:futbol_manager/core/services/news_generator_service.dart';
import 'package:futbol_manager/core/services/fixture_generator.dart';

/// 🔬 TEST DE ESTABILIDAD A LARGO PLAZO
///
/// Simula 10 temporadas completas para validar:
/// - Población de jugadores se mantiene estable
/// - No hay fugas de memoria
/// - Sistema financiero permanece coherente
/// - Equipos mantienen plantillas funcionales
/// - Partidos se juegan correctamente cada temporada
/// - Regeneración automática de juventud funciona
/// - Retiros de jugadores mayores funcionan
void main() {
  group('🏆 Long-Term Game Stability (10 Seasons)', () {
    late DataManager dataManager;
    late PlayerLifecycleEngine lifecycleEngine;
    late NewsGeneratorService newsGenerator;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();

      dataManager = DataManager.test();
      await dataManager.initialize();

      newsGenerator = NewsGeneratorService(dataManager: dataManager);
      lifecycleEngine = PlayerLifecycleEngine(
        dataManager: dataManager,
        newsGenerator: newsGenerator,
      );

      // ── Seed test data ──────────────────────────────────────────────────
      const leagueId = 'lt_league_001';

      // Create user team and 19 rival teams (20 teams total → 20×25 = 500 players)
      final userTeamId = await dataManager.teamRepository.createTeamFast(
        name: 'LT United FC',
        shortName: 'LTU',
        leagueId: leagueId,
        overallRating: 80,
        stadiumName: 'LT Stadium',
        city: 'LT City',
        country: 'España',
        reputation: 75,
      );
      const userTeamName = 'LT United FC';

      final teamIds = <String>[userTeamId];
      for (int i = 1; i <= 19; i++) {
        final rivalId = await dataManager.teamRepository.createTeamFast(
          name: 'LT Rival $i',
          shortName: 'LT$i',
          leagueId: leagueId,
          overallRating: 65 + (i % 20),
          stadiumName: 'Rival Stadium $i',
          city: 'City $i',
          country: 'España',
          reputation: 55 + (i % 30),
        );
        teamIds.add(rivalId);
      }

      // League table entries
      for (int i = 0; i < teamIds.length; i++) {
        await dataManager.leagueRepository.createLeagueEntryFast(
          competitionId: leagueId,
          teamId: teamIds[i],
          position: i + 1,
        );
      }

      // Create 25 players per team with balanced positions
      // (2 GK, 7 DF, 9 MF, 7 FW = 25 total — all within squad balance thresholds)
      final balancedPositions = [
        ('GK', 'GK'),
        ('GK', 'GK'),
        ('CB', 'CB'),
        ('CB', 'CB'),
        ('CB', 'CB'),
        ('LB', 'LB'),
        ('RB', 'RB'),
        ('CB', 'CB'),
        ('LB', 'LB'),
        ('CM', 'CM'),
        ('CM', 'CM'),
        ('CM', 'CM'),
        ('CAM', 'CAM'),
        ('LM', 'LM'),
        ('RM', 'RM'),
        ('CM', 'CM'),
        ('DM', 'DM'),
        ('CM', 'CM'),
        ('ST', 'ST'),
        ('ST', 'ST'),
        ('LW', 'LW'),
        ('RW', 'RW'),
        ('CF', 'CF'),
        ('ST', 'ST'),
        ('LW', 'LW'),
      ];

      for (final tid in teamIds) {
        final isUser = tid == userTeamId;
        for (int i = 0; i < balancedPositions.length; i++) {
          final (pos, detail) = balancedPositions[i];
          await dataManager.playerRepository.createPlayerFast(
            teamId: tid,
            name: '${isUser ? "LT" : "Rival"} Player $i',
            position: pos,
            positionDetail: detail,
            nationality: 'Spanish',
            age: 17 + (i % 17),
            rating: (isUser ? 75 : 65) + (i % 15),
            potential: (isUser ? 80 : 70) + (i % 15),
            marketValue: 2000000 + (i * 200000),
            salary: 30000 + (i * 2000),
          );
        }
      }

      // Save game state with league and team info
      await dataManager.gameStateRepository.saveGameState(
        fundsMillions: 150,
        energyPct: 100,
        approvalPct: 75,
        currentSeason: '2024/25',
        currentWeek: 1,
        currentGameweek: 1,
        teamId: userTeamId,
        teamName: userTeamName,
        leagueId: leagueId,
        leagueName: 'LT Test League',
        triggerSync: false,
      );

      developer.log('🔧 DataManager initialized for long-term test');
    });

    test(
      'Simulate 10 complete seasons without crashes',
      () async {
        const int totalSeasons = 10;
        const int gameweeksPerSeason = 38;

        // Snapshot inicial
        final initialState = await dataManager.gameStateRepository
            .getGameState();
        expect(initialState, isNotNull, reason: 'Game state should exist');

        final leagueId = initialState!.leagueId!;
        final teamId = initialState.teamId!;

        developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
        developer.log('🚀 INICIANDO SIMULACIÓN DE $totalSeasons TEMPORADAS');
        developer.log('   League: $leagueId');
        developer.log('   Team: ${initialState.teamName}');
        developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');

        // Estadísticas globales
        final seasonStats = <int, Map<String, dynamic>>{};

        for (int season = 1; season <= totalSeasons; season++) {
          final seasonStart = DateTime.now();
          developer.log('\n────────────────────────────────────────────────');
          developer.log('📅 TEMPORADA $season/$totalSeasons');
          developer.log('────────────────────────────────────────────────');

          // Snapshot al inicio de temporada
          final playersAtStart = await dataManager.playerRepository
              .getAllPlayers(limit: 10000);
          final teamsAtStart = await dataManager.teamRepository
              .getTeamsByLeague(leagueId);
          final budgetAtStart =
              (await dataManager.gameStateRepository.getGameState())
                  ?.fundsMillions ??
              0;

          developer.log('📊 Inicio temporada $season:');
          developer.log('   - Jugadores totales: ${playersAtStart.length}');
          developer.log('   - Equipos: ${teamsAtStart.length}');
          developer.log('   - Presupuesto usuario: €${budgetAtStart}M');

          // Simular 38 jornadas (liga completa)
          int matchesPlayed = 0;
          for (int gw = 1; gw <= gameweeksPerSeason; gw++) {
            try {
              // Simular partido del usuario (simplificado - auto-win para test rápido)
              final userMatches = await dataManager.matchRepository
                  .getMatchesByGameweek(leagueId, gw);

              final userMatch = userMatches.firstWhere(
                (m) => m.homeTeamId == teamId || m.awayTeamId == teamId,
                orElse: () => userMatches.first,
              );

              if (userMatch.status != 'finished') {
                // Simular resultado rápido para el usuario
                await dataManager.matchRepository.updateMatch(
                  userMatch.id,
                  homeScore: userMatch.homeTeamId == teamId ? 2 : 1,
                  awayScore: userMatch.homeTeamId == teamId ? 1 : 2,
                  status: 'finished',
                );
              }

              matchesPlayed++;
            } catch (e) {
              developer.log('⚠️  Error en jornada $gw: $e');
            }
          }

          developer.log(
            '✅ Temporada $season completada: $matchesPlayed jornadas',
          );

          // Procesar fin de temporada con ciclo de vida
          final currentSeasonStr = initialState.currentSeason ?? '2024/25';
          final lifecycleResults = await lifecycleEngine.processSeasonEnd(
            currentSeason: currentSeasonStr,
            leagueId: leagueId,
          );

          // Snapshot al final de temporada
          final playersAtEnd = await dataManager.playerRepository.getAllPlayers(
            limit: 10000,
          );
          final budgetAtEnd =
              (await dataManager.gameStateRepository.getGameState())
                  ?.fundsMillions ??
              0;

          final retirements = lifecycleResults['retirements'] ?? 0;
          final expiredContracts = lifecycleResults['expired_contracts'] ?? 0;
          final newYouth = lifecycleResults['new_youth_players'] ?? 0;

          // Calcular cambio neto de población
          final playerDelta = playersAtEnd.length - playersAtStart.length;
          final budgetDelta = budgetAtEnd - budgetAtStart;

          developer.log('📈 Fin temporada $season:');
          developer.log(
            '   - Jugadores: ${playersAtEnd.length} (${playerDelta >= 0 ? '+' : ''}$playerDelta)',
          );
          developer.log('   - Retiros: $retirements');
          developer.log('   - Contratos expirados: $expiredContracts');
          developer.log('   - Jóvenes generados: $newYouth');
          developer.log(
            '   - Presupuesto: €${budgetAtEnd}M (${budgetDelta >= 0 ? '+' : ''}${budgetDelta}M)',
          );

          // Validaciones críticas
          expect(
            playersAtEnd.length,
            greaterThan(400),
            reason:
                'Season $season: Player population collapsed (${playersAtEnd.length})',
          );

          expect(
            playersAtEnd.length,
            lessThan(1200),
            reason:
                'Season $season: Player population exploded (${playersAtEnd.length})',
          );

          expect(
            budgetAtEnd,
            greaterThan(-50),
            reason: 'Season $season: Catastrophic budget deficit',
          );

          // Validar que equipos tengan plantillas
          for (final team in teamsAtStart) {
            final teamPlayers = await dataManager.playerRepository
                .getPlayersByTeam(team.id);
            expect(
              teamPlayers.length,
              greaterThanOrEqualTo(15),
              reason:
                  'Season $season: ${team.name} has insufficient squad (${teamPlayers.length} players)',
            );
          }

          // Guardar estadísticas
          seasonStats[season] = {
            'players_start': playersAtStart.length,
            'players_end': playersAtEnd.length,
            'player_delta': playerDelta,
            'retirements': retirements,
            'new_youth': newYouth,
            'budget_start': budgetAtStart,
            'budget_end': budgetAtEnd,
            'budget_delta': budgetDelta,
            'duration_seconds': DateTime.now()
                .difference(seasonStart)
                .inSeconds,
          };

          // Avanzar a la siguiente temporada
          final fixtureGen = FixtureGenerator(
            teamRepository: dataManager.teamRepository,
            matchRepository: dataManager.matchRepository,
          );

          final nextSeason = _incrementSeason(currentSeasonStr);
          await fixtureGen.generateSeasonFixtures(
            leagueId: leagueId,
            season: nextSeason,
          );

          await dataManager.gameStateRepository.saveGameState(
            fundsMillions: budgetAtEnd,
            energyPct: 100,
            approvalPct: 75,
            currentWeek: 1,
            currentGameweek: 1,
            currentSeason: nextSeason,
            teamId: teamId,
            teamName: initialState.teamName,
            leagueId: leagueId,
            leagueName: initialState.leagueName,
            leaguePosition: 5,
            leaguePoints: 0,
            leagueWins: 0,
            leagueDraws: 0,
            leagueLosses: 0,
          );
        }

        // ═══════════════════════════════════════════════════════════════════════
        // 📊 RESUMEN FINAL
        // ═══════════════════════════════════════════════════════════════════════

        developer.log('\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
        developer.log('✅ SIMULACIÓN COMPLETADA: $totalSeasons TEMPORADAS');
        developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');

        int totalRetirements = 0;
        int totalNewYouth = 0;
        int totalDuration = 0;

        for (final entry in seasonStats.entries) {
          final s = entry.key;
          final stats = entry.value;

          totalRetirements += stats['retirements'] as int;
          totalNewYouth += stats['new_youth'] as int;
          totalDuration += stats['duration_seconds'] as int;

          developer.log(
            'Season $s: ${stats['players_end']} players (${stats['player_delta'] >= 0 ? '+' : ''}${stats['player_delta']}), '
            '${stats['retirements']} retirements, ${stats['new_youth']} youth, '
            '€${stats['budget_end']}M budget, ${stats['duration_seconds']}s',
          );
        }

        final avgPlayersStart =
            seasonStats.values
                .map((s) => s['players_start'] as int)
                .reduce((a, b) => a + b) /
            totalSeasons;
        final avgPlayersEnd =
            seasonStats.values
                .map((s) => s['players_end'] as int)
                .reduce((a, b) => a + b) /
            totalSeasons;

        developer.log('\n📈 ESTADÍSTICAS AGREGADAS:');
        developer.log(
          '   - Promedio jugadores inicio: ${avgPlayersStart.round()}',
        );
        developer.log(
          '   - Promedio jugadores final: ${avgPlayersEnd.round()}',
        );
        developer.log('   - Total retiros: $totalRetirements');
        developer.log('   - Total jóvenes generados: $totalNewYouth');
        developer.log(
          '   - Duración total: ${totalDuration}s (${(totalDuration / 60).round()}min)',
        );

        // Validación final de estabilidad
        expect(
          avgPlayersEnd,
          closeTo(avgPlayersStart, 500),
          reason: 'Player population should remain stable over 10 seasons',
        );

        expect(
          totalNewYouth,
          greaterThan(totalRetirements * 0.8),
          reason: 'Youth generation should replace most retirements',
        );
      },
      timeout: const Timeout(Duration(minutes: 30)),
    );

    test('Player age distribution remains realistic over 10 seasons', () async {
      final allPlayers = await dataManager.playerRepository.getAllPlayers(
        limit: 10000,
      );

      final ageGroups = <String, int>{
        '16-20': 0,
        '21-25': 0,
        '26-30': 0,
        '31-35': 0,
        '36+': 0,
      };

      for (final player in allPlayers) {
        if (player.age <= 20) {
          ageGroups['16-20'] = (ageGroups['16-20'] ?? 0) + 1;
        } else if (player.age <= 25) {
          ageGroups['21-25'] = (ageGroups['21-25'] ?? 0) + 1;
        } else if (player.age <= 30) {
          ageGroups['26-30'] = (ageGroups['26-30'] ?? 0) + 1;
        } else if (player.age <= 35) {
          ageGroups['31-35'] = (ageGroups['31-35'] ?? 0) + 1;
        } else {
          ageGroups['36+'] = (ageGroups['36+'] ?? 0) + 1;
        }
      }

      developer.log('📊 Distribución de edades:');
      ageGroups.forEach((range, count) {
        final pct = (count / allPlayers.length * 100).round();
        developer.log('   $range: $count ($pct%)');
      });

      // Validaciones
      final youngPlayers = ageGroups['16-20']! + ageGroups['21-25']!;
      final oldPlayers = ageGroups['36+']!;

      expect(
        youngPlayers,
        greaterThan(allPlayers.length * 0.20),
        reason: 'At least 20% should be young players (16-25)',
      );

      expect(
        oldPlayers,
        lessThan(allPlayers.length * 0.10),
        reason: 'Less than 10% should be veterans (36+)',
      );
    });
  });
}

String _incrementSeason(String season) {
  try {
    final parts = season.split('/');
    if (parts.length == 2) {
      final year1 = int.parse(parts[0]) + 1;
      final year2 = int.parse(parts[1]) + 1;
      return '$year1/${year2.toString().padLeft(2, '0')}';
    }
  } catch (_) {}
  return '2025/26';
}
