/// Player Valuation Service
///
/// Dynamically calculates and tracks player market values.
/// Updates weekly based on:
/// - Player rating changes
/// - Age progression
/// - Recent performance
/// - Contract status
/// - Team reputation
///
/// Values are used for transfer pricing and squad asset calculations.
library;

import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../logging/app_logger.dart';
import '../models/financial_models.dart';

class PlayerValuationService {
  final DataManager _dataManager;

  // Cache for valuation history
  // CRITICAL FIX P2.2: Limit history to 52 weeks per player (LRU cache)
  // Previously: Grew indefinitely, could reach 10k+ entries
  // Now: Max 52 entries per player (1 year of weekly valuations)
  static const int maxHistoryPerPlayer = 52;
  final Map<String, List<PlayerValuationHistory>> _valuationHistory = {};

  PlayerValuationService({required DataManager dataManager})
    : _dataManager = dataManager {
    if (kDebugMode) {
      debugPrint('✓ PlayerValuationService initialized');
    }
  }

  /// Calculate dynamic market value for a player
  Future<int> calculatePlayerValue(db.Player player, String teamId) async {
    final team = await _dataManager.teamRepository.getTeam(teamId);
    if (team == null) {
      return player.marketValue; // Fallback to base value
    }

    final gameState = await _dataManager.gameStateRepository.getGameState();
    final leaguePosition = gameState?.leaguePosition ?? 10;

    // Get recent performance (last 5 matches)
    final recentPerformance = await _calculateRecentPerformance(player.id);

    // Get contract info
    var contractYears = 1;
    try {
      final playerContract = await _dataManager.contractRepository
          .getContractByPlayer(player.id);
      if (playerContract != null) {
        final endDate = playerContract.endDate;
        if (endDate != null && endDate.isNotEmpty) {
          // P2.10: Use tryParse to avoid FormatException on malformed dates
          final parsed = DateTime.tryParse(endDate);
          if (parsed != null) {
            contractYears = (parsed.year - DateTime.now().year).clamp(0, 10);
          }
        }
      }
    } catch (e) {
      // Fallback to default if method unavailable
      AppLogger.warning(
        'player_valuation: años de contrato no calculables, se usa 1: $e',
      );
      contractYears = 1;
    }

    final model = PlayerValuationModel(
      rating: player.rating,
      potential: player.potential ?? player.rating,
      age: player.age,
      contractYearsRemaining: contractYears,
      recentPerformance: recentPerformance,
      leaguePosition: leaguePosition,
      teamReputation: team.reputation,
      baseMarketValue: player.marketValue,
    );

    return model.calculateDynamicValue();
  }

  /// Calculate market values for entire squad
  Future<Map<String, int>> calculateSquadValuation(String teamId) async {
    final team = await _dataManager.teamRepository.getTeamWithPlayers(
      teamId,
      _dataManager.playerRepository,
    );

    if (team == null || team.players.isEmpty) {
      return {};
    }

    final valuations = <String, int>{};

    for (final player in team.players) {
      final value = await calculatePlayerValue(player, teamId);
      valuations[player.id] = value;
    }

    return valuations;
  }

  /// Get total squad market value
  Future<int> getSquadTotalValue(String teamId) async {
    final valuations = await calculateSquadValuation(teamId);
    return valuations.values.fold<int>(0, (sum, value) => sum + value);
  }

  /// Record player valuation (creates history entry)
  Future<void> recordValuation(
    db.Player player,
    int valuedAt,
    String season,
    int week,
  ) async {
    final history = PlayerValuationHistory(
      id: 'val_${player.id}_${season}_w$week',
      playerId: player.id,
      week: week,
      season: season,
      marketValue: valuedAt,
      rating: player.rating,
      age: player.age,
      recordedAt: DateTime.now(),
    );

    _valuationHistory[player.id] ??= [];
    _valuationHistory[player.id]!.add(history);

    // CRITICAL FIX P2.2: Enforce LRU cache limit (52 weeks per player)
    if (_valuationHistory[player.id]!.length > maxHistoryPerPlayer) {
      // Remove oldest entry (FIFO - First In First Out)
      _valuationHistory[player.id]!.removeAt(0);
      if (kDebugMode) {
        debugPrint(
          '🧹 Valuation history trimmed for ${player.name} (kept last $maxHistoryPerPlayer weeks)',
        );
      }
    }

    if (kDebugMode) {
      debugPrint(
        '📊 Valuation recorded: ${player.name} = €${valuedAt}M (Rating: ${player.rating})',
      );
    }

    // Persist updated market value to database
    await _dataManager.playerRepository.updatePlayer(
      player.id,
      marketValue: valuedAt,
    );
  }

