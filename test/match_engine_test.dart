/// Tests mejorados para el MatchEngine con casos específicos y mensajes descriptivos
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/engine/match_engine.dart';
import 'package:futbol_manager/core/engine/models/match_event.dart';
import 'package:futbol_manager/core/engine/models/team_with_players.dart';
import 'package:futbol_manager/models/team_model.dart';
import 'package:futbol_manager/data/local/database.dart' as db;

import 'helpers/test_data_builder.dart';
import 'helpers/test_matchers.dart';

void main() {
  group('MatchEngine - Tests Básicos', () {
    late MatchEngine matchEngine;

    setUp(() {
      matchEngine = MatchEngine.legacy();
    });

    test('CRÍTICO: El motor debe simular un partido sin errores', () async {
      // Arrange: Crear equipos de prueba
      const homeId = 'test_home';
      const awayId = 'test_away';

      final homeTeam = _createTestTeam(
        teamId: homeId,
        name: 'Home FC',
        players: TestTeamFactory.createAverageTeam(homeId),
      );

      final awayTeam = _createTestTeam(
        teamId: awayId,
        name: 'Away FC',
        players: TestTeamFactory.createAverageTeam(awayId),
      );

      // Act: Simular partido
      final result = await matchEngine.simulateMatch(
        homeTeam: homeTeam,
        awayTeam: awayTeam,
        homeTactic: _createDefaultTactic('home_tactic'),
        awayTactic: _createDefaultTactic('away_tactic'),
        fastMode: true,
      );

      // Assert: Verificar que el resultado sea válido
      expect(
        result,
        isValidMatchResult(),
        reason:
            'El resultado del partido debe cumplir todas las reglas de validación',
      );

      print('✅ Partido simulado exitosamente: ${result.summary}');
    });

    test('VALIDACIÓN: Resultado debe tener marcador razonable', () async {
      const homeId = 'home';
      const awayId = 'away';

      final result = await matchEngine.simulateMatch(
        homeTeam: _createTestTeam(
          teamId: homeId,
          name: 'Team A',
          players: TestTeamFactory.createAverageTeam(homeId),
        ),
        awayTeam: _createTestTeam(
          teamId: awayId,
          name: 'Team B',
          players: TestTeamFactory.createAverageTeam(awayId),
        ),
        homeTactic: _createDefaultTactic('t1'),
        awayTactic: _createDefaultTactic('t2'),
        fastMode: true,
      );

      expect(
        result,
        hasReasonableScore(),
        reason: 'El marcador debe ser realista (0-12 goles totales)',
      );

      print('✅ Marcador razonable: ${result.homeScore}-${result.awayScore}');
    });

    test(
      'VALIDACIÓN: Eventos de gol deben coincidir con el marcador',
      () async {
        const homeId = 'home';
        const awayId = 'away';

        final result = await matchEngine.simulateMatch(
          homeTeam: _createTestTeam(
            teamId: homeId,
            name: 'Team A',
            players: TestTeamFactory.createAverageTeam(homeId),
          ),
          awayTeam: _createTestTeam(
            teamId: awayId,
            name: 'Team B',
            players: TestTeamFactory.createAverageTeam(awayId),
          ),
          homeTactic: _createDefaultTactic('t1'),
          awayTactic: _createDefaultTactic('t2'),
          fastMode: true,
        );

        expect(
          result,
          hasGoalEvents(),
          reason: 'Debe haber un evento de gol por cada gol en el marcador',
        );

        final goalEvents = result.events
            .where((e) => e.type == EventType.goal)
            .length;
        print('✅ Goles (${result.totalGoals}) = Eventos ($goalEvents)');
      },
    );
  });

  group('MatchEngine - Escenarios de Balance', () {
    late MatchEngine matchEngine;

    setUp(() {
      matchEngine = MatchEngine.legacy();
    });

    test(
      'BALANCE: Equipos iguales deben tener resultados variados en 10 partidos',
      () async {
        const homeId = 'equal_home';
        const awayId = 'equal_away';

        var homeWins = 0;
        var draws = 0;
        var awayWins = 0;

        // Simular 10 partidos
        for (int i = 0; i < 10; i++) {
          final result = await matchEngine.simulateMatch(
            homeTeam: _createTestTeam(
              teamId: homeId,
              name: 'Equal Home',
              players: TestTeamFactory.createAverageTeam(homeId),
            ),
            awayTeam: _createTestTeam(
              teamId: awayId,
              name: 'Equal Away',
              players: TestTeamFactory.createAverageTeam(awayId),
            ),
            homeTactic: _createDefaultTactic('t1'),
            awayTactic: _createDefaultTactic('t2'),
            fastMode: true,
          );

          if (result.homeTeamWon) {
            homeWins++;
          } else if (result.awayTeamWon)
            awayWins++;
          else
            draws++;
        }

        print('📊 Resultados de 10 partidos entre equipos iguales:');
        print('   Local: $homeWins victorias');
        print('   Empates: $draws');
        print('   Visitante: $awayWins victorias');

        // Al menos debe haber 2 resultados diferentes
        final differentResults = [
          if (homeWins > 0) 1,
          if (draws > 0) 1,
          if (awayWins > 0) 1,
        ].length;

        expect(
          differentResults,
          greaterThanOrEqualTo(2),
          reason: 'Debe haber variedad en los resultados (no todos iguales)',
        );
      },
    );

    test('BALANCE: Equipo fuerte debe tener ventaja contra equipo débil', () async {
      const strongId = 'strong_team';
      const weakId = 'weak_team';

      var strongWins = 0;
      var draws = 0;
      const totalMatches = 20; // Más partidos para mejor estadística

      for (int i = 0; i < totalMatches; i++) {
        final result = await matchEngine.simulateMatch(
          homeTeam: _createTestTeam(
            teamId: strongId,
            name: 'Strong FC',
            players: TestTeamFactory.createStrongTeam(strongId),
          ),
          awayTeam: _createTestTeam(
            teamId: weakId,
            name: 'Weak FC',
            players: TestTeamFactory.createWeakTeam(weakId),
          ),
          homeTactic: _createDefaultTactic('t1'),
          awayTactic: _createDefaultTactic('t2'),
          fastMode: true,
        );

        if (result.homeTeamWon) {
          strongWins++;
        } else if (result.isDraw)
          draws++;
      }

      final winRate = (strongWins / totalMatches * 100).round();
      final weakWins = totalMatches - strongWins - draws;

      print('📊 Equipo fuerte vs débil en $totalMatches partidos:');
      print('   Fuerte: $strongWins victorias ($winRate%)');
      print('   Empates: $draws');
      print('   Débil: $weakWins victorias');

      // Test principal: equipo fuerte debe ganar más que perder
      expect(
        strongWins,
        greaterThanOrEqualTo(weakWins),
        reason:
            'Equipo fuerte (rating 85) debe ganar al menos tantos partidos como el débil (rating 65)',
      );

      // Información de balance (no falla el test)
      if (winRate < 40) {
        print(
          '⚠️  NOTA: Win rate bajo ($winRate%). Considera ajustar el motor para más balance.',
        );
      } else if (winRate >= 50) {
        print('✅ Balance correcto: equipo fuerte domina apropiadamente');
      }
    });
  });

  group('MatchEngine - Casos Especiales', () {
    late MatchEngine matchEngine;

    setUp(() {
      matchEngine = MatchEngine.legacy();
    });

    test(
      'EDGE CASE: Motor debe manejar equipos con jugadores lesionados',
      () async {
        const homeId = 'injured_team';
        const awayId = 'healthy_team';

        final result = await matchEngine.simulateMatch(
          homeTeam: _createTestTeam(
            teamId: homeId,
            name: 'Injured FC',
            players: TestTeamFactory.createTeamWithInjuries(homeId),
          ),
          awayTeam: _createTestTeam(
            teamId: awayId,
            name: 'Healthy FC',
            players: TestTeamFactory.createAverageTeam(awayId),
          ),
          homeTactic: _createDefaultTactic('t1'),
          awayTactic: _createDefaultTactic('t2'),
          fastMode: true,
        );

        expect(
          result,
          isValidMatchResult(),
          reason:
              'Motor debe simular correctamente incluso con jugadores lesionados',
        );

        print('✅ Partido con lesionados simulado: ${result.summary}');
      },
    );

    test('EDGE CASE: Motor debe manejar equipos con moral baja', () async {
      const homeId = 'low_morale';
      const awayId = 'normal';

      final result = await matchEngine.simulateMatch(
        homeTeam: _createTestTeam(
          teamId: homeId,
          name: 'Low Morale FC',
          players: TestTeamFactory.createTeamWithLowMorale(homeId),
        ),
        awayTeam: _createTestTeam(
          teamId: awayId,
          name: 'Normal FC',
          players: TestTeamFactory.createAverageTeam(awayId),
        ),
        homeTactic: _createDefaultTactic('t1'),
        awayTactic: _createDefaultTactic('t2'),
        fastMode: true,
      );

      expect(
        result,
        isValidMatchResult(),
        reason: 'Motor debe simular correctamente con moral baja',
      );

      print('✅ Partido con moral baja simulado: ${result.summary}');
    });

    test('EDGE CASE: Motor debe manejar equipos jóvenes', () async {
      const homeId = 'young_team';
      const awayId = 'experienced';

      final result = await matchEngine.simulateMatch(
        homeTeam: _createTestTeam(
          teamId: homeId,
          name: 'Young FC',
          players: TestTeamFactory.createYoungTeam(homeId),
        ),
        awayTeam: _createTestTeam(
          teamId: awayId,
          name: 'Experienced FC',
          players: TestTeamFactory.createAverageTeam(awayId),
        ),
        homeTactic: _createDefaultTactic('t1'),
        awayTactic: _createDefaultTactic('t2'),
        fastMode: true,
      );

      expect(
        result,
        isValidMatchResult(),
        reason: 'Motor debe simular correctamente con jugadores jóvenes',
      );

      print('✅ Partido con equipo joven simulado: ${result.summary}');
    });
  });

  group('MatchEngine - Tests de Rendimiento', () {
    late MatchEngine matchEngine;

    setUp(() {
      matchEngine = MatchEngine.legacy();
    });

    test('PERFORMANCE: FastMode debe completarse en menos de 100ms', () async {
      const homeId = 'home';
      const awayId = 'away';

      final stopwatch = Stopwatch()..start();

      await matchEngine.simulateMatch(
        homeTeam: _createTestTeam(
          teamId: homeId,
          name: 'Fast Home',
          players: TestTeamFactory.createAverageTeam(homeId),
        ),
        awayTeam: _createTestTeam(
          teamId: awayId,
          name: 'Fast Away',
          players: TestTeamFactory.createAverageTeam(awayId),
        ),
        homeTactic: _createDefaultTactic('t1'),
        awayTactic: _createDefaultTactic('t2'),
        fastMode: true,
      );

      stopwatch.stop();
      final milliseconds = stopwatch.elapsedMilliseconds;

      print('⏱️  Simulación en fastMode: ${milliseconds}ms');

      expect(
        milliseconds,
        lessThan(100),
        reason: 'FastMode debe ser muy rápido para simular toda la jornada',
      );
    });
  });
}

// ============================================================================
// HELPERS
// ============================================================================

/// Crea un TeamWithPlayers para testing
TeamWithPlayers _createTestTeam({
  required String teamId,
  required String name,
  required List<db.Player> players,
}) {
  return TeamWithPlayers(
    team: Team(
      id: teamId,
      name: name,
      shortName: name.substring(0, 3).toUpperCase(),
      logoPath: 'assets/images/teams/default.png',
      stadium: '$name Stadium',
      primaryColor: Colors.blue,
      secondaryColor: Colors.white,
      country: 'Test Country',
      division: 'primera',
    ),
    players: players,
  );
}

/// Crea una táctica por defecto para testing
db.Tactic _createDefaultTactic(String id) {
  return db.Tactic(
    id: id,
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
