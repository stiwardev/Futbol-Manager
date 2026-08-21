import '../../core/services/game_clock.dart';
import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'transaction_repository.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';
import '../../core/concurrency/operation_lock.dart';

class ObjectivesRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final SyncService _syncService;
  final TransactionRepository _transactionRepository;
  final _uuid = const Uuid();

  ObjectivesRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
    TransactionRepository? transactionRepository,
  }) : _database = database,
       _firebaseService = firebaseService,
       _syncService = syncService,
       _transactionRepository = transactionRepository ??
           TransactionRepository(
             database: database,
             firebaseService: firebaseService,
             syncService: syncService,
           );

  // ── Create Objective ──────────────────────────────────────────────────────

  Future<String> createObjective({
    required String objectiveType,
    required String title,
    required String description,
    required int targetValue,
    int currentValue = 0,
    double progressPct = 0.0,
    int priority = 1,
    String status = 'in_progress',
    required String reward,
    DateTime? deadline,
    required String season,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final objectiveId = _uuid.v4();
    final now = DateTime.now();

    final objective = db.ObjectivesCompanion(
      id: drift.Value(objectiveId),
      userId: drift.Value(userId),
      objectiveType: drift.Value(objectiveType),
      title: drift.Value(title),
      description: drift.Value(description),
      targetValue: drift.Value(targetValue),
      currentValue: drift.Value(currentValue),
      progressPct: drift.Value(progressPct),
      priority: drift.Value(priority),
      status: drift.Value(status),
      reward: drift.Value(reward),
      deadline: drift.Value(deadline),
      season: drift.Value(season),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertObjective(objective);
    await _syncService.syncAll();

    return objectiveId;
  }

  // ── Get Objective ─────────────────────────────────────────────────────────

  Future<db.Objective?> getObjective(String id) async {
    return await _database.getObjective(id);
  }

  // ── Get All Objectives ────────────────────────────────────────────────────

  Future<List<db.Objective>> getAllObjectives() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.objectives)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.priority)]))
        .get();
  }

  // ── Get Active Objectives ─────────────────────────────────────────────────

  Future<List<db.Objective>> getActiveObjectives() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.objectives)..where(
          (tbl) => tbl.userId.equals(userId) & tbl.status.equals('in_progress'),
        ))
        .get();
  }

  // ── Get Objectives By Type ────────────────────────────────────────────────

  Future<List<db.Objective>> getObjectivesByType(String objectiveType) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.objectives)..where(
          (tbl) =>
              tbl.userId.equals(userId) &
              tbl.objectiveType.equals(objectiveType),
        ))
        .get();
  }

  // ── Get Objectives By Season ─────────────────────────────────────────────

  Future<List<db.Objective>> getObjectivesBySeason(String season) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.objectives)
          ..where(
            (tbl) => tbl.userId.equals(userId) & tbl.season.equals(season),
          )
          ..orderBy([(t) => drift.OrderingTerm.desc(t.priority)]))
        .get();
  }

  // ── Update Objective ──────────────────────────────────────────────────────

  Future<void> updateObjective(
    String id, {
    String? title,
    String? description,
    int? targetValue,
    int? currentValue,
    double? progressPct,
    int? priority,
    String? status,
    String? reward,
    DateTime? deadline,
  }) async {
    final existing = await getObjective(id);
    if (existing == null) throw Exception('Objective not found');

    final updated = db.ObjectivesCompanion(
      id: drift.Value(id),
      userId: drift.Value(existing.userId),
      objectiveType: drift.Value(existing.objectiveType),
      title: drift.Value(title ?? existing.title),
      description: drift.Value(description ?? existing.description),
      targetValue: drift.Value(targetValue ?? existing.targetValue),
      currentValue: drift.Value(currentValue ?? existing.currentValue),
      progressPct: drift.Value(progressPct ?? existing.progressPct),
      priority: drift.Value(priority ?? existing.priority),
      status: drift.Value(status ?? existing.status),
      reward: drift.Value(reward ?? existing.reward),
      deadline: drift.Value(deadline ?? existing.deadline),
      createdAt: drift.Value(existing.createdAt),
      updatedAt: drift.Value(DateTime.now()),
      isSynced: const drift.Value(false),
    );

    await _database.updateObjective(updated);
    await _syncService.syncAll();
  }

  // ── Update Progress ───────────────────────────────────────────────────────

  Future<void> updateProgress(String id, int currentValue) async {
    final existing = await getObjective(id);
    if (existing == null) throw Exception('Objective not found');

    // OBJ-FIX: guard contra targetValue null/<= 0 → NaN en progressPct.
    final target = existing.targetValue ?? 0;
    final progressPct = target > 0
        ? ((currentValue / target) * 100).clamp(0.0, 100.0)
        : 0.0;
    final status = progressPct >= 100 ? 'completed' : 'in_progress';

    await updateObjective(
      id,
      currentValue: currentValue,
      progressPct: progressPct,
      status: status,
    );
  }

  // ── Complete Objective ────────────────────────────────────────────────────

  Future<void> completeObjective(String id) async {
    await updateObjective(id, status: 'completed', progressPct: 100);
  }

  // ── Fail Objective ────────────────────────────────────────────────────────

  Future<void> failObjective(String id) async {
    await updateObjective(id, status: 'failed');
  }

  // ── Watch Objectives (Stream) ─────────────────────────────────────────────

  Stream<List<db.Objective>> watchObjectives() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.objectives)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.priority)]))
        .watch();
  }

  // ── Delete Objective ──────────────────────────────────────────────────────

  Future<void> deleteObjective(String id) async {
    await _database.deleteObjective(id);
    await _syncService.syncAll();
  }

  // ── Delete Objectives By Season ──────────────────────────────────────────

  Future<void> deleteObjectivesBySeason(String season) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return;

    await (_database.delete(_database.objectives)..where(
          (tbl) => tbl.userId.equals(userId) & tbl.season.equals(season),
        ))
        .go();
    await _syncService.syncAll();
  }

  // ── Claim Reward ───────────────────────────────────────────────────────────

  Future<int> claimReward(String objectiveId) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    // FIX-AUDIT-RELOJ: asiento contable fechado con la FECHA DEL JUEGO.
    final gsRow = await (_database.select(_database.gameStates)
          ..where((tbl) => tbl.userId.equals(userId))
          ..limit(1))
        .getSingleOrNull();
    final gameNow = GameClock.now(
      currentSeason: gsRow?.currentSeason,
      currentGameweek: gsRow?.currentGameweek ?? 1,
    );

    // DAT-09-FIX: check+flag+fondos atómicos bajo lock y transacción (antes
    // eran 3 escrituras separadas sin lock → una doble invocación concedía la
    // recompensa dos veces).
    return await operationLock.acquire(
      'objective_reward_$objectiveId',
      () async {
        final rewardAmount = await _database.transaction(() async {
          // Get the objective (re-leído dentro del lock/transacción)
          final objective =
              await (_database.select(_database.objectives)..where(
                    (tbl) =>
                        tbl.id.equals(objectiveId) &
                        tbl.userId.equals(userId),
                  ))
                  .getSingleOrNull();

          if (objective == null) throw Exception('Objective not found');
          if (objective.status != 'completed') {
            throw Exception('Objective not completed');
          }
          if (objective.rewardClaimed) {
            throw Exception('Reward already claimed');
          }

          // Parse reward amount (format: "€XXM bonus" o "+$XXM bonus")
          final rewardText = objective.reward ?? '';
          // GEN-FIX (moneda): acepta '€' (nuevo) y '$' (objetivos antiguos).
          final regex = RegExp(r'[€$](\d+(?:\.\d+)?)([MK]?)');
          final match = regex.firstMatch(rewardText);

          int rewardAmount = 0;
          if (match != null) {
            final value = double.parse(match.group(1) ?? '0');
            final unit = match.group(2);
            // UNIDADES-FIX: el ledger de Finanzas/getBalance() trabaja en
            // MILLONES (€2.5M → 3 redondeado hacia arriba; €800K → 1). Antes se
            // convertía a euros crudos y el ledger quedaba corrupto.
            if (unit == 'M') {
              rewardAmount = value.ceil();
            } else if (unit == 'K') {
              rewardAmount = (value / 1000).ceil();
            } else {
              rewardAmount = value.ceil();
            }
          }

          // Mark reward as claimed
          await (_database.update(
            _database.objectives,
          )..where((tbl) => tbl.id.equals(objectiveId))).write(
            db.ObjectivesCompanion(
              rewardClaimed: const drift.Value(true),
              updatedAt: drift.Value(DateTime.now()),
            ),
          );

          // Update club budget (lectura fresca dentro de la transacción)
          final gameState =
              await (_database.select(_database.gameStates)
                    ..where((tbl) => tbl.userId.equals(userId))
                    ..limit(1))
                  .getSingleOrNull();

          if (gameState != null) {
            // rewardAmount ya está en millones enteros.
            final fundsToAdd = rewardAmount;
            final newBudget = gameState.fundsMillions + fundsToAdd;
            await (_database.update(
              _database.gameStates,
            )..where((tbl) => tbl.id.equals(gameState.id))).write(
              db.GameStatesCompanion(
                fundsMillions: drift.Value(newBudget),
                updatedAt: drift.Value(DateTime.now()),
                isSynced: const drift.Value(false),
                version: drift.Value(gameState.version + 1),
              ),
            );
          }

          return rewardAmount;
        });

        // FIN-09-FIX: asiento contable del premio (antes el ingreso era
        // invisible en Finanzas y el histórico no cuadraba con los fondos).
        if (rewardAmount > 0) {
          await _transactionRepository.createTransaction(
            type: 'income',
            category: 'objectives',
            amount: rewardAmount.toDouble(),
            description: 'Recompensa de objetivo',
            transactionDate: gameNow,
          );
        }

        return rewardAmount;
      },
    ).then((rewardAmount) async {
      await _syncService.syncAll();
      return rewardAmount;
    });
  }
}