  /// Get players sorted by market value
  Future<List<(db.Player, int)>> getSquadByValue(String teamId) async {
    final team = await _dataManager.teamRepository.getTeamWithPlayers(
      teamId,
      _dataManager.playerRepository,
    );

    if (team == null || team.players.isEmpty) {
      return [];
    }

    final valued = <(db.Player, int)>[];

    for (final player in team.players) {
      final value = await calculatePlayerValue(player, teamId);
      valued.add((player, value));
    }

    // Sort by value descending
    valued.sort((a, b) => b.$2.compareTo(a.$2));

    return valued;
  }

  /// Get players whose value is rising (good investment candidates)
  Future<List<(db.Player, int, double)>> getRisingValuePlayers(
    String teamId,
  ) async {
    final team = await _dataManager.teamRepository.getTeamWithPlayers(
      teamId,
      _dataManager.playerRepository,
    );

    if (team == null || team.players.isEmpty) {
      return [];
    }

    final rising = <(db.Player, int, double)>[];

    for (final player in team.players) {
      final history = _valuationHistory[player.id] ?? [];
      if (history.length >= 2) {
        final oldestRecord = history.first;
        final newestRecord = history.last;

        final percentChange = newestRecord.getPercentageChange(oldestRecord);

        if (percentChange > 5) {
          // Rising 5%+
          rising.add((player, newestRecord.marketValue, percentChange));
        }
      }
    }

    // Sort by percentage change descending
    rising.sort((a, b) => b.$3.compareTo(a.$3));

    return rising;
  }

  /// Get players approaching their peak years
  Future<List<(db.Player, int)>> getPeakPlayersThisSeason(String teamId) async {
    final team = await _dataManager.teamRepository.getTeamWithPlayers(
      teamId,
      _dataManager.playerRepository,
    );

    if (team == null || team.players.isEmpty) {
      return [];
    }

    final peaking = <(db.Player, int)>[];

    for (final player in team.players) {
      // Players aged 25-30 are considered in peak
      if (player.age >= 25 && player.age <= 30) {
        final value = await calculatePlayerValue(player, teamId);
        peaking.add((player, value));
      }
    }

    // Sort by value descending
    peaking.sort((a, b) => b.$2.compareTo(a.$2));

    return peaking;
  }

  /// Suggest sell candidates (aging or declining value)
  Future<List<(db.Player, int, String)>> getSellCandidates(
    String teamId,
  ) async {
    final team = await _dataManager.teamRepository.getTeamWithPlayers(
      teamId,
      _dataManager.playerRepository,
    );

    if (team == null || team.players.isEmpty) {
      return [];
    }

    final candidates = <(db.Player, int, String)>[];

    for (final player in team.players) {
      final value = await calculatePlayerValue(player, teamId);
      var reason = '';

      // Aging player past peak
      if (player.age > 32) {
        reason = 'Aging player (${player.age}yo), declining value';
        candidates.add((player, value, reason));
        continue;
      }

      // Check value trend
      final history = _valuationHistory[player.id] ?? [];
      if (history.length >= 3) {
        final recent = history.sublist(history.length - 3);
        final values = recent.map((h) => h.marketValue).toList();

        // Declining if each value < previous
        if (values[0] > values[1] && values[1] > values[2]) {
          final decline = ((values[0] - values[2]) / values[0] * 100)
              .toStringAsFixed(1);
          reason = 'Declining value (-$decline% in 3 weeks)';
          candidates.add((player, value, reason));
        }
      }

      // High salary but low rating
      // SALARY-UNITS-FIX: los salarios están en EUROS/semana (seed
      // 20.000–80.000). Antes el umbral era `> 200` (pensado para miles):
      // siempre cierto → TODO jugador con rating <70 aparecía como candidato
      // por "salario caro". Umbral realista: >€150k/semana.
      if (player.salary > 150000 && player.rating < 70) {
        final salaryK = (player.salary / 1000).round();
        reason =
            'Expensive salary (€${salaryK}k/week) vs low rating (${player.rating})';
        candidates.add((player, value, reason));
      }
    }

    // Remove duplicates and sort by value
    final seen = <String>{};
    final unique = candidates.where((c) {
      if (seen.contains(c.$1.id)) return false;
      seen.add(c.$1.id);
      return true;
    }).toList();

    unique.sort((a, b) => b.$2.compareTo(a.$2));

    return unique;
  }

