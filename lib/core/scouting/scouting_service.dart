import 'dart:math';
import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

/// Scouting system for player evaluation
///
/// Features:
/// - Scout players, teams, and regions
/// - Reports with accuracy variation based on scout skill
/// - Both human and AI teams use scouting
/// - Estimated ratings, potential, injury risk
class ScoutingService {
  final DataManager _dataManager;
  final Random _random = Random();

  ScoutingService({required DataManager dataManager})
    : _dataManager = dataManager;

  /// Generate a scouting report for a player
  Future<ScoutReport> scoutPlayer({
    required String playerId,
    required int scoutSkill, // 1-100
  }) async {
    try {
      final player = await _dataManager.playerRepository.getPlayer(playerId);
      if (player == null) {
        throw Exception('Player not found');
      }

      // Calculate accuracy variance based on scout skill
      final accuracyVariance = _calculateAccuracyVariance(scoutSkill);

      // Estimated rating (with variance)
      final actualRating = player.rating;
      final ratingVariance = (accuracyVariance * actualRating / 100).round();
      final estimatedRating = _applyVariance(actualRating, ratingVariance);

      // Estimated potential (with variance)
      final actualPotential = player.potential ?? actualRating + 5;
      final potentialVariance = (accuracyVariance * actualPotential / 100)
          .round();
      final estimatedPotentialMin = _applyVariance(
        actualPotential,
        potentialVariance,
      );
      // SCOUT-CAP-FIX: el máximo estimado NUNCA supera 99 (antes podía
      // mostrar 104 y la recomendación era sistemáticamente optimista).
      var estimatedPotentialMax =
          estimatedPotentialMin + (accuracyVariance ~/ 2);
      if (estimatedPotentialMax > 99) estimatedPotentialMax = 99;

      // Injury risk assessment
      final injuryRisk = _assessInjuryRisk(player, scoutSkill);

      // Market value estimate
      // SCOUT-VARIANCE-FIX: la varianza de valor era accuracyVariance*0.15
      // redondeado → 0-2%: estimaciones prácticamente exactas siempre. Se
      // usa un porcentaje real de incertidumbre ±(varianza del ojeador)%.
      final valueUncertaintyPct =
          _calculateAccuracyVariance(scoutSkill).clamp(3, 20).toDouble();
      final actualValue = player.marketValue;
      final estimatedValue = (actualValue *
              (1 +
                  (_random.nextDouble() - 0.5) * 2 * valueUncertaintyPct / 100))
          .toInt();

      // Personality hints (more vague if scout skill low)
      final personalityHints = _getPersonalityHints(playerId, scoutSkill);

      // Strengths and weaknesses
      final strengths = _identifyStrengths(player, scoutSkill);
      final weaknesses = _identifyWeaknesses(player, scoutSkill);

      // Overall recommendation
      final recommendation = _generateRecommendation(
        player: player,
        estimatedRating: estimatedRating,
        estimatedPotential: estimatedPotentialMax,
        scoutSkill: scoutSkill,
      );

      return ScoutReport(
        playerId: player.id,
        playerName: player.name,
        position: player.position,
        age: player.age,
        nationality: player.nationality ?? 'Unknown',
        currentTeam: player.teamId,
        estimatedRating: estimatedRating,
        actualRating:
            actualRating, // For testing - in real game, this would be hidden
        ratingAccuracy: accuracyVariance,
        estimatedPotentialMin: estimatedPotentialMin,
        estimatedPotentialMax: estimatedPotentialMax,
        actualPotential: actualPotential,
        estimatedMarketValue: estimatedValue,
        actualMarketValue: actualValue,
        injuryRisk: injuryRisk,
        personalityHints: personalityHints,
        strengths: strengths,
        weaknesses: weaknesses,
        recommendation: recommendation,
        scoutSkill: scoutSkill,
        reportDate: DateTime.now(),
      );
    } catch (e, st) {
      debugPrint('❌ Error generating scout report: $e');
      debugPrint(st.toString());
      rethrow;
    }
  }

