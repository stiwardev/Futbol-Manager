import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class TrainingWeekRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final SyncService _syncService;
  final _uuid = const Uuid();

  TrainingWeekRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _firebaseService = firebaseService,
       _syncService = syncService;

  // ── Save Training Week ────────────────────────────────────────────────────

  Future<String> saveTrainingWeek({
    required String teamId,
    required int gameweek,
    required String trainingFocus,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    // Check if already exists
    final existing = await getTrainingWeek(teamId, gameweek);
    final now = DateTime.now();

    if (existing != null) {
      // Update existing
      await (_database.update(
        _database.trainingWeeks,
      )..where((t) => t.id.equals(existing.id))).write(
        db.TrainingWeeksCompanion(
          trainingFocus: drift.Value(trainingFocus),
          updatedAt: drift.Value(now),
          isSynced: const drift.Value(false),
        ),
      );
      await _syncService.syncAll();
      return existing.id;
    } else {
      // Create new
      final trainingWeekId = _uuid.v4();
      final trainingWeek = db.TrainingWeeksCompanion(
        id: drift.Value(trainingWeekId),
        teamId: drift.Value(teamId),
        userId: drift.Value(userId),
        gameweek: drift.Value(gameweek),
        trainingFocus: drift.Value(trainingFocus),
        applied: const drift.Value(false),
        createdAt: drift.Value(now),
        updatedAt: drift.Value(now),
        isSynced: const drift.Value(false),
      );

      await _database.into(_database.trainingWeeks).insert(trainingWeek);
      await _syncService.syncAll();
      return trainingWeekId;
    }
  }

  // ── Mark Training Applied ─────────────────────────────────────────────────

  Future<void> markTrainingApplied(String teamId, int gameweek) async {
    final existing = await getTrainingWeek(teamId, gameweek);
    if (existing == null) return;

    await (_database.update(
      _database.trainingWeeks,
    )..where((t) => t.id.equals(existing.id))).write(
      db.TrainingWeeksCompanion(
        applied: const drift.Value(true),
        appliedDate: drift.Value(DateTime.now()),
        updatedAt: drift.Value(DateTime.now()),
        isSynced: const drift.Value(false),
      ),
    );
    await _syncService.syncAll();
  }

  // ── Get Training Week ─────────────────────────────────────────────────────

  Future<db.TrainingWeek?> getTrainingWeek(String teamId, int gameweek) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return null;

    final results =
        await (_database.select(_database.trainingWeeks)
              ..where(
                (t) =>
                    t.userId.equals(userId) &
                    t.teamId.equals(teamId) &
                    t.gameweek.equals(gameweek),
              )
              ..limit(1))
            .get();

    return results.isNotEmpty ? results.first : null;
  }

  // ── Get All Training Weeks for Team ───────────────────────────────────────

  Future<List<db.TrainingWeek>> getTrainingWeeks(String teamId) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.trainingWeeks)
          ..where((t) => t.userId.equals(userId) & t.teamId.equals(teamId))
          ..orderBy([(t) => drift.OrderingTerm.asc(t.gameweek)]))
        .get();
  }

  // ── Get Training Weeks Map ────────────────────────────────────────────────

  Future<Map<int, db.TrainingWeek>> getTrainingWeeksMap(String teamId) async {
    final weeks = await getTrainingWeeks(teamId);
    return {for (var week in weeks) week.gameweek: week};
  }

  // ── Get Pending Training Weeks ────────────────────────────────────────────

  Future<List<db.TrainingWeek>> getPendingTrainingWeeks(String teamId) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.trainingWeeks)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.teamId.equals(teamId) &
                t.applied.equals(false),
          )
          ..orderBy([(t) => drift.OrderingTerm.asc(t.gameweek)]))
        .get();
  }

  // ── Delete Training Week ──────────────────────────────────────────────────

  Future<void> deleteTrainingWeek(String trainingWeekId) async {
    await (_database.delete(
      _database.trainingWeeks,
    )..where((t) => t.id.equals(trainingWeekId))).go();
    await _syncService.syncAll();
  }

  // ── Clear All Training Weeks ──────────────────────────────────────────────

  Future<void> clearAllTrainingWeeks(String teamId) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return;

    await (_database.delete(
      _database.trainingWeeks,
    )..where((t) => t.userId.equals(userId) & t.teamId.equals(teamId))).go();
    await _syncService.syncAll();
  }
}
