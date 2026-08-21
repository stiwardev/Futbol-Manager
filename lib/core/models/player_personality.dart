import 'dart:convert';
import 'dart:math';

/// Player personality traits system
///
/// Each player has 1-3 personality traits that affect:
/// - Transfer decisions
/// - Team chemistry
/// - Morale changes
/// - Performance in matches
enum PersonalityTrait {
  ambitious, // Prefers strong teams, motivated by success
  loyal, // Prefers staying at current club, hard to unsettle
  professional, // Consistent performance, reliable
  lazy, // Slightly reduces training effectiveness
  leader, // Boosts team morale, positive influence
  mercenary, // Prefers highest salary, money-motivated
  injuryProne, // Higher injury risk (handled elsewhere)
  temperamental, // Volatile morale, can be brilliant or poor
}

/// Player personality data model
class PlayerPersonality {
  final String playerId;
  final List<PersonalityTrait> traits;
  final int ambitionLevel; // 0-100
  final int loyaltyLevel; // 0-100
  final int professionalismLevel; // 0-100
  final int temperamentLevel; // 0-100

  PlayerPersonality({
    required this.playerId,
    required this.traits,
    required this.ambitionLevel,
    required this.loyaltyLevel,
    required this.professionalismLevel,
    required this.temperamentLevel,
  });

  /// Create from JSON string (for database storage)
  factory PlayerPersonality.fromJson(String jsonStr) {
    try {
      final map = json.decode(jsonStr) as Map<String, dynamic>;
      return PlayerPersonality(
        playerId: map['playerId'] as String,
        traits: (map['traits'] as List<dynamic>)
            .map(
              (t) => PersonalityTrait.values.firstWhere(
                (e) => e.name == t.toString(),
                orElse: () => PersonalityTrait.professional,
              ),
            )
            .toList(),
        ambitionLevel: map['ambitionLevel'] as int,
        loyaltyLevel: map['loyaltyLevel'] as int,
        professionalismLevel: map['professionalismLevel'] as int,
        temperamentLevel: map['temperamentLevel'] as int,
      );
    } catch (e) {
      // Return default if parsing fails
      return PlayerPersonality.defaultPersonality('unknown');
    }
  }

  /// Convert to JSON string (for database storage)
  String toJson() {
    return json.encode({
      'playerId': playerId,
      'traits': traits.map((t) => t.name).toList(),
      'ambitionLevel': ambitionLevel,
      'loyaltyLevel': loyaltyLevel,
      'professionalismLevel': professionalismLevel,
      'temperamentLevel': temperamentLevel,
    });
  }

  /// Create default personality
  factory PlayerPersonality.defaultPersonality(String playerId) {
    return PlayerPersonality(
      playerId: playerId,
      traits: [],
      ambitionLevel: 50,
      loyaltyLevel: 50,
      professionalismLevel: 50,
      temperamentLevel: 50,
    );
  }

  /// Generate random personality for new player
  factory PlayerPersonality.generateRandom(String playerId, {Random? random}) {
    final rng = random ?? Random();

    // Generate 1-3 traits
    final numTraits = 1 + rng.nextInt(3); // 1, 2, or 3
    final availableTraits = List<PersonalityTrait>.from(
      PersonalityTrait.values,
    );
    final selectedTraits = <PersonalityTrait>[];

    for (int i = 0; i < numTraits; i++) {
      if (availableTraits.isEmpty) break;
      final trait = availableTraits[rng.nextInt(availableTraits.length)];
      selectedTraits.add(trait);
      availableTraits.remove(trait);
    }

    // Generate levels (0-100) with normal distribution
    int generateLevel() {
      final base = 50;
      final variance = 25;
      return (base + (rng.nextDouble() - 0.5) * 2 * variance)
          .clamp(0, 100)
          .toInt();
    }

    return PlayerPersonality(
      playerId: playerId,
      traits: selectedTraits,
      ambitionLevel: generateLevel(),
      loyaltyLevel: generateLevel(),
      professionalismLevel: generateLevel(),
      temperamentLevel: generateLevel(),
    );
  }

  /// Check if player has a specific trait
  bool hasTrait(PersonalityTrait trait) => traits.contains(trait);