  /// Scout a team (get overview of squad quality)
  Future<TeamScoutReport> scoutTeam({
    required String teamId,
    required int scoutSkill,
  }) async {
    try {
      final team = await _dataManager.teamRepository.getTeam(teamId);
      if (team == null) {
        throw Exception('Team not found');
      }

      final players = await _dataManager.playerRepository.getPlayersByTeam(
        teamId,
      );

      // Calculate average rating (with scout accuracy)
      final actualAvgRating = players.isEmpty
          ? 70
          : players.map((p) => p.rating).reduce((a, b) => a + b) ~/
                players.length;

      final accuracyVariance = _calculateAccuracyVariance(scoutSkill);
      final estimatedAvgRating = _applyVariance(
        actualAvgRating,
        accuracyVariance,
      );

      // Identify key players (top 3 by rating)
      final sortedPlayers = List<db.Player>.from(players)
        ..sort((a, b) => b.rating.compareTo(a.rating));
      final keyPlayers = sortedPlayers.take(3).map((p) => p.name).toList();

      // Squad depth analysis
      final squadDepth = _analyzeSquadDepth(players);

      // Team strengths
      final teamStrengths = _analyzeTeamStrengths(players, scoutSkill);

      return TeamScoutReport(
        teamId: team.id,
        teamName: team.name,
        estimatedAvgRating: estimatedAvgRating,
        actualAvgRating: actualAvgRating,
        squadSize: players.length,
        keyPlayers: keyPlayers,
        squadDepth: squadDepth,
        teamStrengths: teamStrengths,
        estimatedBudget: team.budgetMillions,
        reputation: team.reputation,
        scoutSkill: scoutSkill,
        reportDate: DateTime.now(),
      );
    } catch (e) {
      debugPrint('❌ Error generating team scout report: $e');
      rethrow;
    }
  }

  /// Scout a region (find promising youth players)
  Future<List<ScoutReport>> scoutRegion({
    required String region, // e.g., 'Spain', 'Brazil'
    required int scoutSkill,
    required int maxResults,
  }) async {
    try {
      // Get all players from region
      final allPlayers = await _dataManager.playerRepository.getAllPlayers(
        limit: 10000, // H1-FIX: el ojeo regional no veía jóvenes (top-100 truncado)
      );
      final regionalPlayers = allPlayers
          .where((p) => p.nationality?.toLowerCase() == region.toLowerCase())
          .toList();

      // Focus on young players with potential
      final youngProspects = regionalPlayers
          .where((p) => p.age <= 21 && (p.potential ?? 0) > p.rating)
          .toList();

      // Sort by potential
      youngProspects.sort(
        (a, b) => (b.potential ?? 0).compareTo(a.potential ?? 0),
      );

      // Generate reports for top prospects
      final reports = <ScoutReport>[];
      for (final player in youngProspects.take(maxResults)) {
        final report = await scoutPlayer(
          playerId: player.id,
          scoutSkill: scoutSkill,
        );
        reports.add(report);
      }

      return reports;
    } catch (e) {
      debugPrint('❌ Error scouting region: $e');
      return [];
    }
  }

  /// Calculate accuracy variance based on scout skill
  /// Low skill = ±10, High skill = ±3
  int _calculateAccuracyVariance(int scoutSkill) {
    if (scoutSkill >= 90) return 3;
    if (scoutSkill >= 80) return 4;
    if (scoutSkill >= 70) return 5;
    if (scoutSkill >= 60) return 6;
    if (scoutSkill >= 50) return 7;
    if (scoutSkill >= 40) return 8;
    if (scoutSkill >= 30) return 9;
    return 10;
  }

  /// Apply variance to a value
  int _applyVariance(int actual, int variance) {
    final change = _random.nextInt(variance * 2 + 1) - variance;
    return (actual + change).clamp(1, 99);
  }

