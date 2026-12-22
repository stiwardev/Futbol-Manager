/// Ticket Revenue Service
///
/// Manages stadium ticket revenue calculation and tracking.
/// Depends on:
/// - Stadium capacity
/// - Team popularity
/// - League position
/// - Rival matches
///
/// This service extends the basic match income calculation with dynamic
/// attendance and revenue modeling.
library;

import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../models/financial_models.dart';

class TicketRevenueService {
  final DataManager _dataManager;

  TicketRevenueService({required DataManager dataManager})
    : _dataManager = dataManager {
    if (kDebugMode) {
      debugPrint('✓ TicketRevenueService initialized');
    }
  }

  /// Get or create ticket revenue configuration for team
  Future<TicketRevenueConfig> getOrCreateConfig(String teamId) async {
    // Try to load from database first
    final dbConfig =
        await _dataManager.ticketRevenueRepository.getConfigByTeam(teamId);

    if (dbConfig != null) {
      // Return existing config from DB
      return TicketRevenueConfig(
        id: dbConfig.id,
        teamId: teamId,
        stadiumCapacity: dbConfig.stadiumCapacity,
        baseTicketPrice: dbConfig.baseTicketPrice,
        currentAttendanceRate: dbConfig.avgAttendanceRate,
        popularityMultiplier: dbConfig.popularityFactor,
        attendanceHistory: [],
        createdAt: dbConfig.createdAt,
        updatedAt: dbConfig.updatedAt,
      );
    }

    // Create new config from team data
    final team = await _dataManager.teamRepository.getTeam(teamId);
    if (team == null) {
      throw Exception('Team not found: $teamId');
    }

    final stadiumCapacity = _getStadiumCapacity(team.stadiumName ?? '');
    final popularity = team.reputation / 100.0; // 0.5 to 1.5 range

    final config = TicketRevenueConfig(
      id: 'ticket_config_$teamId',
      teamId: teamId,
      stadiumCapacity: stadiumCapacity,
      baseTicketPrice: _calculateBaseTicketPrice(stadiumCapacity),
      currentAttendanceRate: 0.7, // 70% average
      popularityMultiplier: 0.5 + (popularity * 0.5),
      attendanceHistory: [],
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    // Persist to database
    final userId = _dataManager.firebaseService.currentUserId;
    await _dataManager.ticketRevenueRepository.createTicketRevenueConfig(
      db.TicketRevenueConfigsCompanion(
        id: drift.Value(config.id),
        teamId: drift.Value(teamId),
        stadiumCapacity: drift.Value(config.stadiumCapacity),
        baseTicketPrice: drift.Value(config.baseTicketPrice),
        popularityFactor: drift.Value(config.popularityMultiplier),
        avgAttendanceRate: drift.Value(config.currentAttendanceRate),
        userId: drift.Value(userId),
        isSynced: const drift.Value(false),
        createdAt: drift.Value(config.createdAt),
        updatedAt: drift.Value(config.updatedAt),
      ),
    );

    return config;
  }

  /// Calculate ticket revenue for an upcoming match
  Future<int> calculateMatchRevenue({
    required String teamId,
    required String? opponentTeamId,
    required bool isHomeMatch,
  }) async {
    if (!isHomeMatch) return 0; // Only home matches generate ticket revenue

    final config = await getOrCreateConfig(teamId);
    final gameState = await _dataManager.gameStateRepository.getGameState();
    if (gameState == null) return 0;

    // Get league position
    final leaguePosition = gameState.leaguePosition ?? 10;

    // Check if opponent is a rival
    final isRivalMatch = await _isRivalMatch(teamId, opponentTeamId);

    // TICKETS-FIX2: los partidos se guardan con status='finished' (ver
    // match_repository.saveMatchResult), no 'completed'. Antes este filtro
    // no matcheaba NUNCA y la forma era siempre el placeholder 7.0.
    // TEM-05-FIX: filtrar por equipo en la query en vez de traer todo.
    final recentMatches = await _dataManager.matchRepository.getAllMatches(
      limit: 30,
      teamId: teamId,
    );
    final teamMatches = recentMatches
        .where(
          (m) =>
              (m.homeTeamId == teamId || m.awayTeamId == teamId) &&
              m.status == 'finished',
        )
        .take(5)
        .toList();
    final currentForm = _calculateForm(teamId, teamMatches);

    return config.calculateMatchRevenue(
      leaguePosition: leaguePosition,
      isRivalMatch: isRivalMatch,
      currentForm: currentForm,
    );
  }

  /// Record actual attendance for a match
  Future<void> recordAttendance(String teamId, double attendanceRate) async {
    final config = await getOrCreateConfig(teamId);

    // TICKETS-FIX: updateAttendance es inmutable y devuelve la config
    // actualizada; antes el resultado se descartaba y se persistía la media
    // VIEJA (el historial de asistencia nunca cambiaba).
    final updated = config.updateAttendance(attendanceRate);

    // Persist updated config to database
    await _dataManager.ticketRevenueRepository.updateAttendanceRate(
      teamId,
      updated.currentAttendanceRate,
    );

    if (kDebugMode) {
      debugPrint(
        '📊 Attendance recorded: ${(attendanceRate * 100).toStringAsFixed(1)}%',
      );
    }
  }

  /// Get team's stadium capacity
  int _getStadiumCapacity(String stadiumName) {
    final stadiumCapacities = {
      'Old Trafford': 75000,
      'Etihad Stadium': 55000,
      'Anfield': 54000,
      'Emirates Stadium': 60000,
      'Stamford Bridge': 40834,
      'St James\' Park': 52305,
      'Liverpool': 52000,
      'Tottenham Hotspur Stadium': 62850,
      'Leicester City': 32261,
      'Burnley': 21944,
      'Crystal Palace': 25486,
    };

    return stadiumCapacities[stadiumName] ?? 35000;
  }

  /// Calculate base ticket price based on stadium size
  int _calculateBaseTicketPrice(int stadiumCapacity) {
    // Larger stadiums or more prestigious = higher base price
    if (stadiumCapacity > 60000) return 65;
    if (stadiumCapacity > 50000) return 55;
    if (stadiumCapacity > 40000) return 50;
    if (stadiumCapacity > 30000) return 45;
    return 40;
  }

  /// Check if two teams are rivals
  Future<bool> _isRivalMatch(String teamId, String? opponentId) async {
    if (opponentId == null) return false;

    // Simple rivals logic - could be enhanced with league data
    // For now, assume teams in same league are potential rivals
    final team1League = await _getTeamLeague(teamId);
    final team2League = await _getTeamLeague(opponentId);

    return team1League == team2League;
  }

  /// Get team's league ID
  Future<String?> _getTeamLeague(String teamId) async {
    final team = await _dataManager.teamRepository.getTeam(teamId);
    return team?.leagueId;
  }

  /// Calculate current form (1-7 scale) from recent match results
  ///
  /// TICKETS-FIX2: antes sumaba 2 puntos fijos por partido sin mirar el
  /// resultado (forma constante ~7 siempre). Ahora puntúa como una liga:
  /// victoria=3, empate=1, derrota=0, desde la perspectiva de [teamId].
  double _calculateForm(String teamId, List matches) {
    if (matches.isEmpty) return 7.0;

    int totalPoints = 0;
    int counted = 0;
    for (final match in matches) {
      if (match.status != 'finished') continue;
      final homeScore = match.homeScore;
      final awayScore = match.awayScore;
      if (homeScore == null || awayScore == null) continue;

      final isHome = match.homeTeamId == teamId;
      final goalsFor = isHome ? homeScore : awayScore;
      final goalsAgainst = isHome ? awayScore : homeScore;

      totalPoints += goalsFor > goalsAgainst
          ? 3
          : (goalsFor == goalsAgainst ? 1 : 0);
      counted++;
    }

    if (counted == 0) return 7.0;

    // Convert to 1-7 scale (avgPoints max = 3 → form max = 7)
    final avgPoints = totalPoints / counted;
    return 1 + (avgPoints * 2);
  }

  /// Get revenue statistics for season
  Future<Map<String, dynamic>> getSeasonStats(String teamId) async {
    // TICKETS-FIX2: status 'finished' (los guardados por saveMatchResult);
    // antes se filtraba por 'completed' y la lista salía SIEMPRE vacía.
    final homeMatches = await _dataManager.matchRepository.getAllMatches(
      limit: 60,
      teamId: teamId,
    );
    final finishedHome = homeMatches
        .where((m) => m.homeTeamId == teamId && m.status == 'finished')
        .toList();

    int totalRevenue = 0;
    double avgAttendance = 0;
    int matchCount = 0;

    final config = await getOrCreateConfig(teamId);
    for (final match in finishedHome) {
      if (match.attendance != null && config.stadiumCapacity > 0) {
        avgAttendance += (match.attendance! / config.stadiumCapacity);

        // Estimación de taquilla coherente con calculateMatchRevenue
        // (UNITS-FIX): asistencia × precio en euros → millones, con el mismo
        // piso de 1M para no perder partidos pequeños por redondeo.
        final revenueMillions =
            ((match.attendance! * config.baseTicketPrice) ~/ 1000000)
                .clamp(1, 999);
        totalRevenue += revenueMillions;
        matchCount++;
      }
    }

    return {
      'totalRevenue': totalRevenue,
      'matchCount': matchCount,
      'averageAttendance': matchCount > 0 ? avgAttendance / matchCount : 0,
      'lastUpdated': DateTime.now(),
    };
  }
}
