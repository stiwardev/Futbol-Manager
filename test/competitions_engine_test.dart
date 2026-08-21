import 'package:flutter_test/flutter_test.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Modelo y motor de competiciones con lógica real para testing exhaustivo
// ─────────────────────────────────────────────────────────────────────────────

enum CompetitionFormat { league, cup, groupStage }

enum CompetitionStatus { upcoming, inProgress, finished }

class CompetitionTeam {
  final String id;
  final String name;
  int wins;
  int draws;
  int losses;
  int goalsFor;
  int goalsAgainst;
  bool isEliminated;

  CompetitionTeam({
    required this.id,
    required this.name,
    this.wins = 0,
    this.draws = 0,
    this.losses = 0,
    this.goalsFor = 0,
    this.goalsAgainst = 0,
    this.isEliminated = false,
  });

  int get points => wins * 3 + draws;
  int get goalDifference => goalsFor - goalsAgainst;
  int get matchesPlayed => wins + draws + losses;
}

class Competition {
  final String id;
  final String name;
  final CompetitionFormat format;
  final String season;
  final List<CompetitionTeam> teams;
  CompetitionStatus status;
  String? winnerId;
  int currentRound;

  Competition({
    required this.id,
    required this.name,
    required this.format,
    required this.season,
    required this.teams,
    this.status = CompetitionStatus.upcoming,
    this.currentRound = 0,
  });
}

class MockCompetitionsEngine {
  final List<Competition> _competitions = [];

  List<Competition> get competitions => List.unmodifiable(_competitions);

  Competition createLeague({
    required String id,
    required String name,
    required String season,
    required List<String> teamNames,
  }) {
    final teams = teamNames
        .asMap()
        .entries
        .map((e) => CompetitionTeam(id: 'team_${e.key}', name: e.value))
        .toList();
    final comp = Competition(
      id: id,
      name: name,
      format: CompetitionFormat.league,
      season: season,
      teams: teams,
    );
    _competitions.add(comp);
    return comp;
  }

  Competition createCup({
    required String id,
    required String name,
    required String season,
    required List<String> teamNames,
  }) {
    assert(
      teamNames.length.isPowerOfTwo,
      'Copa necesita potencia de 2 equipos (8, 16, 32...)',
    );
    final teams = teamNames
        .asMap()
        .entries
        .map((e) => CompetitionTeam(id: 'team_${e.key}', name: e.value))
        .toList();
    final comp = Competition(
      id: id,
      name: name,
      format: CompetitionFormat.cup,
      season: season,
      teams: teams,
    );
    _competitions.add(comp);
    return comp;
  }

  // ── Match recording ─────────────────────────────────────────────────────

