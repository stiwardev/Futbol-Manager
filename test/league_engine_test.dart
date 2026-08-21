import 'package:flutter_test/flutter_test.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Motor de liga con algoritmo completo de clasificación y zonas
// ─────────────────────────────────────────────────────────────────────────────

class LeagueTeam {
  final String id;
  final String name;
  int wins;
  int draws;
  int losses;
  int goalsFor;
  int goalsAgainst;

  LeagueTeam({
    required this.id,
    required this.name,
    this.wins = 0,
    this.draws = 0,
    this.losses = 0,
    this.goalsFor = 0,
    this.goalsAgainst = 0,
  });

  int get points => wins * 3 + draws;
  int get goalDifference => goalsFor - goalsAgainst;
  int get matchesPlayed => wins + draws + losses;

  @override
  String toString() =>
      '$name: ${points}pts GD${goalDifference > 0 ? '+' : ''}$goalDifference';
}

class MockLeagueEngine {
  final List<LeagueTeam> _teams;
  static const int championsZone = 4;
  static const int europaLeagueZone = 6;
  static const int relegationZone = 3;

  MockLeagueEngine(this._teams);

  int get totalTeams => _teams.length;

  void recordResult({
    required String homeId,
    required String awayId,
    required int homeGoals,
    required int awayGoals,
  }) {
    final home = _teams.firstWhere((t) => t.id == homeId);
    final away = _teams.firstWhere((t) => t.id == awayId);

    home.goalsFor += homeGoals;
    home.goalsAgainst += awayGoals;
    away.goalsFor += awayGoals;
    away.goalsAgainst += homeGoals;

    if (homeGoals > awayGoals) {
      home.wins++;
      away.losses++;
    } else if (homeGoals == awayGoals) {
      home.draws++;
      away.draws++;
    } else {
      home.losses++;
      away.wins++;
    }
  }

  List<LeagueTeam> getStandings() {
    final sorted = [..._teams];
    sorted.sort((a, b) {
      // 1. Puntos
      if (b.points != a.points) return b.points.compareTo(a.points);
      // 2. Diferencia de goles
      if (b.goalDifference != a.goalDifference) {
        return b.goalDifference.compareTo(a.goalDifference);
      }
      // 3. Goles a favor
      if (b.goalsFor != a.goalsFor) return b.goalsFor.compareTo(a.goalsFor);
      // 4. Nombre alfabético (desempate final)
      return a.name.compareTo(b.name);
    });
    return sorted;
  }

  int getPosition(String teamId) {
    final standings = getStandings();
    final idx = standings.indexWhere((t) => t.id == teamId);
    return idx + 1; // 1-based
  }

  // Zonas de clasificación
  List<LeagueTeam> getChampionsZone() =>
      getStandings().take(championsZone).toList();
  List<LeagueTeam> getEuropaLeagueZone() => getStandings()
      .skip(championsZone)
      .take(europaLeagueZone - championsZone)
      .toList();
  List<LeagueTeam> getRelegationZone() =>
      getStandings().skip(totalTeams - relegationZone).toList();

  LeagueTeam? getChampion() {
    final standings = getStandings();
    return standings.isEmpty ? null : standings.first;
  }

  int getTotalGoals() => _teams.fold(0, (sum, t) => sum + t.goalsFor);
  int getTotalMatches() =>
      _teams.fold(0, (sum, t) => sum + t.matchesPlayed) ~/ 2;

  double getAverageGoalsPerMatch() {
    final matches = getTotalMatches();
    return matches == 0 ? 0 : getTotalGoals() / matches;
  }
}

// ─────────────────────────────────────────────────────────────────────────────

List<LeagueTeam> _createLeague20() {
  return List.generate(
    20,
    (i) => LeagueTeam(id: 'team_$i', name: 'Equipo ${i + 1}'),
  );
}

