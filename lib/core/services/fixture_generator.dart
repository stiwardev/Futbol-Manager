import 'package:flutter/foundation.dart';
import '../../data/local/database.dart' as db;
import '../../data/repositories/team_repository.dart';
import '../../data/repositories/match_repository.dart';

/// Generador de fixtures de liga usando algoritmo Round-Robin
///
/// Para una liga de 20 equipos:
/// - 19 jornadas de ida (cada equipo juega contra todos 1 vez)
/// - 19 jornadas de vuelta (inversión de local/visitante)
/// - Total: 38 jornadas, 380 partidos (190 ida + 190 vuelta)
class FixtureGenerator {
  final TeamRepository _teamRepository;
  final MatchRepository _matchRepository;

  FixtureGenerator({
    required TeamRepository teamRepository,
    required MatchRepository matchRepository,
  }) : _teamRepository = teamRepository,
       _matchRepository = matchRepository;

  /// Genera todas las jornadas de una temporada para una liga
  ///
  /// [leagueId] - ID de la liga
  /// [season] - Temporada (ej: "2024/2025")
  /// [startDate] - Fecha de inicio de la temporada (primer partido)
  Future<int> generateSeasonFixtures({
    required String leagueId,
    required String season,
    DateTime? startDate,
  }) async {
    final swTotal = Stopwatch()..start();
    // 1. Obtener equipos de la liga
    final swTeams = Stopwatch()..start();
    final teams = await _teamRepository.getTeamsByLeague(leagueId);
    swTeams.stop();

    if (teams.isEmpty) {
      throw Exception('No teams found for league $leagueId');
    }

    // Si hay número impar de equipos, añadir un "bye" team
    final needsByeTeam = teams.length.isOdd;
    if (needsByeTeam) {
      // Crear equipo fantasma temporal para el algoritmo round-robin
      teams.add(
        db.Team(
          id: '__BYE_TEAM__',
          name: 'Descanso',
          shortName: 'BYE',
          reputation: 0,
          budgetMillions: 0,
          version: 1, // ✅ Versión inicial
          createdAt: DateTime.now(),
          isActive: true, // ✅ Soft Delete flag
        ),
      );
    }

    // Evitar prints en loops: en Android, loguear cientos de líneas enlentece.
    int fixturesCreated = 0;

    // 2. Generar fixtures de ida (jornadas 1-19 para 20 equipos)
    final swGen = Stopwatch()..start();
    final firstLegFixtures = _generateRoundRobin(teams);
    swGen.stop();

    final matchSeeds = <MatchSeed>[];

    for (int round = 0; round < firstLegFixtures.length; round++) {
      final gameweek = round + 1;
      final gw = gameweek.toString().padLeft(2, '0');
      final matches = firstLegFixtures[round];

      for (final match in matches) {
        // Saltar partidos contra el equipo BYE (descanso)
        if (match.homeTeam.id == '__BYE_TEAM__' ||
            match.awayTeam.id == '__BYE_TEAM__') {
          continue;
        }

        matchSeeds.add(
          MatchSeed(
            homeTeamId: match.homeTeam.id,
            awayTeamId: match.awayTeam.id,
            homeTeamName: match.homeTeam.name,
            awayTeamName: match.awayTeam.name,
            // Guardamos el leagueId en `competition` para poder filtrar y
            // resetear fixtures por liga (evita acumulación y lentitud).
            competition: leagueId,
            matchDate: 'GW$gw',
            status: 'scheduled',
          ),
        );
      }
    }

    // 3. Generar fixtures de vuelta (jornadas 20-38, invirtiendo local/visitante)
    for (int round = 0; round < firstLegFixtures.length; round++) {
      final gameweek = round + 1 + firstLegFixtures.length;
      final gw = gameweek.toString().padLeft(2, '0');
      final matches = firstLegFixtures[round];

      for (final match in matches) {
        // Saltar partidos contra el equipo BYE (descanso)
        if (match.homeTeam.id == '__BYE_TEAM__' ||
            match.awayTeam.id == '__BYE_TEAM__') {
          continue;
        }

        // INVERTIR: away se vuelve home y viceversa
        matchSeeds.add(
          MatchSeed(
            homeTeamId: match.awayTeam.id,
            awayTeamId: match.homeTeam.id,
            homeTeamName: match.awayTeam.name,
            awayTeamName: match.homeTeam.name,
            competition: leagueId,
            matchDate: 'GW$gw',
            status: 'scheduled',
          ),
        );
      }
    }

    // TEM-02-FIX: limpiar solo fixtures huérfanos NO terminados de esta liga
    // y crear los nuevos (antes se borraba TODO el histórico de partidos de
    // la temporada anterior: 380 partidos terminados + eventos + stats).
    final swDel = Stopwatch()..start();
    await _matchRepository.deleteUnfinishedMatchesForCompetition(leagueId);
    swDel.stop();
    final swIns = Stopwatch()..start();
    fixturesCreated = await _matchRepository.createMatchesFastBatch(matchSeeds);
    swIns.stop();
    swTotal.stop();
    debugPrint(
      '🗓️ generateSeasonFixtures($leagueId): teams=${teams.length} seeds=${matchSeeds.length} fetch=${swTeams.elapsedMilliseconds}ms gen=${swGen.elapsedMilliseconds}ms del=${swDel.elapsedMilliseconds}ms ins=${swIns.elapsedMilliseconds}ms total=${swTotal.elapsedMilliseconds}ms',
    );
    return fixturesCreated;
  }