  /// Assess injury risk
  String _assessInjuryRisk(db.Player player, int scoutSkill) {
    // Check if player is currently injured
    if (player.isInjured) {
      return 'High';
    }

    // If scout skill is low, might not detect injury risk accurately
    if (scoutSkill < 60 && _random.nextBool()) {
      return 'Unknown';
    }

    // Simulate injury risk based on age and stamina
    final age = player.age;
    final stamina = player.stamina ?? 70;

    if (age > 32 || stamina < 60) {
      return 'Medium';
    } else if (age < 25 && stamina > 80) {
      return 'Low';
    } else {
      return 'Normal';
    }
  }

  /// Get personality hints
  List<String> _getPersonalityHints(String playerId, int scoutSkill) {
    final hints = <String>[];

    // Better scouts get more personality info
    if (scoutSkill >= 70) {
      // In real implementation, load actual personality
      // For now, generate random hints
      final possibleHints = [
        'Ambitious player, seeks top clubs',
        'Loyal to current team',
        'Professional attitude',
        'Strong leader in dressing room',
        'Motivated by money',
        'Can be temperamental',
      ];

      final numHints = scoutSkill >= 90 ? 2 : 1;
      for (int i = 0; i < numHints && possibleHints.isNotEmpty; i++) {
        final hint = possibleHints[_random.nextInt(possibleHints.length)];
        hints.add(hint);
        possibleHints.remove(hint);
      }
    }

    return hints;
  }

  /// Identify player strengths
  List<String> _identifyStrengths(db.Player player, int scoutSkill) {
    final strengths = <String>[];

    // Technical attributes
    if ((player.pace ?? 0) >= 80) strengths.add('Exceptional pace');
    if ((player.shooting ?? 0) >= 80) strengths.add('Clinical finisher');
    if ((player.passing ?? 0) >= 80) strengths.add('Excellent passer');
    if ((player.dribbling ?? 0) >= 80) strengths.add('Great dribbler');
    if ((player.defending ?? 0) >= 80) strengths.add('Solid defender');
    if ((player.physical ?? 0) >= 80) strengths.add('Strong physically');

    // If scout skill low, might miss some strengths
    if (scoutSkill < 60 && strengths.length > 1) {
      strengths.removeAt(_random.nextInt(strengths.length));
    }

    return strengths.take(3).toList();
  }

  /// Identify player weaknesses
  List<String> _identifyWeaknesses(db.Player player, int scoutSkill) {
    final weaknesses = <String>[];

    // Technical attributes
    if ((player.pace ?? 70) < 60) weaknesses.add('Lacks pace');
    if ((player.shooting ?? 70) < 60) weaknesses.add('Poor finisher');
    if ((player.passing ?? 70) < 60) weaknesses.add('Weak passer');
    if ((player.defending ?? 70) < 60) weaknesses.add('Defensive liability');
    if ((player.physical ?? 70) < 60) weaknesses.add('Physically weak');

    // If scout skill low, might not detect all weaknesses
    if (scoutSkill < 50 && weaknesses.isNotEmpty) {
      return ['Limited information available'];
    }

    return weaknesses.take(3).toList();
  }

  /// Generate recommendation
  String _generateRecommendation({
    required db.Player player,
    required int estimatedRating,
    required int estimatedPotential,
    required int scoutSkill,
  }) {
    final age = player.age;
    final growth = estimatedPotential - estimatedRating;

    if (age <= 21 && growth >= 10) {
      return 'Excellent prospect - High potential for growth';
    } else if (age <= 25 && growth >= 5) {
      return 'Good investment - Room for development';
    } else if (estimatedRating >= 80) {
      return 'Established star - Immediate impact';
    } else if (age > 30 && estimatedRating >= 75) {
      return 'Experienced player - Short-term option';
    } else if (growth < 3 && age > 28) {
      return 'Limited potential - Consider carefully';
    } else {
      return 'Average player - Depends on need';
    }
  }

