import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class ContractRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final SyncService _syncService;
  final _uuid = const Uuid();

  ContractRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _firebaseService = firebaseService,
       _syncService = syncService;

  // ── Create Contract ───────────────────────────────────────────────────────

  Future<String> createContract({
    required String playerId,
    required int salaryWeekly,
    int bonusSignature = 0,
    int bonusPerformance = 0,
    required int durationYears,
    required String startDate,
    required String endDate,
    String status = 'active',
    int? releaseClause,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final contractId = _uuid.v4();
    final now = DateTime.now();

    final contract = db.ContractsCompanion(
      id: drift.Value(contractId),
      playerId: drift.Value(playerId),
      userId: drift.Value(userId),
      salaryWeekly: drift.Value(salaryWeekly),
      bonusSignature: drift.Value(bonusSignature),
      bonusPerformance: drift.Value(bonusPerformance.toString()),
      durationYears: drift.Value(durationYears),
      startDate: drift.Value(startDate),
      endDate: drift.Value(endDate),
      status: drift.Value(status),
      releaseClause: drift.Value(releaseClause),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertContract(contract);
    await _syncService.syncAll();

    return contractId;
  }

  // ── Get Contract ──────────────────────────────────────────────────────────

  Future<db.Contract?> getContract(String id) async {
    return await _database.getContract(id);
  }

  // ── Get Contract By Player ────────────────────────────────────────────────

  Future<db.Contract?> getContractByPlayer(String playerId) async {
    return await (_database.select(_database.contracts)..where(
          (tbl) => tbl.playerId.equals(playerId) & tbl.status.equals('active'),
        ))
        .getSingleOrNull();
  }

  // ── Get All Contracts ─────────────────────────────────────────────────────

  Future<List<db.Contract>> getAllContracts() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(
      _database.contracts,
    )..where((tbl) => tbl.userId.equals(userId))).get();
  }

  // ── Get Active Contracts ──────────────────────────────────────────────────

  Future<List<db.Contract>> getActiveContracts() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.contracts)..where(
          (tbl) => tbl.userId.equals(userId) & tbl.status.equals('active'),
        ))
        .get();
  }

  // ── Get Expiring Contracts ────────────────────────────────────────────────

  Future<List<db.Contract>> getExpiringContracts(int months) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    final threshold = DateTime.now().add(Duration(days: months * 30));
    final thresholdStr = threshold.toIso8601String().substring(0, 10);

    return await (_database.select(_database.contracts)..where(
          (tbl) =>
              tbl.userId.equals(userId) &
              tbl.status.equals('active') &
              tbl.endDate.isSmallerOrEqualValue(thresholdStr),
        ))
        .get();
  }

  // ── Update Contract ───────────────────────────────────────────────────────

  Future<void> updateContract(
    String id, {
    int? salaryWeekly,
    int? bonusSignature,
    int? bonusPerformance,
    int? durationYears,
    String? startDate,
    String? endDate,
    String? status,
    int? releaseClause,
  }) async {
    final existing = await getContract(id);
    if (existing == null) throw Exception('Contract not found');

    final updated = db.ContractsCompanion(
      id: drift.Value(id),
      playerId: drift.Value(existing.playerId),
      userId: drift.Value(existing.userId),
      salaryWeekly: drift.Value(salaryWeekly ?? existing.salaryWeekly),
      bonusSignature: drift.Value(bonusSignature ?? existing.bonusSignature),
      bonusPerformance: drift.Value(
        bonusPerformance != null
            ? bonusPerformance.toString()
            : existing.bonusPerformance,
      ),
      durationYears: drift.Value(durationYears ?? existing.durationYears),
      startDate: drift.Value(startDate ?? existing.startDate),
      endDate: drift.Value(endDate ?? existing.endDate),
      status: drift.Value(status ?? existing.status),
      releaseClause: drift.Value(releaseClause ?? existing.releaseClause),
      createdAt: drift.Value(existing.createdAt),
      updatedAt: drift.Value(DateTime.now()),
      isSynced: const drift.Value(false),
    );

    await _database.updateContract(updated);
    await _syncService.syncAll();
  }

  // ── Renew Contract ────────────────────────────────────────────────────────

  Future<String> renewContract({
    required String playerId,
    required int salaryWeekly,
    required int durationYears,
    int bonusSignature = 0,
    int bonusPerformance = 0,
    int? releaseClause,
  }) async {
    // Terminate old contract
    final oldContract = await getContractByPlayer(playerId);
    if (oldContract != null) {
      await updateContract(oldContract.id, status: 'expired');
    }

    // Create new contract
    final now = DateTime.now();
    final startDate = now.toIso8601String().substring(0, 10);
    final endDate = now
        .add(Duration(days: durationYears * 365))
        .toIso8601String()
        .substring(0, 10);

    return await createContract(
      playerId: playerId,
      salaryWeekly: salaryWeekly,
      bonusSignature: bonusSignature,
      bonusPerformance: bonusPerformance,
      durationYears: durationYears,
      startDate: startDate,
      endDate: endDate,
      releaseClause: releaseClause,
    );
  }

  // ── Terminate Contract ────────────────────────────────────────────────────

  Future<void> terminateContract(String id) async {
    await updateContract(id, status: 'terminated');
  }

  // ── Watch Contracts (Stream) ──────────────────────────────────────────────

  Stream<List<db.Contract>> watchContracts() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(
      _database.contracts,
    )..where((tbl) => tbl.userId.equals(userId))).watch();
  }

  // ── Delete Contract ───────────────────────────────────────────────────────

  Future<void> deleteContract(String id) async {
    await _database.deleteContract(id);
    await _syncService.syncAll();
  }
}
