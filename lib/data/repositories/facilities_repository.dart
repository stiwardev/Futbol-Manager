import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class FacilitiesRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final _uuid = const Uuid();

  FacilitiesRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
  }) : _database = database,
       _firebaseService = firebaseService;

  // ── Create Facility ───────────────────────────────────────────────────────

  Future<String> createFacility({
    required String facilityType,
    required String name,
    int level = 1,
    int progressPct = 0,
    String? progressLabel,
    int upgradeTimeRemaining = 0,
    required String nextLevelBenefit,
    required int upgradeCostMillions,
    String status = 'ready',
    int? capacity,
    double? efficiency,
    bool sync = true,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final facilityId = _uuid.v4();
    final now = DateTime.now();

    final facility = db.FacilitiesCompanion(
      id: drift.Value(facilityId),
      userId: drift.Value(userId),
      facilityType: drift.Value(facilityType),
      name: drift.Value(name),
      level: drift.Value(level),
      progressPct: drift.Value(progressPct),
      progressLabel: drift.Value(progressLabel),
      upgradeTimeRemaining: drift.Value(upgradeTimeRemaining),
      nextLevelBenefit: drift.Value(nextLevelBenefit),
      upgradeCostMillions: drift.Value(upgradeCostMillions),
      status: drift.Value(status),
      capacity: drift.Value(capacity),
      efficiency: drift.Value(efficiency),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertFacility(facility);

    return facilityId;
  }

  // ── Get Facility ──────────────────────────────────────────────────────────

  Future<db.Facility?> getFacility(String id) async {
    return await _database.getFacility(id);
  }

  // ── Get Facilities By Team ───────────────────────────────────────────────

  /// NOTA: [teamId] no puede filtrarse porque la tabla facilities NO tiene
  /// columna teamId (esquema v11): las instalaciones se scopean SOLO por
  /// userId. El parámetro queda documentado como decorativo para que nadie
  /// asuma un filtrado por club que no existe.
  Future<List<db.Facility>> getFacilities(String teamId) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(
      _database.facilities,
    )..where((tbl) => tbl.userId.equals(userId))).get();
  }

  // ── Get Facility By Type ──────────────────────────────────────────────────

  Future<db.Facility?> getFacilityByType(String facilityType) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return null;

    return await (_database.select(_database.facilities)..where(
          (tbl) =>
              tbl.userId.equals(userId) & tbl.facilityType.equals(facilityType),
        ))
        .getSingleOrNull();
  }

  // ── Update Facility ───────────────────────────────────────────────────────

  Future<void> updateFacility(
    String id, {
    String? name,
    int? level,
    int? progressPct,
    String? progressLabel,
    int? upgradeTimeRemaining,
    String? nextLevelBenefit,
    int? upgradeCostMillions,
    String? status,
    int? capacity,
    double? efficiency,
  }) async {
    final existing = await getFacility(id);
    if (existing == null) throw Exception('Facility not found');

    final updated = db.FacilitiesCompanion(
      id: drift.Value(id),
      userId: drift.Value(existing.userId),
      facilityType: drift.Value(existing.facilityType),
      name: drift.Value(name ?? existing.name),
      level: drift.Value(level ?? existing.level),
      progressPct: drift.Value(progressPct ?? existing.progressPct),
      progressLabel: drift.Value(progressLabel ?? existing.progressLabel),
      upgradeTimeRemaining: drift.Value(
        upgradeTimeRemaining ?? existing.upgradeTimeRemaining,
      ),
      nextLevelBenefit: drift.Value(
        nextLevelBenefit ?? existing.nextLevelBenefit,
      ),
      upgradeCostMillions: drift.Value(
        upgradeCostMillions ?? existing.upgradeCostMillions,
      ),
      status: drift.Value(status ?? existing.status),
      capacity: drift.Value(capacity ?? existing.capacity),
      efficiency: drift.Value(efficiency ?? existing.efficiency),
      createdAt: drift.Value(existing.createdAt),
      updatedAt: drift.Value(DateTime.now()),
      isSynced: const drift.Value(false),
    );

    await _database.updateFacility(updated);
  }

  // ── Start Upgrade ─────────────────────────────────────────────────────────

  Future<void> startUpgrade(String id, int daysRequired) async {
    await updateFacility(
      id,
      progressPct: 0,
      progressLabel: 'Upgrading...',
      upgradeTimeRemaining: daysRequired,
      status: 'upgrading',
    );
  }

  // ── Complete Upgrade ──────────────────────────────────────────────────────

  Future<void> completeUpgrade(String id) async {
    final existing = await getFacility(id);
    if (existing == null) throw Exception('Facility not found');

    await updateFacility(
      id,
      level: existing.level + 1,
      progressPct: 0,
      progressLabel: null,
      upgradeTimeRemaining: 0,
      status: 'operational',
    );
  }

  // ── Watch Facilities (Stream) ─────────────────────────────────────────────

  Stream<List<db.Facility>> watchFacilities() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(
      _database.facilities,
    )..where((tbl) => tbl.userId.equals(userId))).watch();
  }

  // ── Delete Facility ───────────────────────────────────────────────────────

  Future<void> deleteFacility(String id) async {
    await _database.deleteFacility(id);
  }
}
