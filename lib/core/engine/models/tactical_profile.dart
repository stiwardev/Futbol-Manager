/// Represents a team's tactical profile for a match
/// Extends basic tactic information with detailed modifiers
class TacticalProfile {
  // Basic formation and style
  final String formation;
  final TacticalStyle playStyle;
  final int pressingLevel; // 1-10 (1=low, 10=high pressure)
  final int possessionStyle; // 1-10 (1=direct/long balls, 10=tiki-taka)

  // Derived from play style and other factors
  late final double attackModifier;
  late final double defenseModifier;
  late final double midfieldModifier;
  late final double possessionModifier;
  late final double pressureModifier;

  TacticalProfile({
    required this.formation,
    required this.playStyle,
    required this.pressingLevel,
    required this.possessionStyle,
  }) {
    _calculateModifiers();
  }

  void _calculateModifiers() {
    // Attack modifier: 0.7 to 1.3
    attackModifier = _calculateAttackModifier();

    // Defense modifier: 0.7 to 1.3
    defenseModifier = _calculateDefenseModifier();

    // Midfield modifier: 0.7 to 1.3
    midfieldModifier = _calculateMidfieldModifier();

    // Possession modifier: 0.3 to 1.5 (affects attack success)
    possessionModifier = (possessionStyle / 10.0 * 1.2) + 0.3;

    // Pressure modifier: affects defensive ability
    pressureModifier = (pressingLevel / 10.0) + 0.5;
  }

  double _calculateAttackModifier() {
    double modifier = 1.0;

    // Play style affects attack
    if (playStyle == TacticalStyle.attacking) {
      modifier += 0.25;
    } else if (playStyle == TacticalStyle.defensive) {
      modifier -= 0.15;
    }

    // Formation affects attack
    modifier += _getFormationAttackBonus(formation);

    // Possession style helps attack (more possession = better control)
    modifier += (possessionStyle / 100.0) * 0.1;

    return modifier.clamp(0.7, 1.5);
  }

  double _calculateDefenseModifier() {
    double modifier = 1.0;

    // Play style affects defense
    if (playStyle == TacticalStyle.defensive) {
      modifier += 0.25;
    } else if (playStyle == TacticalStyle.attacking) {
      modifier -= 0.15;
    }

    // Formation affects defense
    modifier += _getFormationDefenseBonus(formation);

    // Pressing level helps defense
    modifier += (pressingLevel / 100.0) * 0.15;

    return modifier.clamp(0.7, 1.5);
  }

  double _calculateMidfieldModifier() {
    double modifier = 1.0;

    // Balanced play style boosts midfield
    if (playStyle == TacticalStyle.balanced) {
      modifier += 0.2;
    }

    // Formation affects midfield
    modifier += _getFormationMidfieldBonus(formation);

    // Possession style heavily influences midfield
    modifier += (possessionStyle / 100.0) * 0.2;

    return modifier.clamp(0.7, 1.5);
  }

  /// Gets attack bonus for formation
  double _getFormationAttackBonus(String f) {
    final offensiveFormations = {
      '4-3-3': 0.15,
      '4-3-3 Ofensivo': 0.20,
      '3-4-3': 0.18,
      '3-4-3 Ofensivo': 0.22,
      '4-2-3-1 Ofensivo': 0.15,
      '4-4-2 Ofensivo': 0.10,
      '3-5-2 Ofensivo': 0.18,
    };
    return offensiveFormations[f] ?? 0.0;
  }

  /// Gets defense bonus for formation
  double _getFormationDefenseBonus(String f) {
    final defensiveFormations = {
      '5-4-1': 0.20,
      '4-3-3 Defensivo': 0.12,
      '4-2-3-1 Defensivo': 0.10,
      '4-4-2 Defensivo': 0.08,
      '3-5-2 Defensivo': 0.12,
      '3-4-3 Defensivo': 0.10,
      '5-3-2': 0.18,
    };
    return defensiveFormations[f] ?? 0.0;
  }

  /// Gets midfield bonus for formation
  double _getFormationMidfieldBonus(String f) {
    final midFieldFormations = {
      '4-4-2': 0.10,
      '4-2-3-1': 0.15,
      '3-5-2': 0.18,
      '4-1-4-1': 0.12,
    };
    return midFieldFormations[f] ?? 0.05;
  }

  /// Calculates the probability of scoring based on tactics
  /// Used alongside team strength
  double getScoreProbabilityBoost() {
    if (playStyle == TacticalStyle.attacking) {
      // Attacking teams are more likely to score but also concede
      return 1.2 + (possessionStyle / 100.0) * 0.2;
    } else if (playStyle == TacticalStyle.defensive) {
      // Defensive teams score less
      return 0.8;
    }
    // Balanced
    return 1.0;
  }

  /// Calculates the probability of conceding based on tactics
  double getConcedeProbabilityBoost() {
    if (playStyle == TacticalStyle.attacking) {
      // Attacking teams concede more
      return 1.2;
    } else if (playStyle == TacticalStyle.defensive) {
      // Defensive teams concede less
      return 0.7 + ((10 - pressingLevel) / 100.0) * 0.2;
    }
    // Balanced
    return 1.0;
  }

  /// Gets injury risk multiplier based on tactics
  /// High pressing + attacking = higher injury risk
  double getInjuryRiskMultiplier() {
    double risk =
        1.0 + (pressingLevel / 100.0) * 0.3; // Pressing increases risk
    if (playStyle == TacticalStyle.attacking) {
      risk += 0.15; // Attacking style increases risk
    }
    return risk.clamp(0.9, 1.6);
  }

  @override
  String toString() =>
      'TacticalProfile($formation, $playStyle, pressing:$pressingLevel, possession:$possessionStyle)';
}

enum TacticalStyle { defensive, balanced, attacking }

extension TacticalStyleExt on TacticalStyle {
  String get displayName {
    switch (this) {
      case TacticalStyle.defensive:
        return 'Defensiva';
      case TacticalStyle.balanced:
        return 'Equilibrada';
      case TacticalStyle.attacking:
        return 'Ofensiva';
    }
  }

  /// Maps from tactics mentalidad field
  static TacticalStyle fromMentalidad(String mentalidad) {
    switch (mentalidad.toLowerCase()) {
      case 'defensiva':
        return TacticalStyle.defensive;
      case 'atacante':
      case 'ofensiva':
        return TacticalStyle.attacking;
      default:
        return TacticalStyle.balanced;
    }
  }
}
