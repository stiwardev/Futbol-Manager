import '../services/game_clock.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

/// World history tracking system for long-term immersion
///
/// Features:
/// - League history (champions, top scorers, tables)
/// - Player career history (goals, assists, appearances, trophies)
/// - All-time records
/// - Club legends tracking
class WorldHistoryService {
  final DataManager _dataManager;

  WorldHistoryService({required DataManager dataManager})
    : _dataManager = dataManager;

  // ─────────────────────────────────────────────────────────────────────────
  // ── LEAGUE HISTORY ───────────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────

  /// Record season champion
  Future<void> recordSeasonChampion({
    required String season,
    required String leagueId,
    required String teamId,
    required String teamName,
    required int points,
  }) async {
    try {
      final database = _dataManager.database;
      final historyId = '${season}_$leagueId';
      await database
          .into(database.seasonHistory)
          .insertOnConflictUpdate(
            db.SeasonHistoryCompanion.insert(
              id: historyId,
              season: season,
              leagueId: leagueId,
              championTeamId: teamId,
              championTeamName: teamName,
              championPoints: points,
              createdAt: DateTime.now(),
            ),
          );
      debugPrint('🏆 Season $season champion: $teamName ($points pts)');
    } catch (e) {
      debugPrint('❌ Error recording season champion: $e');
    }
  }

  /// Record top scorer for season
  Future<void> recordTopScorer({
    required String season,
    required String leagueId,
    required String playerId,
    required String playerName,
    required int goals,
  }) async {
    try {
      final database = _dataManager.database;
      final historyId = '${season}_$leagueId';
      final existing = await (database.select(
        database.seasonHistory,
      )..where((t) => t.id.equals(historyId))).getSingleOrNull();

      if (existing != null) {
        await database
            .into(database.seasonHistory)
            .insertOnConflictUpdate(
              db.SeasonHistoryCompanion.insert(
                id: historyId,
                season: existing.season,
                leagueId: existing.leagueId,
                championTeamId: existing.championTeamId,
                championTeamName: existing.championTeamName,
                championPoints: existing.championPoints,
                topScorerId: drift.Value(playerId),
                topScorerName: drift.Value(playerName),
                topScorerGoals: drift.Value(goals),
                createdAt: existing.createdAt,
              ),
            );
      }
      debugPrint('⚽ Top scorer $season: $playerName ($goals goals)');
    } catch (e) {
      debugPrint('❌ Error recording top scorer: $e');
    }
  }

