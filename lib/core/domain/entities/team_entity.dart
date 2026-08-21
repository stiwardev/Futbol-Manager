class TeamEntity {
  final String id;
  final String name;
  final String shortName;
  final String? badgeUrl;
  final String? leagueId;
  final String? city;
  final String? country;
  final String? stadiumName;
  final int? overallRating;
  final int reputation;
  final int budgetMillions;

  // ✅ VERSIONADO CRÍTICO
  final int version;
  final DateTime createdAt;
  final DateTime? deletedAt;
  final bool isActive;

  TeamEntity({
    required this.id,
    required this.name,
    required this.shortName,
    this.badgeUrl,
    this.leagueId,
    this.city,
    this.country,
    this.stadiumName,
    this.overallRating,
    required this.reputation,
    required this.budgetMillions,
    required this.version,
    required this.createdAt,
    this.deletedAt,
    required this.isActive,
  });

  /// Crear copia con cambios
  TeamEntity copyWith({
    String? id,
    String? name,
    String? shortName,
    String? badgeUrl,
    String? leagueId,
    String? city,
    String? country,
    String? stadiumName,
    int? overallRating,
    int? reputation,
    int? budgetMillions,
    int? version,
    DateTime? createdAt,
    DateTime? deletedAt,
    bool? isActive,
  }) {
    return TeamEntity(
      id: id ?? this.id,
      name: name ?? this.name,
      shortName: shortName ?? this.shortName,
      badgeUrl: badgeUrl ?? this.badgeUrl,
      leagueId: leagueId ?? this.leagueId,
      city: city ?? this.city,
      country: country ?? this.country,
      stadiumName: stadiumName ?? this.stadiumName,
      overallRating: overallRating ?? this.overallRating,
      reputation: reputation ?? this.reputation,
      budgetMillions: budgetMillions ?? this.budgetMillions,
      version: version ?? this.version,
      createdAt: createdAt ?? this.createdAt,
      deletedAt: deletedAt ?? this.deletedAt,
      isActive: isActive ?? this.isActive,
    );
  }

  /// Para sincronización - incrementa version
  TeamEntity markUpdated() {
    return copyWith(
      version: version + 1,
      isActive: isActive, // IMPORTANTE: mantener isActive
    );
  }

  /// Soft delete
  TeamEntity markDeleted() {
    return copyWith(isActive: false, deletedAt: DateTime.now()).markUpdated();
  }
}
