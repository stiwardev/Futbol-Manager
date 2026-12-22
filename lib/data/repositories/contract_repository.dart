import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../../core/concurrency/operation_lock.dart';
import '../../core/services/game_clock.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class ContractRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final _uuid = const Uuid();

  ContractRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
  }) : _database = database,
       _firebaseService = firebaseService;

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

    return contractId;
  }

  // ── Get Contract ──────────────────────────────────────────────────────────

  Future<db.Contract?> getContract(String id) async {
    return await _database.getContract(id);
  }

  // ── Get Contract By Player ────────────────────────────────────────────────

  /// RENEW-FIX: tolerante a duplicados legacy. Antes usaba getSingleOrNull,
  /// que LANZA si existen dos contratos activos para el mismo jugador (posible
  /// con datos creados antes de que renewContract fuera transaccional) → la
  /// renovación y cualquier lectura posterior fallaban permanentemente.
  /// Ahora devuelve el más reciente de forma determinista.
  Future<db.Contract?> getContractByPlayer(String playerId) async {
    final rows = await (_database.select(_database.contracts)..where(
          (tbl) => tbl.playerId.equals(playerId) & tbl.status.equals('active'),
        ))
        .get();
    if (rows.isEmpty) return null;
    rows.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return rows.first;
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

  /// CLOCK-FIX: el umbral se calcula sobre la FECHA DE JUEGO (GameClock:
  /// temporada simulada + jornada), no sobre DateTime.now() real. Los
  /// endDate de los contratos viven en calendario simulado ('2025-06-30'
  /// para la temporada '2024/2025'): compararlos contra el reloj real
  /// hacía que, tras avanzar una o dos temporadas simuladas, TODOS los
  /// contratos figurasen "por vencer" con días negativos.
  Future<List<db.Contract>> getExpiringContracts(int months) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    final threshold =
        (await _gameNow()).add(Duration(days: months * 30));
    final thresholdStr = threshold.toIso8601String().substring(0, 10);

    return await (_database.select(_database.contracts)..where(
          (tbl) =>
              tbl.userId.equals(userId) &
              tbl.status.equals('active') &
              tbl.endDate.isSmallerOrEqualValue(thresholdStr),
        ))
        .get();
  }

  /// Fecha "actual" del juego derivada del estado de la partida.
  Future<DateTime> _gameNow() async {
    try {
      final userId = _firebaseService.localUserId;
      if (userId != null) {
        final gs = await _database.getGameState(userId);
        return GameClock.now(
          currentSeason: gs?.currentSeason,
          currentGameweek: gs?.currentGameweek ?? 1,
        );
      }
    } catch (_) {
      // Sin estado legible → reloj real.
    }
    return DateTime.now();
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
  }

  // ── Renew Contract ────────────────────────────────────────────────────────

  /// RENEW-ATOMIC-FIX: expirar el contrato viejo y crear el nuevo ocurre en
  /// UNA transacción y bajo lock por jugador. Antes eran dos escrituras
  /// independientes sin lock ni atomicidad:
  ///  - un cierre/crash entre ambas dejaba al jugador SIN contrato activo;
  ///  - dos renovaciones concurrentes creaban DOS contratos activos, y
  ///    getContractByPlayer (getSingleOrNull) lanzaba ante duplicados →
  ///    renovaciones rotas permanentemente para ese jugador.
  Future<String> renewContract({
    required String playerId,
    required int salaryWeekly,
    required int durationYears,
    int bonusSignature = 0,
    int bonusPerformance = 0,
    int? releaseClause,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final newContractId = _uuid.v4();
    final now = DateTime.now();
    final startDate = now.toIso8601String().substring(0, 10);
    final endDate = now
        .add(Duration(days: durationYears * 365))
        .toIso8601String()
        .substring(0, 10);

    await operationLock.acquire('contract_renew_$playerId', () async {
      await _database.transaction(() async {
        // 1. Expirar TODOS los contratos activos previos del jugador (get() +
        //    bucle en vez de getSingleOrNull: si hay duplicados legacy se
        //    sanea aquí mismo en lugar de romper).
        final olds = await (_database.select(_database.contracts)..where(
              (tbl) =>
                  tbl.playerId.equals(playerId) & tbl.status.equals('active'),
            ))
            .get();
        for (final old in olds) {
          await (_database.update(_database.contracts)
                ..where((t) => t.id.equals(old.id)))
              .write(
                db.ContractsCompanion(
                  status: const drift.Value('expired'),
                  updatedAt: drift.Value(now),
                  isSynced: const drift.Value(false),
                ),
              );
        }

        // 2. Crear el nuevo contrato activo.
        await _database.insertContract(
          db.ContractsCompanion(
            id: drift.Value(newContractId),
            playerId: drift.Value(playerId),
            userId: drift.Value(userId),
            salaryWeekly: drift.Value(salaryWeekly),
            bonusSignature: drift.Value(bonusSignature),
            bonusPerformance: drift.Value(bonusPerformance.toString()),
            durationYears: drift.Value(durationYears),
            startDate: drift.Value(startDate),
            endDate: drift.Value(endDate),
            status: drift.Value('active'),
            releaseClause: drift.Value(releaseClause),
            createdAt: drift.Value(now),
            updatedAt: drift.Value(now),
            isSynced: const drift.Value(false),
          ),
        );
      });
    });

    return newContractId;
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
  }
}
