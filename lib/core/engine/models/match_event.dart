/// Tipos de eventos que pueden ocurrir en un partido
enum EventType {
  goal,
  assist,
  shotOnTarget, // Tiro a puerta
  missedChance, // Ocasión fallida (diferente a tiro desperdiciado)
  bigChance, // Gran ocasión (muy clara)
  missedShot, // Tiro fuera
  yellowCard,
  redCard,
  substitution,
  injuryMatch, // Lesión sufrida durante partido
  recoveryBoost, // Jugador se recupera de lesión menor
  penalty,
  ownGoal,
  missedPenalty,
  saveGoalkeeper, // Parada importante
  foul,
  corner,
  freeKick,
  offsideFlag, // Fuera de juego
  diveAttempt, // Intento de simulación
}

/// Representa un evento individual en un partido
class MatchEvent {
  final int minute;
  final EventType type;
  final String teamSide; // 'home' o 'away'
  final String playerId;
  final String? secondaryPlayerId; // Para asistencias/sustituciones
  final String description;

  // Enhanced fields for detailed events
  final String? positionalContext; // ej: 'box', 'midfield', 'wing'
  final int? shotPower; // 1-100 for shots
  final bool? wasOwnGoal;
  final String?
  injuryType; // Para eventos de lesión: 'minor', 'medium', 'severe'
  final int? injuryRecoveryMatches; // Cuántos partidos de baja

  MatchEvent({
    required this.minute,
    required this.type,
    required this.teamSide,
    required this.playerId,
    this.secondaryPlayerId,
    required this.description,
    this.positionalContext,
    this.shotPower,
    this.wasOwnGoal,
    this.injuryType,
    this.injuryRecoveryMatches,
  });

  Map<String, dynamic> toJson() {
    return {
      'minute': minute,
      'type': type.toString(),
      'teamSide': teamSide,
      'playerId': playerId,
      'secondaryPlayerId': secondaryPlayerId,
      'description': description,
      'positionalContext': positionalContext,
      'shotPower': shotPower,
      'wasOwnGoal': wasOwnGoal,
      'injuryType': injuryType,
      'injuryRecoveryMatches': injuryRecoveryMatches,
    };
  }

  factory MatchEvent.fromJson(Map<String, dynamic> json) {
    return MatchEvent(
      minute: json['minute'] as int,
      type: EventType.values.firstWhere(
        (e) => e.toString() == json['type'],
        orElse: () => EventType.goal,
      ),
      teamSide: json['teamSide'] as String,
      playerId: json['playerId'] as String,
      secondaryPlayerId: json['secondaryPlayerId'] as String?,
      description: json['description'] as String,
      positionalContext: json['positionalContext'] as String?,
      shotPower: json['shotPower'] as int?,
      wasOwnGoal: json['wasOwnGoal'] as bool?,
      injuryType: json['injuryType'] as String?,
      injuryRecoveryMatches: json['injuryRecoveryMatches'] as int?,
    );
  }

  @override
  String toString() {
    return 'MatchEvent(minute: $minute, type: $type, description: $description)';
  }
}