  void recordMatchResult(
    Competition comp, {
    required String homeTeamId,
    required String awayTeamId,
    required int homeGoals,
    required int awayGoals,
  }) {
    final home = comp.teams.firstWhere((t) => t.id == homeTeamId);
    final away = comp.teams.firstWhere((t) => t.id == awayTeamId);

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

  // ── Standings ──────────────────────────────────────────────────────────────

  List<CompetitionTeam> getStandings(Competition comp) {
    final sorted = [...comp.teams];
    sorted.sort((a, b) {
      if (b.points != a.points) return b.points.compareTo(a.points);
      if (b.goalDifference != a.goalDifference) {
        return b.goalDifference.compareTo(a.goalDifference);
      }
      return b.goalsFor.compareTo(a.goalsFor);
    });
    return sorted;
  }

  CompetitionTeam? getLeader(Competition comp) {
    if (comp.teams.isEmpty) return null;
    return getStandings(comp).first;
  }

  CompetitionTeam? getLastPlace(Competition comp) {
    if (comp.teams.isEmpty) return null;
    return getStandings(comp).last;
  }

  List<CompetitionTeam> getTopN(Competition comp, int n) {
    return getStandings(comp).take(n).toList();
  }

  List<CompetitionTeam> getBottomN(Competition comp, int n) {
    final standings = getStandings(comp);
    return standings.skip(standings.length - n).toList();
  }

  String? determineWinner(Competition comp) {
    if (comp.teams.isEmpty) return null;
    final leader = getLeader(comp);
    comp.winnerId = leader?.id;
    return leader?.name;
  }

  // ── Cup elimination ──────────────────────────────────────────────────────

  void eliminateTeam(Competition comp, String teamId) {
    final team = comp.teams.firstWhere((t) => t.id == teamId);
    team.isEliminated = true;
  }

  List<CompetitionTeam> getRemainingCupTeams(Competition comp) {
    return comp.teams.where((t) => !t.isEliminated).toList();
  }

  int requiredRoundsForCup(int teamCount) {
    // Para una copa con potencia de 2 equipos
    return teamCount.bitLength - 1;
  }
}

extension on int {
  bool get isPowerOfTwo => this > 0 && (this & (this - 1)) == 0;
}

// ─────────────────────────────────────────────────────────────────────────────

void main() {
  late MockCompetitionsEngine engine;
  setUp(() => engine = MockCompetitionsEngine());

  group('CompetitionsEngine - Creación de Competiciones', () {
    test('CRÍTICO: Crear liga con 20 equipos', () {
      final teamNames = List.generate(20, (i) => 'Equipo $i');
      final comp = engine.createLeague(
        id: 'liga1',
        name: 'Liga Nacional',
        season: '2025/26',
        teamNames: teamNames,
      );
      expect(comp.teams.length, equals(20));
      expect(comp.format, equals(CompetitionFormat.league));
      expect(comp.status, equals(CompetitionStatus.upcoming));
      print('✅ Liga creada con ${comp.teams.length} equipos');
    });

    test('Crear copa con 16 equipos (potencia de 2)', () {
      final teamNames = List.generate(16, (i) => 'Club $i');
      final comp = engine.createCup(
        id: 'copa1',
        name: 'Copa Nacional',
        season: '2025/26',
        teamNames: teamNames,
      );
      expect(comp.teams.length, equals(16));
      expect(comp.format, equals(CompetitionFormat.cup));
      print('✅ Copa creada con ${comp.teams.length} equipos');
    });

    test('Cada equipo tiene ID único dentro de la competición', () {
      final teamNames = List.generate(10, (i) => 'Equipo $i');
      final comp = engine.createLeague(
        id: 'l1',
        name: 'Liga',
        season: '2025/26',
        teamNames: teamNames,
      );
      final ids = comp.teams.map((t) => t.id).toSet();
      expect(ids.length, equals(10));
      print('✅ IDs únicos: ${ids.length} equipos');
    });

    test('Competición empieza con currentRound = 0', () {
      final comp = engine.createLeague(
        id: 'l1',
        name: 'Liga',
        season: '2025/26',
        teamNames: ['A', 'B', 'C'],
      );
      expect(comp.currentRound, equals(0));
    });
  });

  group('CompetitionsEngine - Registro de Resultados', () {
    late Competition comp;
    setUp(() {
      comp = engine.createLeague(
        id: 'liga',
        name: 'Liga Test',
        season: '2025/26',
        teamNames: ['Arsenal', 'Chelsea', 'Liverpool', 'Manchester City'],
      );
    });

    test('CRÍTICO: Victoria suma 3 puntos al ganador y 0 al perdedor', () {
      engine.recordMatchResult(
        comp,
        homeTeamId: 'team_0',
        awayTeamId: 'team_1',
        homeGoals: 2,
        awayGoals: 0,
      );
      final home = comp.teams.firstWhere((t) => t.id == 'team_0');
      final away = comp.teams.firstWhere((t) => t.id == 'team_1');
      expect(home.points, equals(3));
      expect(away.points, equals(0));
      print('✅ Victoria: home=3pts  away=0pts');
    });

    test('CRÍTICO: Empate suma 1 punto a cada equipo', () {
      engine.recordMatchResult(
        comp,
        homeTeamId: 'team_0',
        awayTeamId: 'team_1',
        homeGoals: 1,
        awayGoals: 1,
      );
      final home = comp.teams.firstWhere((t) => t.id == 'team_0');
      final away = comp.teams.firstWhere((t) => t.id == 'team_1');
      expect(home.points, equals(1));
      expect(away.points, equals(1));
      print('✅ Empate: home=1pt  away=1pt');
    });

    test('Goles registrados correctamente en ambos sentidos', () {
      engine.recordMatchResult(
        comp,
        homeTeamId: 'team_0',
        awayTeamId: 'team_1',
        homeGoals: 3,
        awayGoals: 1,
      );
      final home = comp.teams.firstWhere((t) => t.id == 'team_0');
      final away = comp.teams.firstWhere((t) => t.id == 'team_1');
      expect(home.goalsFor, equals(3));
      expect(home.goalsAgainst, equals(1));
      expect(away.goalsFor, equals(1));
      expect(away.goalsAgainst, equals(3));
      print('✅ Goles registrados: home=3:1  away=1:3');
    });

    test('Diferencia de goles calculada correctamente', () {
      engine.recordMatchResult(
        comp,
        homeTeamId: 'team_0',
        awayTeamId: 'team_1',
        homeGoals: 4,
        awayGoals: 1,
      );
      final home = comp.teams.firstWhere((t) => t.id == 'team_0');
      final away = comp.teams.firstWhere((t) => t.id == 'team_1');
      expect(home.goalDifference, equals(3));
      expect(away.goalDifference, equals(-3));
      print('✅ GD: home=+3  away=-3');
    });

    test('matchesPlayed se incrementa tras cada partido', () {
      engine.recordMatchResult(
        comp,
        homeTeamId: 'team_0',
        awayTeamId: 'team_1',
        homeGoals: 1,
        awayGoals: 0,
      );
      engine.recordMatchResult(
        comp,
        homeTeamId: 'team_0',
        awayTeamId: 'team_2',
        homeGoals: 2,
        awayGoals: 2,
      );
      final team0 = comp.teams.firstWhere((t) => t.id == 'team_0');
      expect(team0.matchesPlayed, equals(2));
      print('✅ Equipo 0 jugó ${team0.matchesPlayed} partidos');
    });
  });

  group('CompetitionsEngine - Clasificación', () {
    late Competition comp;
    setUp(() {
      comp = engine.createLeague(
        id: 'liga',
        name: 'Liga Test',
        season: '2025/26',
        teamNames: ['A', 'B', 'C', 'D'],
      );
      // A gana todo, D pierde todo
      engine.recordMatchResult(
        comp,
        homeTeamId: 'team_0',
        awayTeamId: 'team_1',
        homeGoals: 1,
        awayGoals: 0,
      );
      engine.recordMatchResult(
        comp,
        homeTeamId: 'team_0',
        awayTeamId: 'team_2',
        homeGoals: 2,
        awayGoals: 0,
      );
      engine.recordMatchResult(
        comp,
        homeTeamId: 'team_0',
        awayTeamId: 'team_3',
        homeGoals: 3,
        awayGoals: 0,
      );
      engine.recordMatchResult(
        comp,
        homeTeamId: 'team_1',
        awayTeamId: 'team_3',
        homeGoals: 1,
        awayGoals: 0,
      );
      engine.recordMatchResult(
        comp,
        homeTeamId: 'team_2',
        awayTeamId: 'team_3',
        homeGoals: 1,
        awayGoals: 0,
      );
    });

    test('CRÍTICO: El líder tiene los más puntos', () {
      final leader = engine.getLeader(comp)!;
      final standings = engine.getStandings(comp);
      expect(
        leader.points,
        equals(standings.map((t) => t.points).reduce((a, b) => a > b ? a : b)),
      );
      print('✅ Líder: ${leader.name} con ${leader.points} puntos');
    });

    test('CRÍTICO: El último tiene los menos puntos', () {
      final last = engine.getLastPlace(comp)!;
      expect(last.points, equals(0));
      print('✅ Último: ${last.name} con ${last.points} puntos');
    });

    test('Clasificación ordenada por puntos descendente', () {
      final standings = engine.getStandings(comp);
      for (int i = 0; i < standings.length - 1; i++) {
        expect(
          standings[i].points,
          greaterThanOrEqualTo(standings[i + 1].points),
        );
      }
      print(
        '✅ Clasificación ordenada: ${standings.map((t) => '${t.name}:${t.points}pts').join(', ')}',
      );
    });

    test('getTopN devuelve exactamente N equipos', () {
      expect(engine.getTopN(comp, 2).length, equals(2));
      expect(engine.getTopN(comp, 3).length, equals(3));
      print('✅ getTopN funciona correctamente');
    });

    test('getBottomN devuelve los equipos del fondo', () {
      final bottom2 = engine.getBottomN(comp, 2);
      expect(bottom2.length, equals(2));
      // El último (D) debe estar en los bottom 2
      expect(bottom2.any((t) => t.name == 'D'), isTrue);
      print('✅ Bottom 2: ${bottom2.map((t) => t.name).toList()}');
    });

    test('determineWinner retorna el nombre del equipo líder', () {
      final winner = engine.determineWinner(comp);
      expect(winner, isNotNull);
      expect(winner, equals(engine.getLeader(comp)!.name));
      print('✅ Ganador: $winner');
    });
  });

  group('CompetitionsEngine - Sistema de Copa (Eliminatoria)', () {
    late Competition cup;
    setUp(() {
      final teams = List.generate(8, (i) => 'Equipo $i');
      cup = engine.createCup(
        id: 'copa',
        name: 'Copa Test',
        season: '2025/26',
        teamNames: teams,
      );
    });

    test('Copa con 8 equipos necesita 3 rondas para determinar campeón', () {
      expect(engine.requiredRoundsForCup(8), equals(3));
      print('✅ Copa 8 equipos = 3 rondas');
    });

    test('Copa con 16 equipos necesita 4 rondas', () {
      expect(engine.requiredRoundsForCup(16), equals(4));
      print('✅ Copa 16 equipos = 4 rondas');
    });

    test('Eliminar equipo lo saca de los equipos restantes', () {
      engine.eliminateTeam(cup, 'team_0');
      final remaining = engine.getRemainingCupTeams(cup);
      expect(remaining.any((t) => t.id == 'team_0'), isFalse);
      expect(remaining.length, equals(7));
      print('✅ Restantes tras eliminación: ${remaining.length}');
    });

    test('Eliminación sucesiva reduce correctamente los participantes', () {
      // Simular cuartos de final: eliminar 4 equipos
      for (int i = 0; i < 4; i++) {
        engine.eliminateTeam(cup, 'team_$i');
      }
      expect(engine.getRemainingCupTeams(cup).length, equals(4));
      // Semifinales: eliminar 2 más
      engine.eliminateTeam(cup, 'team_4');
      engine.eliminateTeam(cup, 'team_5');
      expect(engine.getRemainingCupTeams(cup).length, equals(2));
      print('✅ Progreso correcto: 8 → 4 → 2 equipos');
    });
  });
}
