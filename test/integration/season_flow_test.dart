/// Tests de integración para flujos completos de la temporada
/// FIX-AUDIT-TESTS: el stub "Pendiente de implementación con DB mock" se
/// sustituye por un test REAL del pipeline completo de una jornada:
/// simular → persistir resultado → aplicar clasificación → recalcular,
/// usando DataManager.test() (Drift en memoria).
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/engine/match_engine.dart';
import 'package:futbol_manager/core/engine/models/match_result.dart';
import 'package:futbol_manager/core/engine/models/team_with_players.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/models/team_model.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:drift/drift.dart' as drift;

import '../helpers/test_data_builder.dart';
import '../helpers/test_matchers.dart';

void main() {
  group('Integración - Flujo de Temporada', () {
    late MatchEngine matchEngine;

    setUp(() {
      matchEngine = MatchEngine.legacy();
    });

    test('INTEGRACIÓN: Debe simular múltiples partidos sin errores', () async {
      // Test simplificado: simular varios partidos seguidos
      final results = <MatchResult>[];

      for (int i = 0; i < 5; i++) {
        final homeId = 'team_home_$i';
        final awayId = 'team_away_$i';

        final result = await matchEngine.simulateMatch(
          homeTeam: _createTeamWithPlayers(
            homeId,
            TestTeamFactory.createAverageTeam(homeId),
          ),
          awayTeam: _createTeamWithPlayers(
            awayId,
            TestTeamFactory.createAverageTeam(awayId),
          ),
          homeTactic: _createDefaultTactic(),
          awayTactic: _createDefaultTactic(),
          fastMode: true,
        );

        results.add(result);
      }

      // Verificar que todos los partidos son válidos
      expect(results.length, equals(5));

      for (final result in results) {
        expect(result, isValidMatchResult());
      }
    });

    test(
        'INTEGRACIÓN: Jornada completa — simular, persistir y aplicar '
        'clasificación de forma coherente', () async {
      final dm = DataManager.test();
      await dm.initialize();
      final userId = dm.firebaseService.localUserId ?? 'test_user';
      addTearDown(() async {
        await dm.dispose();
      });
      await dm.database.clearAllData();

      const leagueId = 'flow_league';
      const teams = ['flow_a', 'flow_b', 'flow_c', 'flow_d'];
      const now = null; // evita lint de prefer_final en closures

      // ── Seed: entradas de clasificación + plantillas ────────────────────
      for (var i = 0; i < teams.length; i++) {
        await dm.leagueRepository.createLeagueEntryFast(
          competitionId: leagueId,
          teamId: teams[i],
          position: i + 1,
        );
        for (var p = 0; p < 11; p++) {
          await dm.playerRepository.createPlayerFast(
            teamId: teams[i],
            name: '${teams[i]} P$p',
            position: p == 0 ? 'GK' : (p <= 5 ? 'CB' : (p <= 9 ? 'CM' : 'ST')),
            positionDetail: 'Player',
            nationality: 'Test',
            age: 24,
            rating: 65,
            potential: 70,
            marketValue: 2000000,
            salary: 12000,
          );
        }
      }

      // ── Seed: 2 partidos de la jornada 1 ────────────────────────────────
      Future<String> insertFixture(String home, String away) async {
        final id = 'flow_${home}_$away';
        await dm.database.into(dm.database.matches).insert(
              db.MatchesCompanion.insert(
                id: id,
                userId: userId,
                homeTeamId: home,
                awayTeamId: away,
                homeTeamName: home,
                awayTeamName: away,
                competition: const drift.Value(leagueId),
                matchDate: 'GW01',
                gameweek: const drift.Value(1),
                status: const drift.Value('scheduled'),
                createdAt: DateTime.now(),
                updatedAt: DateTime.now(),
              ),
            );
        return id;
      }

      final match1 = await insertFixture('flow_a', 'flow_b');
      final match2 = await insertFixture('flow_c', 'flow_d');

      Future<TeamWithPlayers> loadSquad(String teamId) async {
        final teamRow = await dm.teamRepository.getTeam(teamId);
        final players = await dm.playerRepository.getPlayersByTeam(teamId);
        return TeamWithPlayers(
          team: Team(
            id: teamId,
            name: teamRow?.name ?? teamId,
            shortName: teamId.substring(0, 3).toUpperCase(),
            logoPath: '',
            stadium: '',
            primaryColor: const Color(0xFF2563EB),
            secondaryColor: const Color(0xFFFFFFFF),
            country: 'Test',
            division: 'primera',
          ),
          players: players,
        );
      }

      final tactic = _createDefaultTactic();

      // ── Pipeline de producción para cada partido ────────────────────────
      Future<void> playMatch(String matchId, String home, String away) async {
        final homeTeam = await loadSquad(home);
        final awayTeam = await loadSquad(away);

        final result = await matchEngine.simulateMatch(
          matchId: matchId,
          homeTeam: homeTeam,
          awayTeam: awayTeam,
          homeTactic: tactic,
          awayTactic: tactic,
          fastMode: true,
        );
        expect(result, isValidMatchResult());

        // 1) Persistir resultado completo (match + stats + eventos + carrera)
        await dm.matchRepository.saveMatchResult(result);

        final saved = await dm.matchRepository.getMatch(matchId);
        expect(saved?.status, equals('finished'));
        expect(saved?.homeScore, isNotNull);

        // Stats duplicadas jamás (FIX-AUDIT-H2.1b)
        final stats = await dm.matchRepository.getMatchStats(matchId);
        expect(stats.length, equals(2));
        expect(stats.map((s) => s.teamSide).toSet(), equals({'home', 'away'}));

        // 2) Aplicar clasificación + marcar aplicado
        await dm.leagueRepository.updateMatchResult(
          competitionId: leagueId,
          homeTeamId: home,
          awayTeamId: away,
          homeScore: result.homeScore,
          awayScore: result.awayScore,
          skipSync: true,
        );
        await dm.matchRepository.markStandingsApplied(matchId, skipSync: true);
      }

      await playMatch(match1, 'flow_a', 'flow_b');
      await playMatch(match2, 'flow_c', 'flow_d');

      // 3) Recalcular posiciones UNA vez al cierre de la jornada
      await dm.leagueRepository.recalculatePositions(leagueId, skipSync: true);

      // ── Coherencia de la tabla tras la jornada ──────────────────────────
      final table = await dm.leagueRepository.getLeagueTable(leagueId);
      expect(table.length, equals(4));

      final totalPlayed =
          table.fold<int>(0, (sum, e) => sum + e.played);
      expect(totalPlayed, equals(4),
          reason: '2 partidos × 2 equipos: cada equipo juega exactamente 1');

      final totalGoalsFor =
          table.fold<int>(0, (sum, e) => sum + e.goalsFor);
      final totalGoalsAgainst =
          table.fold<int>(0, (sum, e) => sum + e.goalsAgainst);
      expect(totalGoalsFor, equals(totalGoalsAgainst),
          reason: 'Los goles a favor de la liga deben ser los en contra');

      final totalPoints = table.fold<int>(0, (sum, e) => sum + e.points);
      expect(totalPoints, inInclusiveRange(4, 6),
          reason: 'Por partido se reparten 3 (victoria) o 2 (empate) puntos');

      // Sin duplicados de entradas por equipo (FIX-AUDIT-H4)
      final ids = table.map((e) => '${e.competitionId}_${e.teamId}').toSet();
      expect(ids.length, equals(4));
    });
  });
}

// ============================================================================
// HELPERS
// ============================================================================

dynamic _createTeamWithPlayers(String teamId, List<db.Player> players) {
  return TeamWithPlayers(
    team: Team(
      id: teamId,
      name: 'Team $teamId',
      shortName: teamId.substring(0, 3).toUpperCase(),
      logoPath: 'assets/images/teams/default.png',
      stadium: 'Stadium $teamId',
      primaryColor: const Color(0xFF2563EB),
      secondaryColor: const Color(0xFFFFFFFF),
      country: 'Test Country',
      division: 'primera',
    ),
    players: players,
  );
}

db.Tactic _createDefaultTactic() {
  return db.Tactic(
    id: 'test_tactic',
    userId: 'test_user',
    name: '4-4-2',
    formation: '4-4-2',
    mentalidad: 'equilibrada',
    presion: 0.5,
    amplitud: 0.5,
    ritmo: 0.5,
    isActive: true,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
    isSynced: false,
  );
}