  /// Get transfer preference modifier (-20 to +20)
  /// Positive = more likely to accept, Negative = less likely
  int getTransferAcceptanceModifier({
    required int offeringSalary,
    required int currentSalary,
    required int offeringTeamReputation,
    required int currentTeamReputation,
  }) {
    int modifier = 0;

    // Ambitious players prefer better teams
    if (hasTrait(PersonalityTrait.ambitious)) {
      if (offeringTeamReputation > currentTeamReputation + 10) {
        modifier += 15;
      } else if (offeringTeamReputation < currentTeamReputation - 10) {
        modifier -= 15;
      }
    }

    // Loyal players prefer staying
    if (hasTrait(PersonalityTrait.loyal)) {
      modifier -= 20; // Strong preference to stay
    }

    // Mercenary players follow the money
    if (hasTrait(PersonalityTrait.mercenary)) {
      final salaryIncrease =
          ((offeringSalary - currentSalary) / currentSalary * 100).toInt();
      if (salaryIncrease > 50) {
        modifier += 20;
      } else if (salaryIncrease > 20) {
        modifier += 10;
      }
    }

    // Professional players consider career progression
    if (hasTrait(PersonalityTrait.professional)) {
      if (offeringTeamReputation > currentTeamReputation) {
        modifier += 5;
      }
    }

    return modifier.clamp(-20, 20);
  }

  /// Get team chemistry modifier with another player (-5 to +5)
  int getChemistryModifier(PlayerPersonality otherPlayer) {
    int chemistry = 0;

    // Leader + Professional = positive
    if (hasTrait(PersonalityTrait.leader) &&
        otherPlayer.hasTrait(PersonalityTrait.professional)) {
      chemistry += 3;
    }

    // Leader + Lazy = negative
    if (hasTrait(PersonalityTrait.leader) &&
        otherPlayer.hasTrait(PersonalityTrait.lazy)) {
      chemistry -= 2;
    }

    // Temperamental + Temperamental = negative
    if (hasTrait(PersonalityTrait.temperamental) &&
        otherPlayer.hasTrait(PersonalityTrait.temperamental)) {
      chemistry -= 3;
    }

    // Professional + Professional = positive
    if (hasTrait(PersonalityTrait.professional) &&
        otherPlayer.hasTrait(PersonalityTrait.professional)) {
      chemistry += 2;
    }

    // Ambitious + Ambitious = competitive (slightly negative)
    if (hasTrait(PersonalityTrait.ambitious) &&
        otherPlayer.hasTrait(PersonalityTrait.ambitious)) {
      chemistry -= 1;
    }

    return chemistry.clamp(-5, 5);
  }

  /// Get morale change modifier for match result
  double getMoraleChangeModifier(bool won, bool draw, bool benched) {
    double modifier = 1.0;

    // Ambitious players more affected by results
    if (hasTrait(PersonalityTrait.ambitious)) {
      if (won) modifier *= 1.2;
      if (!won && !draw) modifier *= 1.3; // Losses affect more
    }

    // Professional players more stable
    if (hasTrait(PersonalityTrait.professional)) {
      modifier *= 0.8; // Less extreme reactions
    }

    // Temperamental players have extreme reactions
    if (hasTrait(PersonalityTrait.temperamental)) {
      modifier *= 1.5;
    }

    // Lazy players less affected by being benched
    if (hasTrait(PersonalityTrait.lazy) && benched) {
      modifier *= 0.5;
    }

    return modifier;
  }

  /// Get performance modifier based on morale and traits
  /// Returns percentage (-5% to +5%)
  double getPerformanceModifier(int currentMorale) {
    double modifier = 0.0;

    // Professional players more consistent
    if (hasTrait(PersonalityTrait.professional)) {
      modifier += 0.01; // +1% baseline
    }

    // Leaders perform better under pressure
    if (hasTrait(PersonalityTrait.leader)) {
      modifier += 0.01;
    }

    // Lazy players slight penalty
    if (hasTrait(PersonalityTrait.lazy)) {
      modifier -= 0.02; // -2%
    }

    // Temperamental players vary with morale
    if (hasTrait(PersonalityTrait.temperamental)) {
      if (currentMorale > 80) {
        modifier += 0.03; // +3% when happy
      } else if (currentMorale < 40) {
        modifier -= 0.03; // -3% when unhappy
      }
    }

    return modifier.clamp(-0.05, 0.05);
  }

  /// Get description of personality for UI
  String getDescription() {
    if (traits.isEmpty) {
      return 'Balanced personality';
    }
    return traits.map((t) => _traitToDescription(t)).join(', ');
  }

  String _traitToDescription(PersonalityTrait trait) {
    switch (trait) {
      case PersonalityTrait.ambitious:
        return 'Ambitious';
      case PersonalityTrait.loyal:
        return 'Loyal';
      case PersonalityTrait.professional:
        return 'Professional';
      case PersonalityTrait.lazy:
        return 'Relaxed';
      case PersonalityTrait.leader:
        return 'Leader';
      case PersonalityTrait.mercenary:
        return 'Money-driven';
      case PersonalityTrait.injuryProne:
        return 'Fragile';
      case PersonalityTrait.temperamental:
        return 'Temperamental';
    }
  }

  @override
  String toString() {
    return 'PlayerPersonality(traits: $traits, ambition: $ambitionLevel, '
        'loyalty: $loyaltyLevel, professionalism: $professionalismLevel, '
        'temperament: $temperamentLevel)';
  }
}
