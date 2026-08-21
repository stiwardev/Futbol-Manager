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

    // Get current form (placeholder - could track actual match results)
    final recentMatches = await _dataManager.matchRepository.getAllMatches();
    final teamMatches = recentMatches
        .where(
          (m) =>
              (m.homeTeamId == teamId || m.awayTeamId == teamId) &&
              m.status == 'completed',
        )
        .take(5)
        .toList();
    final currentForm = _calculateForm(teamMatches);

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

  /// Calculate current form (1-10) from recent matches
  double _calculateForm(List matches) {
    if (matches.isEmpty) return 7.0;

    double totalPoints = 0;
    for (final match in matches) {
      if (match.status != 'completed') continue;

      // Calculate points from match result
      if (match.homeScore == null || match.awayScore == null) continue;

      // Placeholder - without team ID context, return neutral form
      // In production, would need to track team's performance
      totalPoints += 2;
    }

    // Convert to 1-10 scale
    final avgPoints = totalPoints / matches.length;
    return 1 + (avgPoints * 2); // 1-7 range
  }

  /// Get revenue statistics for season
  Future<Map<String, dynamic>> getSeasonStats(String teamId) async {
    // This would aggregate all match revenues for the season
    final allMatches = await _dataManager.matchRepository.getAllMatches();
    final homeMatches = allMatches.where(
      (m) => m.homeTeamId == teamId && m.status == 'completed',
    );

    int totalRevenue = 0;
    double avgAttendance = 0;
    int matchCount = 0;

    final config = await getOrCreateConfig(teamId);
    for (final match in homeMatches) {
      if (match.attendance != null && config.stadiumCapacity > 0) {
        avgAttendance += (match.attendance! / config.stadiumCapacity);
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
