import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';

class PlayerRelationshipsRepository {
  final db.AppDatabase database;
  final FirebaseService firebaseService;
  final SyncService syncService;
  final _uuid = const Uuid();

  PlayerRelationshipsRepository({
    required this.database,
    required this.firebaseService,
    required this.syncService,
  });

  // ── Watch All Relationships ─────────────────────────────────────────────

  Stream<List<db.PlayerRelationship>> watchPlayerRelationships() {
    return database.select(database.playerRelationships).watch();
  }

  // ── Watch Relationships for a Player ────────────────────────────────────

  Stream<List<db.PlayerRelationship>> watchRelationshipsForPlayer(
    String playerId,
  ) {
    return (database.select(
      database.playerRelationships,
    )..where((r) => r.player1Id.equals(playerId))).watch();
  }

  // ── Get Relationship between two players ────────────────────────────────

  Future<db.PlayerRelationship?> getRelationship(
    String playerId,
    String targetPlayerId,
  ) async {
    return (database.select(database.playerRelationships)..where(
          (r) =>
              r.player1Id.equals(playerId) & r.player2Id.equals(targetPlayerId),
        ))
        .getSingleOrNull();
  }

  // ── Get All Relationships for Player ────────────────────────────────────

  Future<List<db.PlayerRelationship>> getRelationshipsForPlayer(
    String playerId,
  ) async {
    return (database.select(
      database.playerRelationships,
    )..where((r) => r.player1Id.equals(playerId))).get();
  }

  // ── Create or Update Relationship ───────────────────────────────────────

  Future<void> upsertRelationship(db.PlayerRelationshipsCompanion data) async {
    await database
        .into(database.playerRelationships)
        .insertOnConflictUpdate(data);
    await syncService.syncAll();
  }

  // ── Update Relationship Level ───────────────────────────────────────────

  Future<void> updateRelationshipLevel(
    String relationshipId,
    int newLevel,
  ) async {
    await (database.update(
      database.playerRelationships,
    )..where((r) => r.id.equals(relationshipId))).write(
      db.PlayerRelationshipsCompanion(
        strength: Value(newLevel),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await syncService.syncAll();
  }

  // ── Improve Relationship (Training Together, etc) ───────────────────────

  Future<void> improveRelationship(
    String playerId,
    String targetPlayerId,
    int amount,
  ) async {
    final existing = await getRelationship(playerId, targetPlayerId);

    if (existing != null) {
      final newLevel = (existing.strength + amount).clamp(0, 100);
      await updateRelationshipLevel(existing.id, newLevel);
    } else {
      // Create new relationship
      // DAT-10-FIX: userId real y UUID (antes 'default_user' hardcodeado →
      // las relaciones eran invisibles para el resto de repos que filtran por
      // localUserId, y el id por epochMs podía colisionar).
      final newId = _uuid.v4();
      await upsertRelationship(
        db.PlayerRelationshipsCompanion.insert(
          id: newId,
          player1Id: playerId,
          player2Id: targetPlayerId,
          userId: firebaseService.localUserId ?? 'default_user',
          strength: Value(amount.clamp(0, 100)),
          relationshipType: 'neutral',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
    }
  }

  // ── Worsen Relationship (Conflict, etc) ─────────────────────────────────

  Future<void> worsenRelationship(
    String playerId,
    String targetPlayerId,
    int amount,
  ) async {
    await improveRelationship(playerId, targetPlayerId, -amount);
  }

  // ── Get Team Chemistry Score ────────────────────────────────────────────

  Future<double> getTeamChemistryScore() async {
    final allRelationships = await database
        .select(database.playerRelationships)
        .get();

    if (allRelationships.isEmpty) return 50.0;

    final sum = allRelationships.fold<int>(0, (sum, rel) => sum + rel.strength);

    return (sum / allRelationships.length).clamp(0.0, 100.0);
  }

  // ── Get Best Friends (Top 5 relationships) ──────────────────────────────

  Future<List<db.PlayerRelationship>> getBestFriends(String playerId) async {
    return (database.select(database.playerRelationships)
          ..where((r) => r.player1Id.equals(playerId))
          ..orderBy([(r) => OrderingTerm.desc(r.strength)])
          ..limit(5))
        .get();
  }

  // ── Get Rivals (Bottom 5 relationships) ─────────────────────────────────

  Future<List<db.PlayerRelationship>> getRivals(String playerId) async {
    return (database.select(database.playerRelationships)
          ..where((r) => r.player1Id.equals(playerId))
          ..orderBy([(r) => OrderingTerm.asc(r.strength)])
          ..limit(5))
        .get();
  }

  // ── Delete Relationship ─────────────────────────────────────────────────

  Future<void> deleteRelationship(String relationshipId) async {
    await (database.delete(
      database.playerRelationships,
    )..where((r) => r.id.equals(relationshipId))).go();
  }

  // ── Delete All Relationships for Player ─────────────────────────────────

  Future<void> deleteAllRelationshipsForPlayer(String playerId) async {
    await (database.delete(
      database.playerRelationships,
    )..where((r) => r.player1Id.equals(playerId))).go();
  }
}
