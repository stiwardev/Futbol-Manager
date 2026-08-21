import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/models/player_personality.dart';

void main() {
  group('PlayerPersonality Tests', () {
    test('Generate random personality creates valid traits', () {
      final personality = PlayerPersonality.generateRandom('player_1');

      expect(personality.playerId, equals('player_1'));
      expect(personality.traits.length, greaterThanOrEqualTo(1));
      expect(personality.traits.length, lessThanOrEqualTo(3));
      expect(personality.ambitionLevel, greaterThanOrEqualTo(0));
      expect(personality.ambitionLevel, lessThanOrEqualTo(100));
      expect(personality.loyaltyLevel, greaterThanOrEqualTo(0));
      expect(personality.loyaltyLevel, lessThanOrEqualTo(100));
    });

    test('Default personality has neutral values', () {
      final personality = PlayerPersonality.defaultPersonality('player_1');

      expect(personality.ambitionLevel, equals(50));
      expect(personality.loyaltyLevel, equals(50));
      expect(personality.professionalismLevel, equals(50));
      expect(personality.temperamentLevel, equals(50));
      expect(personality.traits, isEmpty);
    });

    test('JSON serialization works correctly', () {
      final original = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.ambitious, PersonalityTrait.professional],
        ambitionLevel: 75,
        loyaltyLevel: 60,
        professionalismLevel: 80,
        temperamentLevel: 40,
      );

      final json = original.toJson();
      final restored = PlayerPersonality.fromJson(json);

      expect(restored.playerId, equals(original.playerId));
      expect(restored.traits.length, equals(original.traits.length));
      expect(restored.ambitionLevel, equals(original.ambitionLevel));
      expect(restored.loyaltyLevel, equals(original.loyaltyLevel));
    });

    test('Ambitious player prefers strong teams', () {
      final personality = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.ambitious],
        ambitionLevel: 80,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 50,
      );

      final modifier = personality.getTransferAcceptanceModifier(
        offeringSalary: 50000,
        currentSalary: 40000,
        offeringTeamReputation: 85,
        currentTeamReputation: 60,
      );

      expect(modifier, greaterThan(0)); // Should be positive
    });

    test('Loyal player prefers staying', () {
      final personality = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.loyal],
        ambitionLevel: 50,
        loyaltyLevel: 90,
        professionalismLevel: 50,
        temperamentLevel: 50,
      );

      final modifier = personality.getTransferAcceptanceModifier(
        offeringSalary: 60000,
        currentSalary: 40000,
        offeringTeamReputation: 75,
        currentTeamReputation: 70,
      );

      expect(modifier, equals(-20)); // Strong preference to stay
    });

    test('Mercenary player follows money', () {
      final personality = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.mercenary],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 50,
      );

      final modifier = personality.getTransferAcceptanceModifier(
        offeringSalary: 100000,
        currentSalary: 50000,
        offeringTeamReputation: 65,
        currentTeamReputation: 75,
      );

      expect(modifier, greaterThan(10)); // Big salary increase = positive
    });

    test('Leader + Professional = positive chemistry', () {
      final leader = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.leader],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 50,
      );

      final professional = PlayerPersonality(
        playerId: 'player_2',
        traits: [PersonalityTrait.professional],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 50,
      );

      final chemistry = leader.getChemistryModifier(professional);
      expect(chemistry, greaterThan(0));
    });

    test('Temperamental + Temperamental = negative chemistry', () {
      final temp1 = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.temperamental],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 80,
      );

      final temp2 = PlayerPersonality(
        playerId: 'player_2',
        traits: [PersonalityTrait.temperamental],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 85,
      );

      final chemistry = temp1.getChemistryModifier(temp2);
      expect(chemistry, lessThan(0));
    });

    test('Professional player has stable morale changes', () {
      final personality = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.professional],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 90,
        temperamentLevel: 50,
      );

      final modifier = personality.getMoraleChangeModifier(true, false, false);

      expect(modifier, lessThan(1.0)); // More stable = less extreme
    });

    test('Temperamental player has extreme morale changes', () {
      final personality = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.temperamental],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 85,
      );

      final modifier = personality.getMoraleChangeModifier(true, false, false);

      expect(modifier, greaterThan(1.0)); // More extreme reactions
    });

    test('Lazy player gets penalty to performance', () {
      final personality = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.lazy],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 50,
      );

      final perfModifier = personality.getPerformanceModifier(70);
      expect(perfModifier, lessThan(0)); // Negative performance impact
    });

    test('Leader gets performance boost', () {
      final personality = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.leader],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 50,
      );

      final perfModifier = personality.getPerformanceModifier(70);
      expect(perfModifier, greaterThan(0)); // Positive performance impact
    });

    test('Multiple traits combine effects', () {
      final personality = PlayerPersonality(
        playerId: 'player_1',
        traits: [
          PersonalityTrait.ambitious,
          PersonalityTrait.professional,
          PersonalityTrait.leader,
        ],
        ambitionLevel: 80,
        loyaltyLevel: 50,
        professionalismLevel: 85,
        temperamentLevel: 50,
      );

      expect(personality.traits.length, equals(3));
      expect(personality.hasTrait(PersonalityTrait.ambitious), isTrue);
      expect(personality.hasTrait(PersonalityTrait.professional), isTrue);
      expect(personality.hasTrait(PersonalityTrait.leader), isTrue);
      expect(personality.hasTrait(PersonalityTrait.lazy), isFalse);
    });

    test('Performance modifier stays within bounds', () {
      final personality = PlayerPersonality(
        playerId: 'player_1',
        traits: [
          PersonalityTrait.leader,
          PersonalityTrait.professional,
          PersonalityTrait.temperamental,
        ],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 50,
      );

      final lowMorale = personality.getPerformanceModifier(20);
      final highMorale = personality.getPerformanceModifier(90);

      expect(lowMorale, greaterThanOrEqualTo(-0.05));
      expect(lowMorale, lessThanOrEqualTo(0.05));
      expect(highMorale, greaterThanOrEqualTo(-0.05));
      expect(highMorale, lessThanOrEqualTo(0.05));
    });

    test('Transfer acceptance modifier stays within bounds', () {
      final personality = PersonalityTrait.values.fold(
        PlayerPersonality.defaultPersonality('player_1'),
        (p, trait) => PlayerPersonality(
          playerId: p.playerId,
          traits: [...p.traits, trait],
          ambitionLevel: p.ambitionLevel,
          loyaltyLevel: p.loyaltyLevel,
          professionalismLevel: p.professionalismLevel,
          temperamentLevel: p.temperamentLevel,
        ),
      );

      final modifier = personality.getTransferAcceptanceModifier(
        offeringSalary: 100000,
        currentSalary: 30000,
        offeringTeamReputation: 95,
        currentTeamReputation: 45,
      );

      expect(modifier, greaterThanOrEqualTo(-20));
      expect(modifier, lessThanOrEqualTo(20));
    });

    test('Description generated correctly', () {
      final personality = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.ambitious, PersonalityTrait.leader],
        ambitionLevel: 80,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 50,
      );

      final description = personality.getDescription();
      expect(description, contains('Ambitious'));
      expect(description, contains('Leader'));
    });

    test('Chemistry modifier bounds', () {
      final p1 = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.leader, PersonalityTrait.professional],
        ambitionLevel: 80,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 50,
      );

      final p2 = PlayerPersonality(
        playerId: 'player_2',
        traits: [PersonalityTrait.lazy, PersonalityTrait.temperamental],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 50,
        temperamentLevel: 80,
      );

      final chemistry = p1.getChemistryModifier(p2);
      expect(chemistry, greaterThanOrEqualTo(-5));
      expect(chemistry, lessThanOrEqualTo(5));
    });
  });
}