  /// Get valuation trend for a player
  Future<PlayerValuationTrend?> getValuationTrend(String playerId) async {
    final history = _valuationHistory[playerId] ?? [];
    if (history.length < 2) return null;

    final oldest = history.first;
    final newest = history.last;

    return PlayerValuationTrend(
      playerId: playerId,
      oldestValue: oldest.marketValue,
      latestValue: newest.marketValue,
      changeAmount: newest.getValueChange(oldest),
      percentChange: newest.getPercentageChange(oldest),
      weeksTracked: history.length,
      trend: _calculateTrend(history),
    );
  }

  /// Calculate trend direction (up, stable, down)
  String _calculateTrend(List<PlayerValuationHistory> history) {
    if (history.length < 3) return 'unknown';

    final recent = history.sublist(history.length - 3);
    var ups = 0;
    var downs = 0;

    for (int i = 1; i < recent.length; i++) {
      if (recent[i].marketValue > recent[i - 1].marketValue) {
        ups++;
      } else if (recent[i].marketValue < recent[i - 1].marketValue) {
        downs++;
      }
    }

    if (ups > downs) return 'rising';
    if (downs > ups) return 'declining';
    return 'stable';
  }

  /// Calculate recent performance (1-10 scale)
  Future<double> _calculateRecentPerformance(String playerId) async {
    // Placeholder: returns average rating (would need match performance tracking)
    // For now, return middle-of-road form
    return 7.0;
  }

  /// Clear history cache (for testing)
  void clearCache() {
    _valuationHistory.clear();
  }

  /// Get valuation summary for UI
  Future<Map<String, dynamic>> getValuationSummary(String teamId) async {
    final total = await getSquadTotalValue(teamId);
    final topPlayers = await getSquadByValue(teamId);
    final sellCandidates = await getSellCandidates(teamId);

    return {
      'totalSquadValue': total,
      'topPlayer': topPlayers.isNotEmpty
          ? {'name': topPlayers.first.$1.name, 'value': topPlayers.first.$2}
          : null,
      'leastValued': topPlayers.isNotEmpty
          ? {'name': topPlayers.last.$1.name, 'value': topPlayers.last.$2}
          : null,
      'sellCandidatesCount': sellCandidates.length,
      'averagePlayerValue': topPlayers.isNotEmpty
          ? total ~/ topPlayers.length
          : 0,
    };
  }
}

/// Player valuation trend data
class PlayerValuationTrend {
  final String playerId;
  final int oldestValue;
  final int latestValue;
  final int changeAmount;
  final double percentChange;
  final int weeksTracked;
  final String trend; // 'rising', 'declining', 'stable', 'unknown'

  PlayerValuationTrend({
    required this.playerId,
    required this.oldestValue,
    required this.latestValue,
    required this.changeAmount,
    required this.percentChange,
    required this.weeksTracked,
    required this.trend,
  });

  String getDescription() {
    if (changeAmount > 0) {
      return '+€${changeAmount}M (+${percentChange.toStringAsFixed(1)}%) in $weeksTracked weeks';
    } else {
      return '-€${changeAmount.abs()}M (${percentChange.toStringAsFixed(1)}%) in $weeksTracked weeks';
    }
  }
}