  /// Algoritmo Round-Robin para generar emparejamientos
  ///
  /// Retorna una lista de jornadas, cada jornada contiene N/2 partidos
  /// donde N es el número de equipos.
  ///
  /// Algoritmo:
  /// - Fija el equipo 0 en posición estática
  /// - Rota los demás equipos en sentido horario
  /// - En cada ronda, empareja: 0 vs último, 1 vs penúltimo, 2 vs antepenúltimo...
  List<List<_MatchPairing>> _generateRoundRobin(List<db.Team> teams) {
    final n = teams.length;
    final rounds = n - 1; // Para n equipos, se necesitan n-1 jornadas
    final matchesPerRound = n ~/ 2;

    final fixtures = <List<_MatchPairing>>[];
    final teamsCopy = List<db.Team>.from(teams);

    // Algoritmo: Rotar todos excepto el primero
    for (int round = 0; round < rounds; round++) {
      final roundMatches = <_MatchPairing>[];

      // Emparejar equipos
      for (int match = 0; match < matchesPerRound; match++) {
        final home = teamsCopy[match];
        final away = teamsCopy[n - 1 - match];

        // Alternar local/visitante para balancear
        if (round % 2 == 0) {
          roundMatches.add(_MatchPairing(homeTeam: home, awayTeam: away));
        } else {
          roundMatches.add(_MatchPairing(homeTeam: away, awayTeam: home));
        }
      }

      fixtures.add(roundMatches);

      // Rotar equipos (excepto el primero)
      // Algoritmo: mover el último al segundo lugar, el resto shift right
      if (round < rounds - 1) {
        final last = teamsCopy.removeLast();
        teamsCopy.insert(1, last);
      }
    }

    return fixtures;
  }

  /// Genera fechas de partidos distribuidas en la temporada
  ///
  /// Para 38 jornadas:
  /// - 1 partido por semana (sábados/domingos)
  /// - Pausa invernal en diciembre
  /// - Temporada: Agosto - Mayo
  List<DateTime> generateMatchDates({
    DateTime? startDate,
    int totalGameweeks = 38,
  }) {
    final dates = <DateTime>[];
    var currentDate = startDate ?? DateTime(2025, 8, 15); // Inicio temporada

    for (int gw = 0; gw < totalGameweeks; gw++) {
      dates.add(currentDate);

      // Avanzar 7 días (1 semana)
      currentDate = currentDate.add(const Duration(days: 7));

      // Pausa invernal (3 semanas en diciembre/enero)
      if (currentDate.month == 12 && currentDate.day > 20) {
        currentDate = currentDate.add(const Duration(days: 21));
      }
    }

    return dates;
  }
}

/// Clase auxiliar para representar un emparejamiento de partido
class _MatchPairing {
  final db.Team homeTeam;
  final db.Team awayTeam;

  _MatchPairing({required this.homeTeam, required this.awayTeam});

  @override
  String toString() => '${homeTeam.name} vs ${awayTeam.name}';
}