  /// Get league history for a competition
  Future<List<LeagueSeasonHistory>> getLeagueHistory(String leagueId) async {
    try {
      final database = _dataManager.database;
      final rows =
          await (database.select(database.seasonHistory)
                ..where((t) => t.leagueId.equals(leagueId))
                ..orderBy([(t) => drift.OrderingTerm.desc(t.createdAt)]))
              .get();
      return rows
          .map(
            (r) => LeagueSeasonHistory(
              season: r.season,
              leagueId: r.leagueId,
              championTeamId: r.championTeamId,
              championTeamName: r.championTeamName,
              championPoints: r.championPoints,
              recordDate: r.createdAt,
            ),
          )
          .toList();
    } catch (e) {
      debugPrint('❌ Error getting league history: $e');
      return [];
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ── PLAYER CAREER HISTORY ────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────

  /// Update player career statistics
  Future<void> updatePlayerCareerStats({
    required String playerId,
    int? goals,
    int? assists,
    int? appearances,
  }) async {
    try {
      final player = await _dataManager.playerRepository.getPlayer(playerId);
      if (player == null) return;

      final newGoals = (player.goals) + (goals ?? 0);
      final newAssists = (player.assists) + (assists ?? 0);
      final newAppearances = (player.appearances) + (appearances ?? 0);

      await _dataManager.playerRepository.updatePlayer(
        playerId,
        goals: newGoals,
        assists: newAssists,
        appearances: newAppearances,
      );

      debugPrint(
        '📊 Updated ${player.name}: $newGoals G, $newAssists A, $newAppearances Apps',
      );
    } catch (e) {
      debugPrint('❌ Error updating player career stats: $e');
    }
  }

  /// Get player career history
  Future<PlayerCareerHistory> getPlayerCareerHistory(String playerId) async {
    try {
      final player = await _dataManager.playerRepository.getPlayer(playerId);
      if (player == null) {
        throw Exception('Player not found');
      }

      return PlayerCareerHistory(
        playerId: player.id,
        playerName: player.name,
        totalGoals: player.goals,
        totalAssists: player.assists,
        totalAppearances: player.appearances,
        yearsAtClub: player.yearsAtClub ?? 0,
        trophies: [], // CRITICAL FIX P2.4: Load from trophies table
        clubHistory:
            [], // Returns empty list - database schema needs history table
      );
    } catch (e) {
      debugPrint('❌ Error getting player career history: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ── CLUB LEGENDS ─────────────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────

  /// Check if player qualifies as club legend
  bool isClubLegend(db.Player player) {
    final yearsAtClub = player.yearsAtClub ?? 0;
    final appearances = player.appearances;
    final goals = player.goals;

    return yearsAtClub >= 5 || appearances >= 200 || goals >= 100;
  }

  /// Get all club legends for a team
  Future<List<db.Player>> getClubLegends(String teamId) async {
    try {
      final players = await _dataManager.playerRepository.getPlayersByTeam(
        teamId,
      );
      return players.where((p) => isClubLegend(p)).toList();
    } catch (e) {
      debugPrint('❌ Error getting club legends: $e');
      return [];
    }
  }

  /// Mark player as club legend (called when retiring)
  Future<void> markAsClubLegend({
    required String playerId,
    required String teamId,
  }) async {
    try {
      final player = await _dataManager.playerRepository.getPlayer(playerId);
      if (player == null) return;

      if (isClubLegend(player)) {
        final team = await _dataManager.teamRepository.getTeam(teamId);
        final database = _dataManager.database;
        final legendId = '${playerId}_$teamId';
        await database
            .into(database.clubLegends)
            .insertOnConflictUpdate(
              db.ClubLegendsCompanion.insert(
                id: legendId,
                playerId: playerId,
                playerName: player.name,
                teamId: teamId,
                teamName: team?.name ?? teamId,
                totalGoals: player.goals,
                totalAssists: player.assists,
                totalAppearances: player.appearances,
                yearsAtClub: player.yearsAtClub ?? 0,
                createdAt: DateTime.now(),
              ),
            );
        debugPrint('⭐ ${player.name} marked as club legend');
      }
    } catch (e) {
      debugPrint('❌ Error marking club legend: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ── ALL-TIME RECORDS ─────────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────

  /// Get all-time top scorer
  /// ENG-13-FIX: acepta un filtro opcional por equipos de la liga (antes
  /// getLeagueRecords reportaba récords MUNDIALES como si fueran de la liga).
  Future<PlayerRecord?> getAllTimeTopScorer({Set<String>? leagueTeamIds}) async {
    try {
      // H1-FIX: limit 10000 para no truncar al top-100 por rating.
      final allPlayers = await _dataManager.playerRepository.getAllPlayers(
        limit: 10000,
      );
      if (allPlayers.isEmpty) return null;

      final candidates = leagueTeamIds == null
          ? allPlayers
          : allPlayers
                .where((p) => leagueTeamIds.contains(p.teamId))
                .toList();
      if (candidates.isEmpty) return null;

      final topScorer = candidates.reduce(
        (a, b) => a.goals > b.goals ? a : b,
      );

      return PlayerRecord(
        playerId: topScorer.id,
        playerName: topScorer.name,
        value: topScorer.goals,
        recordType: 'Goals',
      );
    } catch (e) {
      debugPrint('❌ Error getting all-time top scorer: $e');
      return null;
    }
  }

  /// Get all-time appearance leader
  /// ENG-13-FIX: acepta un filtro opcional por equipos de la liga.
  Future<PlayerRecord?> getAllTimeAppearanceLeader({
    Set<String>? leagueTeamIds,
  }) async {
    try {
      // H1-FIX: limit 10000 para no truncar al top-100 por rating.
      final allPlayers = await _dataManager.playerRepository.getAllPlayers(
        limit: 10000,
      );
      if (allPlayers.isEmpty) return null;

      final candidates = leagueTeamIds == null
          ? allPlayers
          : allPlayers
                .where((p) => leagueTeamIds.contains(p.teamId))
                .toList();
      if (candidates.isEmpty) return null;

      final leader = candidates.reduce(
        (a, b) => a.appearances > b.appearances ? a : b,
      );

      return PlayerRecord(
        playerId: leader.id,
        playerName: leader.name,
        value: leader.appearances,
        recordType: 'Appearances',
      );
    } catch (e) {
      debugPrint('❌ Error getting appearance leader: $e');
      return null;
    }
  }

  /// Get most successful team (by titles), contando campeonatos reales de la
  /// tabla `seasonHistory` (que `processSeasonEnd` rellena cada temporada).
  /// Si aún no hay campeonatos registrados, devuelve al líder actual como
  /// "equipo más exitoso" provisional.
  Future<TeamRecord?> getMostSuccessfulTeam(String leagueId) async {
    try {
      // Get all teams in league
      final teams = await _dataManager.teamRepository.getTeamsByLeague(
        leagueId,
      );
      if (teams.isEmpty) return null;

      // Count real titles from the season history table (per league).
      final database = _dataManager.database;
      final historyRows =
          await (database.select(database.seasonHistory)
                ..where((r) => r.leagueId.equals(leagueId)))
              .get();

      final titleCounts = <String, int>{};
      for (final row in historyRows) {
        titleCounts[row.championTeamId] =
            (titleCounts[row.championTeamId] ?? 0) + 1;
      }

      var maxTitles = 0;
      db.Team? topTeam;
      for (final team in teams) {
        final count = titleCounts[team.id] ?? 0;
        if (count > maxTitles) {
          maxTitles = count;
          topTeam = team;
        }
      }

      // Sin campeonatos registrados todavía: usar al líder actual de la tabla
      // como "equipo más exitoso" provisional (defensor del título), en vez
      // de devolver un teams.first arbitrario.
      if (topTeam == null) {
        final table = await _dataManager.leagueRepository.getLeagueTable(
          leagueId,
        );
        if (table.isNotEmpty) {
          final leader = await _dataManager.teamRepository.getTeam(
            table.first.teamId,
          );
          if (leader != null) {
            return TeamRecord(
              teamId: leader.id,
              teamName: leader.name,
              value: 0,
              recordType: 'Most Successful',
            );
          }
        }
        topTeam = teams.first;
      }

      return TeamRecord(
        teamId: topTeam.id,
        teamName: topTeam.name,
        value: maxTitles,
        recordType: 'Most Successful',
      );
    } catch (e) {
      debugPrint('❌ Error getting most successful team: $e');
      return null;
    }
  }

  /// Get all records for a league
  Future<LeagueRecords> getLeagueRecords(String leagueId) async {
    try {
      // ENG-13-FIX: los récords deben ser DE ESTA liga (antes escaneaban
      // todos los jugadores del mundo → un goleador de la Premier aparecía
      // como récord histórico de tu liga).
      final leagueTeams = await _dataManager.teamRepository.getTeamsByLeague(
        leagueId,
      );
      final leagueTeamIds = {for (final t in leagueTeams) t.id};

      final topScorer = await getAllTimeTopScorer(
        leagueTeamIds: leagueTeamIds,
      );
      final appearanceLeader = await getAllTimeAppearanceLeader(
        leagueTeamIds: leagueTeamIds,
      );
      // F3-FIX: ya no devuelve null (stub) — se implementa el equipo más
      // exitoso contando campeonatos reales de seasonHistory.
      final mostSuccessful = await getMostSuccessfulTeam(leagueId);

      return LeagueRecords(
        leagueId: leagueId,
        allTimeTopScorer: topScorer,
        allTimeAppearanceLeader: appearanceLeader,
        mostSuccessfulTeam: mostSuccessful,
      );
    } catch (e) {
      debugPrint('❌ Error getting league records: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ── SEASON SUMMARIES ─────────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────

  /// Generate end-of-season summary
  Future<SeasonSummary> generateSeasonSummary({
    required String season,
    required String leagueId,
  }) async {
    try {
      // Get champion
      final leagueTable = await _dataManager.leagueRepository.getLeagueTable(
        leagueId,
      );
      final champion = leagueTable.isNotEmpty ? leagueTable.first : null;

      // H4-FIX: resolver el nombre real del campeón (antes mostraba el UUID
      // teamId en la UI).
      String? championName;
      if (champion != null) {
        final championTeam = await _dataManager.teamRepository.getTeam(
          champion.teamId,
        );
        championName = championTeam?.name ?? champion.teamId;
      }

      // H6-FIX: el pichichi debe ser de ESTA liga (antes se calculaba sobre
      // TODOS los jugadores del mundo y se etiquetaba como de tu liga).
      // H1-FIX: getAllPlayers(limit:10000) para no truncar al top-100 por rating.
      final leagueTeams = await _dataManager.teamRepository.getTeamsByLeague(
        leagueId,
      );
      final leagueTeamIds = {for (final t in leagueTeams) t.id};
      final allPlayers = await _dataManager.playerRepository.getAllPlayers(
        limit: 10000,
      );
      final leaguePlayers = allPlayers
          .where((p) => leagueTeamIds.contains(p.teamId))
          .toList();
      final topScorer = leaguePlayers.isEmpty
          ? null
          // SEASON-STATS-FIX: pichichi por goles DE TEMPORADA (v11), no de
          // carrera (los acumulados inflaban el resumen cada año).
          : leaguePlayers.reduce((a, b) => a.seasonGoals > b.seasonGoals ? a : b);

      return SeasonSummary(
        season: season,
        leagueId: leagueId,
        championTeamName: championName ?? 'Unknown',
        championPoints: champion?.points ?? 0,
        topScorerName: topScorer?.name ?? 'Unknown',
        topScorerGoals: topScorer?.seasonGoals ?? 0,
        // ENG-18-FIX: sum(team.played) y sum(team.goalsFor) cuentan cada
        // partido/gol DOS veces (una por equipo) → se divide entre 2.
        totalMatches: leagueTable.fold<int>(
          0,
          (sum, team) => sum + team.played,
        ) ~/
            2,
        totalGoals: leagueTable.fold<int>(
          0,
          (sum, team) => sum + team.goalsFor,
        ) ~/
            2,
      );
    } catch (e) {
      debugPrint('❌ Error generating season summary: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ── MILESTONE DETECTION ──────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────

  /// Check for milestones after match
  Future<List<Milestone>> checkMilestones(String playerId) async {
    try {
      final player = await _dataManager.playerRepository.getPlayer(playerId);
      if (player == null) return [];

      final milestones = <Milestone>[];

      // Goals milestones
      // H5-FIX: comparar por umbral (>=) y no por igualdad (==). Antes, un
      // jugador que pasaba de 49 a 51 goles en un partido (o entre chequeos
      // anuales) perdía el hito 50 PARA SIEMPRE. La persistencia es
      // idempotente por id ('playerId_Goals_50'), así que no se duplica.
      final goals = player.goals;
      if (goals >= 50 || goals >= 100 || goals >= 200 || goals >= 300) {
        // Elegir el mayor umbral alcanzado para no duplicar en la lista
        final milestoneValue = goals >= 300
            ? 300
            : goals >= 200
            ? 200
            : goals >= 100
            ? 100
            : 50;
        milestones.add(
          Milestone(
            playerId: player.id,
            playerName: player.name,
            type: 'Goals',
            value: milestoneValue,
            description:
                '${player.name} reaches $milestoneValue career goals!',
          ),
        );
      }

      // Appearances milestones
      final apps = player.appearances;
      if (apps >= 100 ||
          apps >= 200 ||
          apps >= 300 ||
          apps >= 400 ||
          apps >= 500) {
        final milestoneValue = apps >= 500
            ? 500
            : apps >= 400
            ? 400
            : apps >= 300
            ? 300
            : apps >= 200
            ? 200
            : 100;
        milestones.add(
          Milestone(
            playerId: player.id,
            playerName: player.name,
            type: 'Appearances',
            value: milestoneValue,
            description:
                '${player.name} reaches $milestoneValue career appearances!',
          ),
        );
      }

      // Years at club milestones
      final years = player.yearsAtClub ?? 0;
      if (years >= 5 || years >= 10 || years >= 15) {
        final milestoneValue = years >= 15
            ? 15
            : years >= 10
            ? 10
            : 5;
        milestones.add(
          Milestone(
            playerId: player.id,
            playerName: player.name,
            type: 'Loyalty',
            value: milestoneValue,
            description: '${player.name} completes $milestoneValue years at the club!',
          ),
        );
      }

      // Persist each milestone to the DB
      final database = _dataManager.database;
      // FIX-AUDIT-RELOJ: fecha del juego para el achievedDate de los hitos.
      final gs = await _dataManager.gameStateRepository.getGameState();
      for (final milestone in milestones) {
        final milestoneId = '${playerId}_${milestone.type}_${milestone.value}';
        try {
          await database
              .into(database.milestones)
              .insertOnConflictUpdate(
                db.MilestonesCompanion.insert(
                  id: milestoneId,
                  playerId: playerId,
                  playerName: player.name,
                  milestoneType: milestone.type,
                  milestoneValue: milestone.value,
                  description: milestone.description,
                  // FIX-AUDIT-RELOJ: hito fechado con la fecha del juego.
                  achievedDate: GameClock.isoDate(
                    currentSeason: gs?.currentSeason,
                    currentGameweek: gs?.currentGameweek ?? 1,
                  ),
                  createdAt: DateTime.now(),
                ),
              );
        } catch (e) {
          debugPrint('⚠️ Could not persist milestone ${milestone.type}: $e');
        }
      }

      return milestones;
    } catch (e) {
      debugPrint('❌ Error checking milestones: $e');
      return [];
    }
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// ── DATA MODELS ──────────────────────────────────────────────────────────────
// ═════════════════════════════════════════════════════════════════════════════

/// League season history entry
class LeagueSeasonHistory {
  final String season;
  final String leagueId;
  final String championTeamId;
  final String championTeamName;
  final int championPoints;
  final DateTime recordDate;

  LeagueSeasonHistory({
    required this.season,
    required this.leagueId,
    required this.championTeamId,
    required this.championTeamName,
    required this.championPoints,
    required this.recordDate,
  });

  Map<String, dynamic> toJson() => {
    'season': season,
    'leagueId': leagueId,
    'championTeamId': championTeamId,
    'championTeamName': championTeamName,
    'championPoints': championPoints,
    'recordDate': recordDate.toIso8601String(),
  };

  factory LeagueSeasonHistory.fromJson(Map<String, dynamic> json) {
    return LeagueSeasonHistory(
      season: json['season'] as String,
      leagueId: json['leagueId'] as String,
      championTeamId: json['championTeamId'] as String,
      championTeamName: json['championTeamName'] as String,
      championPoints: json['championPoints'] as int,
      recordDate: DateTime.parse(json['recordDate'] as String),
    );
  }
}

/// Player career history
class PlayerCareerHistory {
  final String playerId;
  final String playerName;
  final int totalGoals;
  final int totalAssists;
  final int totalAppearances;
  final int yearsAtClub;
  final List<Trophy> trophies;
  final List<ClubHistory> clubHistory;

  PlayerCareerHistory({
    required this.playerId,
    required this.playerName,
    required this.totalGoals,
    required this.totalAssists,
    required this.totalAppearances,
    required this.yearsAtClub,
    required this.trophies,
    required this.clubHistory,
  });
}

/// Trophy won by player
class Trophy {
  final String trophyName;
  final String season;
  final String teamName;

  Trophy({
    required this.trophyName,
    required this.season,
    required this.teamName,
  });
}

/// Club history entry for player
class ClubHistory {
  final String teamName;
  final String startSeason;
  final String endSeason;
  final int appearances;
  final int goals;

  ClubHistory({
    required this.teamName,
    required this.startSeason,
    required this.endSeason,
    required this.appearances,
    required this.goals,
  });
}

/// Player record
class PlayerRecord {
  final String playerId;
  final String playerName;
  final int value;
  final String recordType;

  PlayerRecord({
    required this.playerId,
    required this.playerName,
    required this.value,
    required this.recordType,
  });

  @override
  String toString() => '$playerName: $value $recordType';
}

/// Team record
class TeamRecord {
  final String teamId;
  final String teamName;
  final int value;
  final String recordType;

  TeamRecord({
    required this.teamId,
    required this.teamName,
    required this.value,
    required this.recordType,
  });

  @override
  String toString() => '$teamName: $value $recordType';
}

/// League records
class LeagueRecords {
  final String leagueId;
  final PlayerRecord? allTimeTopScorer;
  final PlayerRecord? allTimeAppearanceLeader;
  final TeamRecord? mostSuccessfulTeam;

  LeagueRecords({
    required this.leagueId,
    this.allTimeTopScorer,
    this.allTimeAppearanceLeader,
    this.mostSuccessfulTeam,
  });
}

/// Season summary
class SeasonSummary {
  final String season;
  final String leagueId;
  final String championTeamName;
  final int championPoints;
  final String topScorerName;
  final int topScorerGoals;
  final int totalMatches;
  final int totalGoals;

  SeasonSummary({
    required this.season,
    required this.leagueId,
    required this.championTeamName,
    required this.championPoints,
    required this.topScorerName,
    required this.topScorerGoals,
    required this.totalMatches,
    required this.totalGoals,
  });

  @override
  String toString() {
    return 'Season $season: $championTeamName ($championPoints pts), '
        'Top Scorer: $topScorerName ($topScorerGoals goals)';
  }
}

/// Milestone achievement
class Milestone {
  final String playerId;
  final String playerName;
  final String type;
  final int value;
  final String description;

  Milestone({
    required this.playerId,
    required this.playerName,
    required this.type,
    required this.value,
    required this.description,
  });

  @override
  String toString() => description;
}
