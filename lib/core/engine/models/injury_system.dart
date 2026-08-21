/// Types of injuries that can occur during a match
enum InjuryType {
  minor, // 1-5 matches recovery
  medium, // 6-20 matches recovery (1-5 weeks)
  severe, // 1-6 months recovery (4-26 weeks)
}

/// Represents an injury sustained during a match
class MatchInjury {
  final String playerId;
  final String playerName;
  final int minute;
  final InjuryType type;
  final int recoveryMatches;
  final String description;

  MatchInjury({
    required this.playerId,
    required this.playerName,
    required this.minute,
    required this.type,
    required this.recoveryMatches,
    required this.description,
  });

  /// Converts injury type to weeks duration
  int get recoveryWeeks {
    return ((recoveryMatches / 2.5).ceil()); // Approx 2.5 matches per week
  }

  String get typeDisplayName {
    switch (type) {
      case InjuryType.minor:
        return 'Lesión Leve';
      case InjuryType.medium:
        return 'Lesión Moderada';
      case InjuryType.severe:
        return 'Lesión Grave';
    }
  }

  @override
  String toString() =>
      'MatchInjury($playerName, $typeDisplayName at min $minute, recovery: $recoveryMatches matches)';
}

/// Injury calculator for matches
/// Calculates injury probability and duration based on player stats and match intensity
class InjuryCalculator {
  final double baseInjuryProbability;

  InjuryCalculator({this.baseInjuryProbability = 0.02}); // 2% base per match

  /// Calculates injury probability for a player during a match
  /// Factors:
  /// - Player stamina (lower = higher risk)
  /// - Player age (very young or old = higher risk)
  /// - Match intensity (from tactics)
  /// - Cumulative fatigue in season
  double calculateInjuryProbability({
    required int playerStamina, // 1-100
    required int playerAge, // Years
    required double tacticIntensity, // 0-1 (from match intensity)
    int cumulativeFatigue = 0, // 0-100, minutes played
    bool previousInjury = false, // Recently returned?
  }) {
    double probability = baseInjuryProbability;

    // Stamina factor: lower stamina = higher injury risk
    final staminaFactor = (100 - playerStamina) / 100.0;
    probability += staminaFactor * 0.03; // Up to 3% additional risk

    // Age factor: young (16-22) and old (35+) have higher risks
    final ageFactor = _calculateAgeFactor(playerAge);
    probability += ageFactor * 0.02; // Up to 2% additional risk

    // Tactical intensity: pressing and aggressive play increase risk
    probability += tacticIntensity * 0.015; // Up to 1.5% additional risk

    // Cumulative fatigue: playing too much increases injury risk
    final fatigueFactor = cumulativeFatigue / 10000.0; // ~10 matches worth
    probability += fatigueFactor * 0.02; // Up to 2% additional risk

    // Previous injury penalty: recently injured players at higher risk
    if (previousInjury) {
      probability *= 1.5; // 50% higher risk if recently injured
    }

    return probability.clamp(0.001, 0.15); // 0.1% to 15% per match
  }

  /// Calculates injury duration based on type and player characteristics
  int calculateInjuryDuration({
    required InjuryType type,
    required int playerStamina,
    required int playerAge,
  }) {
    final baseMatches = _getBaseRecoveryMatches(type);
    final ageModifier = _calculateAgeModifier(playerAge);
    final staminaModifier = (100 - playerStamina) / 100.0 * 0.3 + 0.7;

    final totalMatches = (baseMatches * ageModifier * staminaModifier).round();
    return totalMatches.clamp(1, 150);
  }

  /// Determines injury type based on probability
  InjuryType? determineInjuryType(double random) {
    // Distribution: 60% minor, 30% medium, 10% severe
    if (random < 0.6) return InjuryType.minor;
    if (random < 0.9) return InjuryType.medium;
    return InjuryType.severe;
  }

  /// Gets base recovery matches for injury type
  int _getBaseRecoveryMatches(InjuryType type) {
    switch (type) {
      case InjuryType.minor:
        return 3; // 1-5 matches
      case InjuryType.medium:
        return 13; // 6-20 matches
      case InjuryType.severe:
        return 65; // ~26 weeks / 2.5 matches per week
    }
  }

  /// Calculate age factor (young and old players = more risk)
  double _calculateAgeFactor(int age) {
    if (age < 19) {
      // Young players: higher injury risk
      return (19 - age) / 10.0 * 0.5; // Up to 0.5
    } else if (age > 34) {
      // Old players: higher injury risk
      return (age - 34) / 10.0 * 0.5; // Up to 0.5
    }
    // Prime age (19-34): minimal risk
    return 0.0;
  }

  /// Calculate age modifier for recovery time
  double _calculateAgeModifier(int age) {
    if (age < 20) {
      // Young players recover faster
      return 0.7;
    } else if (age > 32) {
      // Old players recover slower
      return 1.3;
    }
    // Prime age: standard recovery
    return 1.0;
  }

  /// Get injury probability description for UI
  String getInjuryRiskDescription(double probability) {
    if (probability < 0.01) return 'Muy Bajo';
    if (probability < 0.03) return 'Bajo';
    if (probability < 0.06) return 'Moderado';
    if (probability < 0.10) return 'Alto';
    return 'Muy Alto';
  }
}