void main() {
  group('LeagueEngine - Sistema de Puntos', () {
    late MockLeagueEngine engine;
    setUp(() => engine = MockLeagueEngine(_createLeague20()));

    test(
      'CRÍTICO: Victoria = 3 puntos para el ganador, 0 para el perdedor',
      () {
        engine.recordResult(
          homeId: 'team_0',
          awayId: 'team_1',
          homeGoals: 2,
          awayGoals: 0,
        );
        final home = engine.getStandings().firstWhere((t) => t.id == 'team_0');
        final away = engine.getStandings().firstWhere((t) => t.id == 'team_1');
        expect(home.points, equals(3));
        expect(away.points, equals(0));
        print(
          '✅ Victoria: ganador=${home.points}pts  perdedor=${away.points}pts',
        );
      },
    );

    test('CRÍTICO: Empate = 1 punto para cada equipo', () {
      engine.recordResult(
        homeId: 'team_0',
        awayId: 'team_1',
        homeGoals: 1,
        awayGoals: 1,
      );
      final home = engine.getStandings().firstWhere((t) => t.id == 'team_0');
      final away = engine.getStandings().firstWhere((t) => t.id == 'team_1');
      expect(home.points, equals(1));
      expect(away.points, equals(1));
      print('✅ Empate: ambos con 1 punto');
    });

    test('CRÍTICO: Derrota = 0 puntos', () {
      engine.recordResult(
        homeId: 'team_0',
        awayId: 'team_1',
        homeGoals: 0,
        awayGoals: 3,
      );
      final loser = engine.getStandings().firstWhere((t) => t.id == 'team_0');
      expect(loser.points, equals(0));
      expect(loser.losses, equals(1));
      print('✅ Derrota: 0 puntos, 1 derrota');
    });

    test('Temporada completa: suma total de puntos coherente', () {
      // Simular algunos partidos
      engine.recordResult(
        homeId: 'team_0',
        awayId: 'team_1',
        homeGoals: 2,
        awayGoals: 0,
      ); // 3+0
      engine.recordResult(
        homeId: 'team_2',
        awayId: 'team_3',
        homeGoals: 1,
        awayGoals: 1,
      ); // 1+1
      engine.recordResult(
        homeId: 'team_4',
        awayId: 'team_5',
        homeGoals: 0,
        awayGoals: 1,
      ); // 0+3
      final totalPts = engine.getStandings().fold(
        0,
        (sum, t) => sum + t.points,
      );
      // 3+0+1+1+0+3 = 8 puntos totales (el resto 0)
      expect(totalPts, equals(8));
      print('✅ Total de puntos distribuidos: $totalPts');
    });
  });

  group('LeagueEngine - Clasificación', () {
    late MockLeagueEngine engine;

    setUp(() {
      engine = MockLeagueEngine(_createLeague20());
      // Equipo 0 gana todo (líder)
      for (int i = 1; i < 5; i++) {
        engine.recordResult(
          homeId: 'team_0',
          awayId: 'team_$i',
          homeGoals: 3,
          awayGoals: 0,
        );
      }
      // Equipo 1 tiene 1 empate
      engine.recordResult(
        homeId: 'team_1',
        awayId: 'team_5',
        homeGoals: 1,
        awayGoals: 1,
      );
      // Equipo 2 pierde contra equipo 3
      engine.recordResult(
        homeId: 'team_2',
        awayId: 'team_3',
        homeGoals: 0,
        awayGoals: 2,
      );
    });

    test('CRÍTICO: El líder tiene más puntos que todos', () {
      final standings = engine.getStandings();
      final leader = standings.first;
      for (int i = 1; i < standings.length; i++) {
        expect(leader.points, greaterThanOrEqualTo(standings[i].points));
      }
      print('✅ Líder: ${leader.name} con ${leader.points} puntos');
    });

    test('Clasificación ordenada de mayor a menor puntos', () {
      final standings = engine.getStandings();
      for (int i = 0; i < standings.length - 1; i++) {
        expect(
          standings[i].points,
          greaterThanOrEqualTo(standings[i + 1].points),
        );
      }
      print('✅ Clasificación correctamente ordenada');
    });

    test('Desempate por diferencia de goles cuando puntos iguales', () {
      // team_0 puede tener empate con otro pero tiene mejor GD
      final standings = engine.getStandings();
      for (int i = 0; i < standings.length - 1; i++) {
        if (standings[i].points == standings[i + 1].points) {
          expect(
            standings[i].goalDifference,
            greaterThanOrEqualTo(standings[i + 1].goalDifference),
          );
        }
      }
      print('✅ Desempate por GD correcto');
    });

    test('getPosition retorna posición correcta (1-based)', () {
      expect(
        engine.getPosition('team_0'),
        equals(1),
        reason: 'El equipo líder debe estar en posición 1',
      );
      print('✅ team_0 está en posición ${engine.getPosition('team_0')}');
    });
  });

  group('LeagueEngine - Zonas de Clasificación', () {
    late MockLeagueEngine engine;

    setUp(() {
      engine = MockLeagueEngine(_createLeague20());
      // Dar puntos variados
      for (int i = 0; i < 20; i++) {
        for (int j = i + 1; j < 20 && j < i + 3; j++) {
          if (i < 4) {
            engine.recordResult(
              homeId: 'team_$i',
              awayId: 'team_$j',
              homeGoals: 2,
              awayGoals: 0,
            );
          } else if (i >= 17) {
            engine.recordResult(
              homeId: 'team_$i',
              awayId: 'team_$j',
              homeGoals: 0,
              awayGoals: 2,
            );
          }
        }
      }
    });

    test('CRÍTICO: Zona Champions tiene exactamente 4 equipos', () {
      final champions = engine.getChampionsZone();
      expect(champions.length, equals(4));
      print('✅ Zona Champions: ${champions.map((t) => t.name).toList()}');
    });

    test('CRÍTICO: Zona de descenso tiene exactamente 3 equipos', () {
      final relegation = engine.getRelegationZone();
      expect(relegation.length, equals(3));
      print('✅ Zona descenso: ${relegation.map((t) => t.name).toList()}');
    });

    test('Zona Europa League tiene 2 equipos (entre 4º y 6º)', () {
      final europa = engine.getEuropaLeagueZone();
      expect(europa.length, equals(2));
      print('✅ Zona Europa League: ${europa.map((t) => t.name).toList()}');
    });

    test('Las zonas son mutuamente excluyentes (sin solapamiento)', () {
      final champions = engine.getChampionsZone().map((t) => t.id).toSet();
      final relegation = engine.getRelegationZone().map((t) => t.id).toSet();
      expect(champions.intersection(relegation).isEmpty, isTrue);
      print('✅ Zonas sin solapamiento');
    });

    test('El campeón es el equipo en posición 1', () {
      final champion = engine.getChampion();
      final topStanding = engine.getStandings().first;
      expect(champion?.id, equals(topStanding.id));
      print('✅ Campeón: ${champion?.name} con ${champion?.points} puntos');
    });
  });

  group('LeagueEngine - Estadísticas Globales', () {
    late MockLeagueEngine engine;
    setUp(() {
      engine = MockLeagueEngine(
        List.generate(4, (i) => LeagueTeam(id: 'team_$i', name: 'T$i')),
      );
      engine.recordResult(
        homeId: 'team_0',
        awayId: 'team_1',
        homeGoals: 3,
        awayGoals: 1,
      );
      engine.recordResult(
        homeId: 'team_2',
        awayId: 'team_3',
        homeGoals: 0,
        awayGoals: 0,
      );
    });

    test('getTotalGoals cuenta todos los goles correctamente', () {
      expect(engine.getTotalGoals(), equals(4)); // 3+1+0+0
      print('✅ Total goles: ${engine.getTotalGoals()}');
    });

    test('getTotalMatches cuenta partidos sin duplicar', () {
      expect(engine.getTotalMatches(), equals(2));
      print('✅ Total partidos: ${engine.getTotalMatches()}');
    });

    test('getAverageGoalsPerMatch calcula media correctamente', () {
      expect(engine.getAverageGoalsPerMatch(), equals(2.0)); // 4/2
      print('✅ Media goles/partido: ${engine.getAverageGoalsPerMatch()}');
    });
  });
}
