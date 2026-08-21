import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class MoraleRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final SyncService _syncService;
  final _uuid = const Uuid();

  MoraleRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _firebaseService = firebaseService,
       _syncService = syncService;

  // ═══════════════════════════════════════════════════════════════════════════
  // TEAM MORALE
  // ═══════════════════════════════════════════════════════════════════════════

  // ── Create Team Morale ────────────────────────────────────────────────────

  Future<String> createTeamMorale({
    required int overallMorale,
    required int chemistryCohesion,
    required int trainingAtmosphere,
    required int managerConfidence,
    String? recordDate,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final moraleId = _uuid.v4();
    final now = DateTime.now();

    final morale = db.TeamMoraleCompanion(
      id: drift.Value(moraleId),
      userId: drift.Value(userId),
      overallMorale: drift.Value(overallMorale),
      chemistryCohesion: drift.Value(chemistryCohesion),
      trainingAtmosphere: drift.Value(trainingAtmosphere),
      managerConfidence: drift.Value(managerConfidence),
      recordDate: drift.Value(
        recordDate ?? now.toIso8601String().substring(0, 10),
      ),
      createdAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertTeamMorale(morale);
    await _syncService.syncAll();

    return moraleId;
  }

  // ── Get Current Team Morale ───────────────────────────────────────────────

  Future<db.TeamMoraleData?> getCurrentTeamMorale() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return null;

    return await (_database.select(_database.teamMorale)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.recordDate)])
          ..limit(1))
        .getSingleOrNull();
  }

  // ── Get Team Morale History ───────────────────────────────────────────────

  Future<List<db.TeamMoraleData>> getTeamMoraleHistory(int days) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    final cutoffDate = DateTime.now()
        .subtract(Duration(days: days))
        .toIso8601String()
        .substring(0, 10);

    return await (_database.select(_database.teamMorale)
          ..where(
            (tbl) =>
                tbl.userId.equals(userId) &
                tbl.recordDate.isBiggerOrEqualValue(cutoffDate),
          )
          ..orderBy([(t) => drift.OrderingTerm.desc(t.recordDate)]))
        .get();
  }

  // ── Get Latest Team Morale ────────────────────────────────────────────────

  Future<db.TeamMoraleData?> getTeamMorale(String teamId) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return null;

    return await (_database.select(_database.teamMorale)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.recordDate)])
          ..limit(1))
        .getSingleOrNull();
  }

  // ── Update Team Morale ────────────────────────────────────────────────────

  Future<void> updateTeamMorale({
    int? overallMorale,
    int? chemistryCohesion,
    int? trainingAtmosphere,
    int? managerConfidence,
  }) async {
    final current = await getCurrentTeamMorale();

    if (current == null) {
      // Create new if doesn't exist
      await createTeamMorale(
        overallMorale: overallMorale ?? 75,
        chemistryCohesion: chemistryCohesion ?? 75,
        trainingAtmosphere: trainingAtmosphere ?? 75,
        managerConfidence: managerConfidence ?? 75,
      );
    } else {
      // Update existing
      final updated = db.TeamMoraleCompanion(
        id: drift.Value(current.id),
        userId: drift.Value(current.userId),
        overallMorale: drift.Value(overallMorale ?? current.overallMorale),
        chemistryCohesion: drift.Value(
          chemistryCohesion ?? current.chemistryCohesion,
        ),
        trainingAtmosphere: drift.Value(
          trainingAtmosphere ?? current.trainingAtmosphere,
        ),
        managerConfidence: drift.Value(
          managerConfidence ?? current.managerConfidence,
        ),
        recordDate: drift.Value(current.recordDate),
        createdAt: drift.Value(current.createdAt),
        isSynced: const drift.Value(false),
      );

      await _database.updateTeamMorale(updated);
      await _syncService.syncAll();
    }
  }

  // ── Watch Team Morale (Stream) ────────────────────────────────────────────

  Stream<db.TeamMoraleData?> watchTeamMorale() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value(null);

    return (_database.select(_database.teamMorale)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.recordDate)])
          ..limit(1))
        .watchSingleOrNull();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // PLAYER MORALE
  // ═══════════════════════════════════════════════════════════════════════════

  // ── Create Player Morale ──────────────────────────────────────────────────

  Future<String> createPlayerMorale({
    required String playerId,
    required int playerMorale,
    required int confidence,
    required int formRating,
    required int playingTimeHappiness,
    required int contractHappiness,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final moraleId = _uuid.v4();
    final now = DateTime.now();

    final morale = db.PlayerMoraleCompanion(
      id: drift.Value(moraleId),
      playerId: drift.Value(playerId),
      userId: drift.Value(userId),
      morale: drift.Value(playerMorale),
      confidence: drift.Value(confidence),
      formRating: drift.Value(formRating),
      playingTimeHappiness: drift.Value(playingTimeHappiness),
      contractHappiness: drift.Value(contractHappiness),
      lastUpdated: drift.Value(now.toIso8601String().substring(0, 10)),
      createdAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertPlayerMorale(morale);
    await _syncService.syncAll();

    return moraleId;
  }

  // ── Get Player Morale ─────────────────────────────────────────────────────

  Future<db.PlayerMoraleData?> getPlayerMorale(String playerId) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return null;

    return await (_database.select(_database.playerMorale)..where(
          (tbl) => tbl.userId.equals(userId) & tbl.playerId.equals(playerId),
        ))
        .getSingleOrNull();
  }

  // ── Get All Player Morales ────────────────────────────────────────────────

  Future<List<db.PlayerMoraleData>> getAllPlayerMorales() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.playerMorale)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.morale)]))
        .get();
  }

  // ── Update Player Morale ──────────────────────────────────────────────────

  Future<void> updatePlayerMorale(
    String playerId, {
    int? morale,
    int? confidence,
    int? formRating,
    int? playingTimeHappiness,
    int? contractHappiness,
  }) async {
    final existing = await getPlayerMorale(playerId);

    if (existing == null) {
      // Create new if doesn't exist
      await createPlayerMorale(
        playerId: playerId,
        playerMorale: morale ?? 75,
        confidence: confidence ?? 75,
        formRating: formRating ?? 7,
        playingTimeHappiness: playingTimeHappiness ?? 75,
        contractHappiness: contractHappiness ?? 75,
      );
    } else {
      // Update existing
      final updated = db.PlayerMoraleCompanion(
        id: drift.Value(existing.id),
        playerId: drift.Value(playerId),
        userId: drift.Value(existing.userId),
        morale: drift.Value(morale ?? existing.morale),
        confidence: drift.Value(confidence ?? existing.confidence),
        formRating: drift.Value(formRating ?? existing.formRating),
        playingTimeHappiness: drift.Value(
          playingTimeHappiness ?? existing.playingTimeHappiness,
        ),
        contractHappiness: drift.Value(
          contractHappiness ?? existing.contractHappiness,
        ),
        lastUpdated: drift.Value(
          DateTime.now().toIso8601String().substring(0, 10),
        ),
        createdAt: drift.Value(existing.createdAt),
        isSynced: const drift.Value(false),
      );

      await _database.updatePlayerMorale(updated);
      await _syncService.syncAll();
    }
  }

  // ── Watch Player Morales (Stream) ─────────────────────────────────────────

  Stream<List<db.PlayerMoraleData>> watchPlayerMorales() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.playerMorale)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.morale)]))
        .watch();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // PLAYER RELATIONSHIPS
  // ═══════════════════════════════════════════════════════════════════════════

  // ── Create Player Relationship ────────────────────────────────────────────

  Future<String> createPlayerRelationship({
    required String player1Id,
    required String player2Id,
    required String relationshipType,
    int strength = 50,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final relationshipId = _uuid.v4();
    final now = DateTime.now();

    final relationship = db.PlayerRelationshipsCompanion(
      id: drift.Value(relationshipId),
      userId: drift.Value(userId),
      player1Id: drift.Value(player1Id),
      player2Id: drift.Value(player2Id),
      relationshipType: drift.Value(relationshipType),
      strength: drift.Value(strength),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertPlayerRelationship(relationship);
    await _syncService.syncAll();

    return relationshipId;
  }

  // ── Get Player Relationships ──────────────────────────────────────────────

  Future<List<db.PlayerRelationship>> getPlayerRelationships(
    String playerId,
  ) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.playerRelationships)..where(
          (tbl) =>
              tbl.userId.equals(userId) &
              (tbl.player1Id.equals(playerId) | tbl.player2Id.equals(playerId)),
        ))
        .get();
  }

  // ── Get All Relationships ─────────────────────────────────────────────────

  Future<List<db.PlayerRelationship>> getAllRelationships() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(
      _database.playerRelationships,
    )..where((tbl) => tbl.userId.equals(userId))).get();
  }

  // ── Update Player Relationship ────────────────────────────────────────────

  Future<void> updatePlayerRelationship(
    String id, {
    String? relationshipType,
    int? strength,
  }) async {
    final existing = await (_database.select(
      _database.playerRelationships,
    )..where((tbl) => tbl.id.equals(id))).getSingleOrNull();

    if (existing == null) throw Exception('Player relationship not found');

    final updated = db.PlayerRelationshipsCompanion(
      id: drift.Value(id),
      userId: drift.Value(existing.userId),
      player1Id: drift.Value(existing.player1Id),
      player2Id: drift.Value(existing.player2Id),
      relationshipType: drift.Value(
        relationshipType ?? existing.relationshipType,
      ),
      strength: drift.Value(strength ?? existing.strength),
      createdAt: drift.Value(existing.createdAt),
      updatedAt: drift.Value(DateTime.now()),
      isSynced: const drift.Value(false),
    );

    await _database.updatePlayerRelationship(updated);
    await _syncService.syncAll();
  }

  // ── Watch Player Relationships (Stream) ───────────────────────────────────

  Stream<List<db.PlayerRelationship>> watchPlayerRelationships(
    String playerId,
  ) {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.playerRelationships)..where(
          (tbl) =>
              tbl.userId.equals(userId) &
              (tbl.player1Id.equals(playerId) | tbl.player2Id.equals(playerId)),
        ))
        .watch();
  }

  // ── Delete Player Relationship ────────────────────────────────────────────

  Future<void> deletePlayerRelationship(String id) async {
    await _database.deletePlayerRelationship(id);
    await _syncService.syncAll();
  }
}
