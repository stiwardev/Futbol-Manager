import 'dart:math';
import 'match_event.dart';
import 'injury_system.dart';

/// Generates realistic match events including assists, cards, and injuries
class MatchEventGenerator {
  final Random _random;
  final InjuryCalculator injuryCalculator;

  MatchEventGenerator({int? seed})
    : _random = seed != null ? Random(seed) : Random(),
      injuryCalculator = InjuryCalculator();

  /// Generates a goal event with optional assist
  MatchEvent generateGoalEvent({
    required int minute,
    required String teamSide,
    required String scorerId,
    required String scorerName,
    String? assisterId,
    String? assisterName,
    required bool isOwnGoal,
  }) {
    final description = isOwnGoal
        ? '⚽ Min $minute - Autogol de $scorerName'
        : assisterId != null
        ? '⚽ Min $minute - GOL: $scorerName (Asistencia: $assisterName)'
        : '⚽ Min $minute - GOL: $scorerName';

    return MatchEvent(
      minute: minute,
      type: isOwnGoal ? EventType.ownGoal : EventType.goal,
      teamSide: teamSide,
      playerId: scorerId,
      secondaryPlayerId: assisterId,
      description: description,
      positionalContext: 'box',
      shotPower: 85 + _random.nextInt(15),
      wasOwnGoal: isOwnGoal,
    );
  }

  /// Generates a shot on target event
  MatchEvent generateShotOnTargetEvent({
    required int minute,
    required String teamSide,
    required String playerId,
    required String playerName,
    int? shotPower,
  }) {
    final power = shotPower ?? (60 + _random.nextInt(40));
    final description =
        '🔶 Min $minute - Tiro a puerta: $playerName (Potencia: $power)';

    return MatchEvent(
      minute: minute,
      type: EventType.shotOnTarget,
      teamSide: teamSide,
      playerId: playerId,
      description: description,
      positionalContext: 'box',
      shotPower: power,
    );
  }

  /// Generates a missed chance event
  MatchEvent generateMissedChanceEvent({
    required int minute,
    required String teamSide,
    required String playerId,
    required String playerName,
    bool isBigChance = false,
  }) {
    final type = isBigChance ? EventType.bigChance : EventType.missedChance;
    final emoji = isBigChance ? '🟠' : '⚪';
    final desc = isBigChance ? 'Gran ocasión' : 'Ocasión fallida';
    final description = '$emoji Min $minute - $desc: $playerName';

    return MatchEvent(
      minute: minute,
      type: type,
      teamSide: teamSide,
      playerId: playerId,
      description: description,
      positionalContext: 'box',
    );
  }

  /// Generates a shot miss event
  MatchEvent generateMissedShotEvent({
    required int minute,
    required String teamSide,
    required String playerId,
    required String playerName,
  }) {
    final description = '⚫ Min $minute - Disparo fuera: $playerName';

    return MatchEvent(
      minute: minute,
      type: EventType.missedShot,
      teamSide: teamSide,
      playerId: playerId,
      description: description,
      positionalContext: 'box',
    );
  }

  /// Generates a yellow card event
  MatchEvent generateYellowCardEvent({
    required int minute,
    required String teamSide,
    required String playerId,
    required String playerName,
    required String reason,
  }) {
    final description =
        '🟨 Min $minute - Tarjeta amarilla: $playerName ($reason)';

    return MatchEvent(
      minute: minute,
      type: EventType.yellowCard,
      teamSide: teamSide,
      playerId: playerId,
      description: description,
    );
  }

  /// Generates a red card event
  MatchEvent generateRedCardEvent({
    required int minute,
    required String teamSide,
    required String playerId,
    required String playerName,
    required String reason,
  }) {
    final description = '🔴 Min $minute - Tarjeta roja: $playerName ($reason)';

    return MatchEvent(
      minute: minute,
      type: EventType.redCard,
      teamSide: teamSide,
      playerId: playerId,
      description: description,
    );
  }

