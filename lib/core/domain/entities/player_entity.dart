class PlayerEntity {
  final String id;
  final String name;
  final String imagePath;
  final String nationality;
  final String position;
  final String? positionDetail;
  final String teamId;
  final int salary;
  final int rating;
  final int age;
  final int marketValue;
  final double currentForm;
  final int? potential;
  final int? morale;
  final bool isHot;
  final bool isFavourite;
  final bool isYoungPlayer;
  final bool isInjured;
  final String? injuryType;
  final int? injuryWeeksRemaining;
  final int? fitnessLevel;
  final bool isSynced;
  final bool isGrayscale;

  // ✅ VERSIONADO CRÍTICO
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final bool isActive;

  PlayerEntity({
    required this.id,
    required this.name,
    required this.imagePath,
    required this.nationality,
    required this.position,
    required this.positionDetail,
    required this.teamId,
    required this.salary,
    required this.rating,
    required this.age,
    required this.marketValue,
    required this.currentForm,
    this.potential,
    this.morale,
    required this.isHot,
    required this.isFavourite,
    required this.isYoungPlayer,
    required this.isInjured,
    this.injuryType,
    this.injuryWeeksRemaining,
    this.fitnessLevel,
    required this.isSynced,
    required this.isGrayscale,
    required this.version,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.isActive,
  });

  /// Crear copia con cambios
  PlayerEntity copyWith({
    String? id,
    String? name,
    String? imagePath,
    String? nationality,
    String? position,
    String? positionDetail,
    String? teamId,
    int? salary,
    int? rating,
    int? age,
    int? marketValue,
    double? currentForm,
    int? potential,
    int? morale,
    bool? isHot,
    bool? isFavourite,
    bool? isYoungPlayer,
    bool? isInjured,
    String? injuryType,
    int? injuryWeeksRemaining,
    int? fitnessLevel,
    bool? isSynced,
    bool? isGrayscale,
    int? version,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool? isActive,
  }) {
    return PlayerEntity(
      id: id ?? this.id,
      name: name ?? this.name,
      imagePath: imagePath ?? this.imagePath,
      nationality: nationality ?? this.nationality,
      position: position ?? this.position,
      positionDetail: positionDetail ?? this.positionDetail,
      teamId: teamId ?? this.teamId,
      salary: salary ?? this.salary,
      rating: rating ?? this.rating,
      age: age ?? this.age,
      marketValue: marketValue ?? this.marketValue,
      currentForm: currentForm ?? this.currentForm,
      potential: potential ?? this.potential,
      morale: morale ?? this.morale,
      isHot: isHot ?? this.isHot,
      isFavourite: isFavourite ?? this.isFavourite,
      isYoungPlayer: isYoungPlayer ?? this.isYoungPlayer,
      isInjured: isInjured ?? this.isInjured,
      injuryType: injuryType ?? this.injuryType,
      injuryWeeksRemaining: injuryWeeksRemaining ?? this.injuryWeeksRemaining,
      fitnessLevel: fitnessLevel ?? this.fitnessLevel,
      isSynced: isSynced ?? this.isSynced,
      isGrayscale: isGrayscale ?? this.isGrayscale,
      version: version ?? this.version,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      isActive: isActive ?? this.isActive,
    );
  }

  /// Para sincronización - incrementa version y actualiza timestamp
  PlayerEntity markUpdated() {
    return copyWith(
      version: version + 1,
      updatedAt: DateTime.now(),
      isSynced: false, // Marca como pendiente de sincronizar
    );
  }

  /// Soft delete
  PlayerEntity markDeleted() {
    return copyWith(isActive: false, deletedAt: DateTime.now()).markUpdated();
  }
}
