import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/engine/models/tactical_profile.dart';
import 'package:futbol_manager/core/engine/models/injury_system.dart';
import 'package:futbol_manager/core/engine/models/match_event_generator.dart';
import 'package:futbol_manager/core/engine/models/match_event.dart';

void main() {
  group('🎯 Match Engine Improvements Tests', () {
    // ═══════════════════════════════════════════════════════════════════════
    // TACTICAL PROFILE TESTS
    // ═══════════════════════════════════════════════════════════════════════

    group('📋 Tactical Profile', () {
      test('CRÍTICO: Debe crear perfil táctico básico', () {
        final profile = TacticalProfile(
          formation: '4-3-3',
          playStyle: TacticalStyle.balanced,
          pressingLevel: 5,
          possessionStyle: 5,
        );

        expect(profile.formation, equals('4-3-3'));
        expect(profile.playStyle, equals(TacticalStyle.balanced));
        expect(profile.attackModifier, isNotNull);
        expect(profile.defenseModifier, isNotNull);

        print('✅ Perfil táctico creado: ${profile.toString()}');
      });

      test('CRÍTICO: Defensiva debe mejorar defensa', () {
        final defensive = TacticalProfile(
          formation: '5-4-1',
          playStyle: TacticalStyle.defensive,
          pressingLevel: 3,
          possessionStyle: 3,
        );

        final attacking = TacticalProfile(
          formation: '4-3-3 Ofensivo',
          playStyle: TacticalStyle.attacking,
          pressingLevel: 8,
          possessionStyle: 7,
        );

        expect(defensive.defenseModifier, greaterThan(1.0));
        expect(attacking.attackModifier, greaterThan(1.0));

        print(
          '✅ Defensive modifier: ${defensive.defenseModifier.toStringAsFixed(2)}',
        );
        print(
          '✅ Attacking modifier: ${attacking.attackModifier.toStringAsFixed(2)}',
        );
      });

      test('VALIDACIÓN: Modificadores deben estar en rango válido', () {
        for (int i = 1; i <= 10; i++) {
          for (int j = 1; j <= 10; j++) {
            final profile = TacticalProfile(
              formation: '4-3-3',
              playStyle: TacticalStyle.balanced,
              pressingLevel: i,
              possessionStyle: j,
            );

            expect(
              profile.attackModifier,
              inInclusiveRange(0.7, 1.5),
              reason: 'Attack modifier out of range',
            );
            expect(
              profile.defenseModifier,
              inInclusiveRange(0.7, 1.5),
              reason: 'Defense modifier out of range',
            );
          }
        }

        print('✅ Todos los modificadores dentro de rango válido (0.7-1.5)');
      });

      test('LÓGICA: Estilo agresivo debe aumentar riesgo de lesión', () {
        final aggressive = TacticalProfile(
          formation: '4-3-3 Ofensivo',
          playStyle: TacticalStyle.attacking,
          pressingLevel: 9,
          possessionStyle: 7,
        );

        final defensive = TacticalProfile(
          formation: '5-4-1',
          playStyle: TacticalStyle.defensive,
          pressingLevel: 2,
          possessionStyle: 2,
        );

        expect(
          aggressive.getInjuryRiskMultiplier(),
          greaterThan(defensive.getInjuryRiskMultiplier()),
        );

        print('✅ Aggressive risk: ${aggressive.getInjuryRiskMultiplier()}');
        print('✅ Defensive risk: ${defensive.getInjuryRiskMultiplier()}');
      });
    });

    // ═══════════════════════════════════════════════════════════════════════
    // INJURY SYSTEM TESTS
    // ═══════════════════════════════════════════════════════════════════════

    group('🏥 Injury System', () {
      final injuryCalc = InjuryCalculator();

      test('CRÍTICO: Debe calcular probabilidad con parámetros válidos', () {
        final probability = injuryCalc.calculateInjuryProbability(
          playerStamina: 75,
          playerAge: 28,
          tacticIntensity: 0.7,
        );

        expect(probability, inInclusiveRange(0.0, 0.15));
        print(
          '✅ Injury probability: ${(probability * 100).toStringAsFixed(2)}%',
        );
      });

      test('LÓGICA: Baja resistencia debe aumentar riesgo', () {
        final lowStamina = injuryCalc.calculateInjuryProbability(
          playerStamina: 30,
          playerAge: 28,
          tacticIntensity: 0.5,
        );

        final highStamina = injuryCalc.calculateInjuryProbability(
          playerStamina: 95,
          playerAge: 28,
          tacticIntensity: 0.5,
        );

        expect(lowStamina, greaterThan(highStamina));
        print(
          '✅ Low stamina: ${(lowStamina * 100).toStringAsFixed(2)}% vs High: ${(highStamina * 100).toStringAsFixed(2)}%',
        );
      });

      test('LÓGICA: Jugadores jóvenes y viejos tienen mayor riesgo', () {
        final young = injuryCalc.calculateInjuryProbability(
          playerStamina: 75,
          playerAge: 18,
          tacticIntensity: 0.5,
        );

        final prime = injuryCalc.calculateInjuryProbability(
          playerStamina: 75,
          playerAge: 27,
          tacticIntensity: 0.5,
        );

        final old = injuryCalc.calculateInjuryProbability(
          playerStamina: 75,
          playerAge: 36,
          tacticIntensity: 0.5,
        );

        expect(young, greaterThan(prime));
        expect(old, greaterThan(prime));
        print('✅ Young (18): ${(young * 100).toStringAsFixed(2)}%');
        print('✅ Prime (27): ${(prime * 100).toStringAsFixed(2)}%');
        print('✅ Old (36): ${(old * 100).toStringAsFixed(2)}%');
      });

      test('CRÍTICO: Debe calcular duración de lesión realista', () {
        final minorDuration = injuryCalc.calculateInjuryDuration(
          type: InjuryType.minor,
          playerStamina: 75,
          playerAge: 28,
        );

        final mediumDuration = injuryCalc.calculateInjuryDuration(
          type: InjuryType.medium,
          playerStamina: 75,
          playerAge: 28,
        );

        final severeDuration = injuryCalc.calculateInjuryDuration(
          type: InjuryType.severe,
          playerStamina: 75,
          playerAge: 28,
        );

        expect(minorDuration, inInclusiveRange(1, 5));
        expect(mediumDuration, inInclusiveRange(6, 20));
        expect(severeDuration, greaterThan(20));

        print('✅ Minor: $minorDuration matches');
        print('✅ Medium: $mediumDuration matches');
        print('✅ Severe: $severeDuration matches');
      });

      test('LÓGICA: Jugadores viejos recuperan más lentamente', () {
        final youngRecovery = injuryCalc.calculateInjuryDuration(
          type: InjuryType.medium,
          playerStamina: 75,
          playerAge: 20,
        );

        final oldRecovery = injuryCalc.calculateInjuryDuration(
          type: InjuryType.medium,
          playerStamina: 75,
          playerAge: 35,
        );

        expect(oldRecovery, greaterThan(youngRecovery));
        print('✅ Young recovery: $youngRecovery vs Old: $oldRecovery matches');
      });
    });

    // ═══════════════════════════════════════════════════════════════════════
    // MATCH EVENT GENERATOR TESTS
    // ═══════════════════════════════════════════════════════════════════════

    group('⚽ Match Event Generator', () {
      final generator = MatchEventGenerator(seed: 42);

      test('CRÍTICO: Debe generar evento de gol', () {
        final goal = generator.generateGoalEvent(
          minute: 45,
          teamSide: 'home',
          scorerId: 'p1',
          scorerName: 'Lewandowski',
          assisterId: 'p2',
          assisterName: 'Müller',
          isOwnGoal: false,
        );

        expect(goal.type, equals(EventType.goal));
        expect(goal.minute, equals(45));
        expect(goal.teamSide, equals('home'));
        expect(goal.playerId, equals('p1'));
        expect(goal.secondaryPlayerId, equals('p2'));
        expect(goal.description, contains('Lewandowski'));

        print('✅ Goal event: ${goal.description}');
      });

      test('CRÍTICO: Debe generar evento de tiro a puerta', () {
        final shot = generator.generateShotOnTargetEvent(
          minute: 20,
          teamSide: 'away',
          playerId: 'p3',
          playerName: 'Kane',
          shotPower: 92,
        );

        expect(shot.type, equals(EventType.shotOnTarget));
        expect(shot.shotPower, isNotNull);
        expect(shot.shotPower! >= 60, isTrue);
        expect(shot.shotPower! <= 100, isTrue);

        print('✅ Shot event: ${shot.description}, Power: ${shot.shotPower}');
      });

      test('CRÍTICO: Debe generar evento de lesión con detalles', () {
        final injury = generator.generateInjuryEvent(
          minute: 65,
          teamSide: 'home',
          playerId: 'p4',
          playerName: 'De Bruyne',
          injuryType: InjuryType.medium,
          recoveryMatches: 12,
        );

        expect(injury.type, equals(EventType.injuryMatch));
        expect(injury.injuryType, isNotNull);
        expect(injury.injuryRecoveryMatches, equals(12));
        expect(injury.description, contains('De Bruyne'));

        print('✅ Injury event: ${injury.description}');
      });

      test('VALIDACIÓN: Debe generar tarjetas amarillas y rojas', () {
        final yellow = generator.generateYellowCardEvent(
          minute: 30,
          teamSide: 'home',
          playerId: 'p5',
          playerName: 'Ramos',
          reason: 'Falta táctica',
        );

        final red = generator.generateRedCardEvent(
          minute: 70,
          teamSide: 'away',
          playerId: 'p6',
          playerName: 'Vidal',
          reason: 'Roja directa',
        );

        expect(yellow.type, equals(EventType.yellowCard));
        expect(red.type, equals(EventType.redCard));

        print('✅ Yellow card: ${yellow.description}');
        print('✅ Red card: ${red.description}');
      });

      test('LÓGICA: Debe determinar si ocurre lesión', () {
        // Con baja resistencia, más probabilidad
        final shouldInjure = generator.shouldInjuryOccur(
          playerStamina: 30,
          playerAge: 28,
          tacticIntensity: 0.8,
        );

        // Result is probabilistic, just verify it returns boolean
        expect(shouldInjure, isA<bool>());
        print(
          '✅ Injury check completed: ${shouldInjure ? "Player injured" : "No injury"}',
        );
      });

      test('VALIDACIÓN: Evento generado conserva integridad', () {
        final event = generator.generateShotOnTargetEvent(
          minute: 40,
          teamSide: 'home',
          playerId: 'p7',
          playerName: 'Haaland',
        );

        // Test JSON serialization
        final json = event.toJson();
        final reconstructed = MatchEvent.fromJson(json);

        expect(reconstructed.minute, equals(event.minute));
        expect(reconstructed.type, equals(event.type));
        expect(reconstructed.playerId, equals(event.playerId));

        print('✅ Event JSON serialization works correctly');
      });
    });

    // ═══════════════════════════════════════════════════════════════════════
    // EVENT TYPE TESTS
    // ═══════════════════════════════════════════════════════════════════════

    group('📊 Event Types Coverage', () {
      test('CRÍTICO: Todos los tipos de evento deben existir', () {
        final expectedTypes = [
          EventType.goal,
          EventType.assist,
          EventType.shotOnTarget,
          EventType.missedChance,
          EventType.bigChance,
          EventType.missedShot,
          EventType.yellowCard,
          EventType.redCard,
          EventType.injuryMatch,
          EventType.penalty,
          EventType.ownGoal,
          EventType.missedPenalty,
          EventType.saveGoalkeeper,
          EventType.foul,
          EventType.corner,
          EventType.freeKick,
        ];

        for (var type in expectedTypes) {
          expect(type, isNotNull);
        }

        print('✅ All ${expectedTypes.length} event types verified');
      });

      test('VALIDACIÓN: Evento con injury data', () {
        final event = MatchEvent(
          minute: 50,
          type: EventType.injuryMatch,
          teamSide: 'home',
          playerId: 'p8',
          description: 'Injury event',
          injuryType: 'severe',
          injuryRecoveryMatches: 30,
        );

        expect(event.injuryType, equals('severe'));
        expect(event.injuryRecoveryMatches, equals(30));

        print('✅ Event injury metadata preserved');
      });
    });

    // ═══════════════════════════════════════════════════════════════════════
    // INTEGRATION TESTS
    // ═══════════════════════════════════════════════════════════════════════

    group('🔗 Integration Tests', () {
      test('INTEGRACIÓN: Tácticas + Lesiones + Eventos juntos', () {
        final homeProfile = TacticalProfile(
          formation: '4-2-3-1',
          playStyle: TacticalStyle.attacking,
          pressingLevel: 8,
          possessionStyle: 7,
        );

        final injuryCalc = InjuryCalculator();
        final eventGen = MatchEventGenerator(seed: 123);

        // Simulate scenario
        final probability = injuryCalc.calculateInjuryProbability(
          playerStamina: 60,
          playerAge: 31,
          tacticIntensity: homeProfile.pressureModifier,
        );

        expect(probability, greaterThan(0.0));

        // Generate event if injury
        if (eventGen.shouldInjuryOccur(
          playerStamina: 60,
          playerAge: 31,
          tacticIntensity: homeProfile.pressureModifier,
        )) {
          final injuryDetails = eventGen.getInjuryDetails(
            playerStamina: 60,
            playerAge: 31,
          );

          final event = eventGen.generateInjuryEvent(
            minute: 45,
            teamSide: 'home',
            playerId: 'p_test',
            playerName: 'Test Player',
            injuryType: injuryDetails.type,
            recoveryMatches: injuryDetails.recoveryMatches,
          );

          expect(event.type, equals(EventType.injuryMatch));
          print('✅ Integrated scenario: ${event.description}');
        } else {
          print('✅ Integrated scenario: No injury occurred (random)');
        }
      });
    });
  });
}