  /// Generates an injury event during the match
  MatchEvent generateInjuryEvent({
    required int minute,
    required String teamSide,
    required String playerId,
    required String playerName,
    required InjuryType injuryType,
    required int recoveryMatches,
  }) {
    final typeStr = _injuryTypeToString(injuryType);
    final description = '🚑 Min $minute - Lesión: $playerName ($typeStr)';

    return MatchEvent(
      minute: minute,
      type: EventType.injuryMatch,
      teamSide: teamSide,
      playerId: playerId,
      description: description,
      injuryType: typeStr,
      injuryRecoveryMatches: recoveryMatches,
    );
  }

  /// Generates a goalkeeper save event
  MatchEvent generateSaveEvent({
    required int minute,
    required String teamSide,
    required String goalkeeperId,
    required String goalkeeperName,
    required String shotPlayerId,
  }) {
    final description = '🧤 Min $minute - Parada: $goalkeeperName';

    return MatchEvent(
      minute: minute,
      type: EventType.saveGoalkeeper,
      teamSide: teamSide,
      playerId: goalkeeperId,
      secondaryPlayerId: shotPlayerId,
      description: description,
    );
  }

  /// Generates a foul event
  MatchEvent generateFoulEvent({
    required int minute,
    required String teamSide,
    required String playerId,
    required String playerName,
    required String location,
  }) {
    final description = '📍 Min $minute - Falta: $playerName';

    return MatchEvent(
      minute: minute,
      type: EventType.foul,
      teamSide: teamSide,
      playerId: playerId,
      description: description,
      positionalContext: location,
    );
  }

  /// Generates a corner or free kick event
  MatchEvent generateCornerEvent({
    required int minute,
    required String teamSide,
    required String playerId,
  }) {
    final description = '🚩 Min $minute - Córner';

    return MatchEvent(
      minute: minute,
      type: EventType.corner,
      teamSide: teamSide,
      playerId: playerId,
      description: description,
    );
  }

  /// Generates a substitution event
  MatchEvent generateSubstitutionEvent({
    required int minute,
    required String teamSide,
    required String playerOutId,
    required String playerOutName,
    required String playerInId,
    required String playerInName,
  }) {
    final description =
        '🔄 Min $minute - Cambio: $playerOutName salida, $playerInName entrada';

    return MatchEvent(
      minute: minute,
      type: EventType.substitution,
      teamSide: teamSide,
      playerId: playerOutId,
      secondaryPlayerId: playerInId,
      description: description,
    );
  }

  /// Calculates if an injury should occur during a match
  bool shouldInjuryOccur({
    required int playerStamina,
    required int playerAge,
    required double tacticIntensity,
    int cumulativeFatigue = 0,
    bool recentlyInjured = false,
  }) {
    final probability = injuryCalculator.calculateInjuryProbability(
      playerStamina: playerStamina,
      playerAge: playerAge,
      tacticIntensity: tacticIntensity,
      cumulativeFatigue: cumulativeFatigue,
      previousInjury: recentlyInjured,
    );

    return _random.nextDouble() < probability;
  }

  /// Gets injury type and duration
  ({InjuryType type, int recoveryMatches}) getInjuryDetails({
    required int playerStamina,
    required int playerAge,
  }) {
    final typeRandom = _random.nextDouble();
    final type =
        injuryCalculator.determineInjuryType(typeRandom) ?? InjuryType.minor;

    final recoveryMatches = injuryCalculator.calculateInjuryDuration(
      type: type,
      playerStamina: playerStamina,
      playerAge: playerAge,
    );

    return (type: type, recoveryMatches: recoveryMatches);
  }

  String _injuryTypeToString(InjuryType type) {
    switch (type) {
      case InjuryType.minor:
        return 'Leve';
      case InjuryType.medium:
        return 'Moderada';
      case InjuryType.severe:
        return 'Grave';
    }
  }
}
