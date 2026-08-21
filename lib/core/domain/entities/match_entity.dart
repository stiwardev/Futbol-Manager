class MatchEntity {
  final String id;
  final String homeTeamId;
  final String awayTeamId;
  final String? status; // 'scheduled', 'ongoing', 'completed', 'cancelled'
  final DateTime? scheduledDate;
  final DateTime? kickOffDate;
  final DateTime? finishDate;
  final int? homeScore;
  final int? awayScore;
  final String? competition;
  final int? gameweek;

  // ✅ VERSIONADO CRÍTICO
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final bool isActive;

  MatchEntity({
    required this.id,
    required this.homeTeamId,
    required this.awayTeamId,
    this.status,
    this.scheduledDate,
    this.kickOffDate,
    this.finishDate,
    this.homeScore,
    this.awayScore,
    this.competition,
    this.gameweek,
    required this.version,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.isActive,
  });

  /// Crear copia con cambios
  MatchEntity copyWith({
    String? id,
    String? homeTeamId,
    String? awayTeamId,
    String? status,
    DateTime? scheduledDate,
    DateTime? kickOffDate,
    DateTime? finishDate,
    int? homeScore,
    int? awayScore,
    String? competition,
    int? gameweek,
    int? version,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool? isActive,
  }) {
    return MatchEntity(
      id: id ?? this.id,
      homeTeamId: homeTeamId ?? this.homeTeamId,
      awayTeamId: awayTeamId ?? this.awayTeamId,
      status: status ?? this.status,
      scheduledDate: scheduledDate ?? this.scheduledDate,
      kickOffDate: kickOffDate ?? this.kickOffDate,
      finishDate: finishDate ?? this.finishDate,
      homeScore: homeScore ?? this.homeScore,
      awayScore: awayScore ?? this.awayScore,
      competition: competition ?? this.competition,
      gameweek: gameweek ?? this.gameweek,
      version: version ?? this.version,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      isActive: isActive ?? this.isActive,
    );
  }

  /// ✅ VALIDACIÓN: ¿Ha sido jugado?
  bool get hasAlreadyBeenPlayed {
    return status == 'completed' || finishDate != null;
  }

  /// ✅ VALIDACIÓN: ¿Se puede editar?
  bool get canBeEdited {
    if (!isActive) return false;
    if (hasAlreadyBeenPlayed) return false;
    return true;
  }

  /// Para sincronización - incrementa version
  MatchEntity markUpdated() {
    return copyWith(version: version + 1, updatedAt: DateTime.now());
  }

  /// Soft delete
  MatchEntity markDeleted() {
    return copyWith(isActive: false, deletedAt: DateTime.now()).markUpdated();
  }
}
