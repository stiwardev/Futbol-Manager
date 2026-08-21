import 'package:futbol_manager/data/local/database.dart';
import 'tactical_profile.dart';

/// Extension for creating TacticalProfile from database Tactic
extension TacticToProfile on Tactic {
  TacticalProfile toTacticalProfile() {
    return TacticalProfile(
      formation: formation,
      playStyle: TacticalStyleExt.fromMentalidad(mentalidad),
      pressingLevel: (presion * 10).toInt().clamp(1, 10),
      possessionStyle: (amplitud * 10).toInt().clamp(1, 10),
    );
  }
}

/// Helper class for creating and managing tactical profiles
class TacticalModifierHelper {
  /// Creates a balanced default tactical profile
  static TacticalProfile createDefault() {
    return TacticalProfile(
      formation: '4-3-3',
      playStyle: TacticalStyle.balanced,
      pressingLevel: 5,
      possessionStyle: 5,
    );
  }

  /// Gets the combined attack modifier from all sources
  static double calculateCombinedAttackModifier({
    required TacticalProfile homeTeamTactic,
    required TacticalProfile awayTeamTactic,
    required bool isHomeTeam,
  }) {
    final tactics = isHomeTeam ? homeTeamTactic : awayTeamTactic;

    // Base from formation and play style
    double modifier = tactics.attackModifier;

    // Adjustment based on opponent's defensive posture
    final opponentDefense = isHomeTeam
        ? awayTeamTactic.defenseModifier
        : homeTeamTactic.defenseModifier;

    // If opponent is defensive, attacker gets slight boost
    if (opponentDefense < 0.95) {
      modifier *= 1.05;
    }

    return modifier;
  }

  /// Gets the combined defense modifier from all sources
  static double calculateCombinedDefenseModifier({
    required TacticalProfile homeTeamTactic,
    required TacticalProfile awayTeamTactic,
    required bool isHomeTeam,
  }) {
    final tactics = isHomeTeam ? homeTeamTactic : awayTeamTactic;

    // Base from formation and pressing
    double modifier = tactics.defenseModifier;

    // Adjustment based on opponent's offensive posture
    final opponentAttack = isHomeTeam
        ? awayTeamTactic.attackModifier
        : homeTeamTactic.attackModifier;

    // If opponent is attacking, defender gets slight boost
    if (opponentAttack > 1.05) {
      modifier *= 1.05;
    }

    return modifier;
  }

  /// Gets possession modifier based on tactics
  static double calculatePossessionInfluence({
    required TacticalProfile homeTeamTactic,
    required TacticalProfile awayTeamTactic,
  }) {
    // Higher possession style = more attacking opportunities
    final homePossessionEffect = homeTeamTactic.possessionModifier;
    final awayPossessionEffect = awayTeamTactic.possessionModifier;

    return homePossessionEffect / (homePossessionEffect + awayPossessionEffect);
  }

  /// Gets match intensity from tactics (affects injury risk)
  static double calculateMatchIntensity({
    required TacticalProfile homeTeamTactic,
    required TacticalProfile awayTeamTactic,
  }) {
    // Combine pressing levels to get overall intensity
    final homeIntensity = homeTeamTactic.pressingLevel / 10.0;
    final awayIntensity = awayTeamTactic.pressingLevel / 10.0;

    // Average intensity
    final baseIntensity = (homeIntensity + awayIntensity) / 2.0;

    // Added risk if both teams are attacking
    final bothAttacking =
        homeTeamTactic.playStyle == TacticalStyle.attacking &&
        awayTeamTactic.playStyle == TacticalStyle.attacking;

    return bothAttacking ? baseIntensity * 1.2 : baseIntensity;
  }

  /// Gets the tactical advantage/disadvantage
  /// Positive = home advantage, Negative = away advantage
  static double calculateTacticalAdvantage({
    required TacticalProfile homeTeamTactic,
    required TacticalProfile awayTeamTactic,
  }) {
    double advantage = 0.0;

    // Formation match-up advantages
    // (This is simplified; real match-ups are complex)
    if (homeTeamTactic.formation.contains('5') &&
        !awayTeamTactic.formation.contains('5')) {
      // 5-back vs attack = defensive advantage
      advantage += 0.02;
    }

    // Play style match-ups
    if (homeTeamTactic.playStyle == TacticalStyle.defensive &&
        awayTeamTactic.playStyle == TacticalStyle.attacking) {
      // Defensive vs attacking = defender advantage
      advantage += 0.03;
    } else if (homeTeamTactic.playStyle == TacticalStyle.attacking &&
        awayTeamTactic.playStyle == TacticalStyle.defensive) {
      // Attacking vs defensive = attacker advantage
      advantage += 0.02;
    }

    return advantage;
  }
}
