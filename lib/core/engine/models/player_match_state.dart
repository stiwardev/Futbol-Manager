/// Estado de un jugador durante un partido
class PlayerMatchState {
  final String playerId;
  int minutesPlayed;
  int energyLevel; // 0-100
  int goals;
  int assists;
  int shots;
  int passes;
  int tackles;
  int saves; // Para porteros
  bool yellowCard;
  bool redCard;
  bool isSubstituted;

  /// MEC-P4-15-FIX: lesionado DURANTE este partido (deja de participar).
  bool injuredInMatch;

  PlayerMatchState({
    required this.playerId,
    this.minutesPlayed = 0,
    this.energyLevel = 100,
    this.goals = 0,
    this.assists = 0,
    this.shots = 0,
    this.passes = 0,
    this.tackles = 0,
    this.saves = 0,
    this.yellowCard = false,
    this.redCard = false,
    this.isSubstituted = false,
    this.injuredInMatch = false,
  });

  /// Copia del estado con valores actualizados
  PlayerMatchState copyWith({
    int? minutesPlayed,
    int? energyLevel,
    int? goals,
    int? assists,
    int? shots,
    int? passes,
    int? tackles,
    int? saves,
    bool? yellowCard,
    bool? redCard,
    bool? isSubstituted,
    bool? injuredInMatch,
  }) {
    return PlayerMatchState(
      playerId: playerId,
      minutesPlayed: minutesPlayed ?? this.minutesPlayed,
      energyLevel: energyLevel ?? this.energyLevel,
      goals: goals ?? this.goals,
      assists: assists ?? this.assists,
      shots: shots ?? this.shots,
      passes: passes ?? this.passes,
      tackles: tackles ?? this.tackles,
      saves: saves ?? this.saves,
      yellowCard: yellowCard ?? this.yellowCard,
      redCard: redCard ?? this.redCard,
      isSubstituted: isSubstituted ?? this.isSubstituted,
      injuredInMatch: injuredInMatch ?? this.injuredInMatch,
    );
  }

  /// Reduce energía gradualmente durante el partido
  void updateEnergy(int minute) {
    // Pierde 1 punto de energía por minuto aproximadamente
    energyLevel = (100 - minute).clamp(0, 100);
  }

  Map<String, dynamic> toJson() {
    return {
      'playerId': playerId,
      'minutesPlayed': minutesPlayed,
      'energyLevel': energyLevel,
      'goals': goals,
      'assists': assists,
      'shots': shots,
      'passes': passes,
      'tackles': tackles,
      'saves': saves,
      'yellowCard': yellowCard,
      'redCard': redCard,
      'isSubstituted': isSubstituted,
    };
  }

  @override
  String toString() {
    return 'PlayerMatchState(playerId: $playerId, goals: $goals, assists: $assists)';
  }
}
