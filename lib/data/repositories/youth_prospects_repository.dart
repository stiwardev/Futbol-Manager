import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class YouthProspectsRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final SyncService _syncService;
  final _uuid = const Uuid();

  YouthProspectsRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _firebaseService = firebaseService,
       _syncService = syncService;

  // ── Create Youth Prospect ─────────────────────────────────────────────────

  Future<String> createYouthProspect({
    required String playerId,
    required int potentialRating,
    required int currentRating,
    int yearsInAcademy = 0,
    int? scoutRating,
    required String recruitmentSource,
    int? developmentSpeed,
    int promotionReadyPct = 0,
    // Nuevas características profesionales
    String? secondaryPosition,
    String? targetPosition,
    String? preferredFoot,
    int? height,
    String? personality,
    String? workRate,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final prospectId = _uuid.v4();
    final now = DateTime.now();

    final prospect = db.YouthProspectsCompanion(
      id: drift.Value(prospectId),
      playerId: drift.Value(playerId),
      userId: drift.Value(userId),
      potentialRating: drift.Value(potentialRating),
      currentRating: drift.Value(currentRating),
      yearsInAcademy: drift.Value(yearsInAcademy),
      scoutRating: drift.Value(scoutRating),
      recruitmentSource: drift.Value(recruitmentSource),
      developmentSpeed: drift.Value(developmentSpeed),
      promotionReadyPct: drift.Value(promotionReadyPct),
      // Nuevos campos
      secondaryPosition: drift.Value(secondaryPosition),
      targetPosition: drift.Value(targetPosition),
      preferredFoot: drift.Value(preferredFoot),
      height: drift.Value(height),
      personality: drift.Value(personality),
      workRate: drift.Value(workRate),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertYouthProspect(prospect);
    await _syncService.syncAll();

    return prospectId;
  }

  // ── Get Youth Prospect ────────────────────────────────────────────────────

  Future<db.YouthProspect?> getYouthProspect(String id) async {
    return await _database.getYouthProspect(id);
  }

  // ── Get Youth Prospect By Player ──────────────────────────────────────────

  Future<db.YouthProspect?> getYouthProspectByPlayer(String playerId) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return null;

    return await (_database.select(_database.youthProspects)..where(
          (tbl) => tbl.userId.equals(userId) & tbl.playerId.equals(playerId),
        ))
        .getSingleOrNull();
  }

  // ── Get All Youth Prospects ───────────────────────────────────────────────

  Future<List<db.YouthProspect>> getAllYouthProspects() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.youthProspects)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.potentialRating)]))
        .get();
  }

  // ── Get Top Prospects ─────────────────────────────────────────────────────

  Future<List<db.YouthProspect>> getTopProspects(int limit) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.youthProspects)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.potentialRating)])
          ..limit(limit))
        .get();
  }

  // ── Get Promotion Ready Prospects ─────────────────────────────────────────

  Future<List<db.YouthProspect>> getPromotionReadyProspects() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.youthProspects)..where(
          (tbl) =>
              tbl.userId.equals(userId) &
              tbl.promotionReadyPct.isBiggerOrEqualValue(80),
        ))
        .get();
  }

  // ── Update Youth Prospect ─────────────────────────────────────────────────

  Future<void> updateYouthProspect(
    String id, {
    int? potentialRating,
    int? currentRating,
    int? yearsInAcademy,
    int? scoutRating,
    String? recruitmentSource,
    int? developmentSpeed,
    int? promotionReadyPct,
    // Nuevas características (opcionales en update)
    String? secondaryPosition,
    String? targetPosition,
    String? preferredFoot,
    int? height,
    String? personality,
    String? workRate,
  }) async {
    final existing = await getYouthProspect(id);
    if (existing == null) throw Exception('Youth prospect not found');

    final updated = db.YouthProspectsCompanion(
      id: drift.Value(id),
      playerId: drift.Value(existing.playerId),
      userId: drift.Value(existing.userId),
      potentialRating: drift.Value(potentialRating ?? existing.potentialRating),
      currentRating: drift.Value(currentRating ?? existing.currentRating),
      yearsInAcademy: drift.Value(yearsInAcademy ?? existing.yearsInAcademy),
      scoutRating: drift.Value(scoutRating ?? existing.scoutRating),
      recruitmentSource: drift.Value(
        recruitmentSource ?? existing.recruitmentSource,
      ),
      developmentSpeed: drift.Value(
        developmentSpeed ?? existing.developmentSpeed,
      ),
      promotionReadyPct: drift.Value(
        promotionReadyPct ?? existing.promotionReadyPct,
      ),
      // Nuevos campos (mantener valores existentes si no se proporcionan)
      secondaryPosition: drift.Value(
        secondaryPosition ?? existing.secondaryPosition,
      ),
      targetPosition: drift.Value(targetPosition ?? existing.targetPosition),
      preferredFoot: drift.Value(preferredFoot ?? existing.preferredFoot),
      height: drift.Value(height ?? existing.height),
      personality: drift.Value(personality ?? existing.personality),
      workRate: drift.Value(workRate ?? existing.workRate),
      createdAt: drift.Value(existing.createdAt),
      updatedAt: drift.Value(DateTime.now()),
      isSynced: const drift.Value(false),
    );

    await _database.updateYouthProspect(updated);
    await _syncService.syncAll();
  }

  // ── Update Development Progress ───────────────────────────────────────────

  Future<void> updateDevelopmentProgress(String id, int progress) async {
    final existing = await getYouthProspect(id);
    if (existing == null) throw Exception('Youth prospect not found');

    final newRating = existing.currentRating + (progress ~/ 10);
    final promotionReady = ((newRating / existing.potentialRating) * 100).clamp(
      0.0,
      100.0,
    );

    await updateYouthProspect(
      id,
      currentRating: newRating,
      promotionReadyPct: promotionReady.round(),
    );
  }

  // ── Watch Youth Prospects (Stream) ────────────────────────────────────────

  Stream<List<db.YouthProspect>> watchYouthProspects() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.youthProspects)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.potentialRating)]))
        .watch();
  }

  // ── Delete Youth Prospect ─────────────────────────────────────────────────

  Future<void> deleteYouthProspect(String id) async {
    await _database.deleteYouthProspect(id);
    await _syncService.syncAll();
  }
}