  /// Analyze squad depth
  Map<String, int> _analyzeSquadDepth(List<db.Player> players) {
    final depth = <String, int>{};

    for (final player in players) {
      final pos = player.position;
      depth[pos] = (depth[pos] ?? 0) + 1;
    }

    return depth;
  }

  /// Analyze team strengths
  List<String> _analyzeTeamStrengths(List<db.Player> players, int scoutSkill) {
    final strengths = <String>[];

    if (players.isEmpty) return strengths;

    // Calculate average attributes
    final avgPace =
        players.map((p) => p.pace ?? 70).reduce((a, b) => a + b) ~/
        players.length;
    final avgDefending =
        players.map((p) => p.defending ?? 70).reduce((a, b) => a + b) ~/
        players.length;
    final avgPassing =
        players.map((p) => p.passing ?? 70).reduce((a, b) => a + b) ~/
        players.length;

    if (avgPace >= 75) strengths.add('Fast team');
    if (avgDefending >= 75) strengths.add('Strong defense');
    if (avgPassing >= 75) strengths.add('Good possession');

    // Young squad
    final avgAge =
        players.map((p) => p.age).reduce((a, b) => a + b) ~/ players.length;
    if (avgAge < 26) strengths.add('Young squad');
    if (avgAge > 29) strengths.add('Experienced squad');

    return strengths;
  }
}

/// Scout report for a player
class ScoutReport {
  final String playerId;
  final String playerName;
  final String position;
  final int age;
  final String nationality;
  final String currentTeam;
  final int estimatedRating;
  final int actualRating;
  final int ratingAccuracy; // Variance (±)
  final int estimatedPotentialMin;
  final int estimatedPotentialMax;
  final int actualPotential;
  final int estimatedMarketValue;
  final int actualMarketValue;
  final String injuryRisk;
  final List<String> personalityHints;
  final List<String> strengths;
  final List<String> weaknesses;
  final String recommendation;
  final int scoutSkill;
  final DateTime reportDate;

  ScoutReport({
    required this.playerId,
    required this.playerName,
    required this.position,
    required this.age,
    required this.nationality,
    required this.currentTeam,
    required this.estimatedRating,
    required this.actualRating,
    required this.ratingAccuracy,
    required this.estimatedPotentialMin,
    required this.estimatedPotentialMax,
    required this.actualPotential,
    required this.estimatedMarketValue,
    required this.actualMarketValue,
    required this.injuryRisk,
    required this.personalityHints,
    required this.strengths,
    required this.weaknesses,
    required this.recommendation,
    required this.scoutSkill,
    required this.reportDate,
  });

  @override
  String toString() {
    return 'ScoutReport($playerName, Rating: $estimatedRating±$ratingAccuracy, '
        'Potential: $estimatedPotentialMin-$estimatedPotentialMax)';
  }
}

/// Scout report for a team
class TeamScoutReport {
  final String teamId;
  final String teamName;
  final int estimatedAvgRating;
  final int actualAvgRating;
  final int squadSize;
  final List<String> keyPlayers;
  final Map<String, int> squadDepth;
  final List<String> teamStrengths;
  final int estimatedBudget;
  final int reputation;
  final int scoutSkill;
  final DateTime reportDate;

  TeamScoutReport({
    required this.teamId,
    required this.teamName,
    required this.estimatedAvgRating,
    required this.actualAvgRating,
    required this.squadSize,
    required this.keyPlayers,
    required this.squadDepth,
    required this.teamStrengths,
    required this.estimatedBudget,
    required this.reputation,
    required this.scoutSkill,
    required this.reportDate,
  });

  @override
  String toString() {
    return 'TeamScoutReport($teamName, Avg Rating: $estimatedAvgRating, Squad: $squadSize)';
  }
}
