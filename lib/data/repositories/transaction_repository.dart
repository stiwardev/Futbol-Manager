import 'transfer_ledger.dart';
import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

import '../../core/services/game_clock.dart';

class TransactionRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final _uuid = const Uuid();

  TransactionRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
  }) : _database = database,
       _firebaseService = firebaseService;

  // ── Create Transaction ────────────────────────────────────────────────────

  Future<String> createTransaction({
    required String type,
    required String category,
    required double amount,
    required String description,
    String? relatedEntityId,
    DateTime? transactionDate,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final transactionId = _uuid.v4();
    final now = DateTime.now();

    // CLOCK-FIX (FIX-AUDIT-RELOJ): sin fecha explícita, usar la FECHA DE
    // JUEGO derivada de la partida (temporada simulada + jornada), NO el
    // reloj real del dispositivo. Antes el default era DateTime.now(): la
    // mitad del ledger quedaba en 2026 real y la otra mitad en la temporada
    // simulada → gráfico mensual y filtros de Finanzas incoherentes.
    // Si aún no hay partida, se cae al reloj real (comportamiento previo).
    final effectiveDate = transactionDate ?? await _gameNow();

    final transaction = db.TransactionsCompanion(
      id: drift.Value(transactionId),
      userId: drift.Value(userId),
      type: drift.Value(type),
      category: drift.Value(category),
      amount: drift.Value(amount),
      description: drift.Value(description),
      relatedEntityId: drift.Value(relatedEntityId),
      transactionDate: drift.Value(effectiveDate),
      createdAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertTransaction(transaction);

    return transactionId;
  }

  /// Fecha "actual" del juego leída del estado de la partida. Una sola
  /// consulta; usada como default de [createTransaction].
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

  // ── Get Transaction ───────────────────────────────────────────────────────

  Future<db.Transaction?> getTransaction(String id) async {
    return await _database.getTransaction(id);
  }

  // ── Get All Transactions ──────────────────────────────────────────────────

  Future<List<db.Transaction>> getAllTransactions() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.transactions)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.transactionDate)]))
        .get();
  }

  // ── Get Transactions By Type ──────────────────────────────────────────────

  Future<List<db.Transaction>> getTransactionsByType(String type) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.transactions)
          ..where((tbl) => tbl.userId.equals(userId) & tbl.type.equals(type))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.transactionDate)]))
        .get();
  }

  // ── Get Transactions By Category ──────────────────────────────────────────

  Future<List<db.Transaction>> getTransactionsByCategory(
    String category,
  ) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.transactions)
          ..where(
            (tbl) => tbl.userId.equals(userId) & tbl.category.equals(category),
          )
          ..orderBy([(t) => drift.OrderingTerm.desc(t.transactionDate)]))
        .get();
  }

  // ── Get Total Income ──────────────────────────────────────────────────────

  Future<double> getTotalIncome() async {
    final transactions = await getTransactionsByType('income');
    return transactions.fold<double>(0.0, (sum, tx) => sum + tx.amount);
  }

  // ── Get Total Expenses ────────────────────────────────────────────────────────────

  Future<double> getTotalExpenses() async {
    final transactions = await getTransactionsByType('expense');
    return transactions.fold<double>(0.0, (sum, tx) => sum + tx.amount);
  }

  // ── Get Balance ───────────────────────────────────────────────────────────

  Future<double> getBalance() async {
    final income = await getTotalIncome();
    final expenses = await getTotalExpenses();
    return income - expenses;
  }

  // ── Get Net Transfer Balance ──────────────────────────────────────────────
  /// Balance neto SOLO de transferencias (ingresos por ventas − gastos por
  /// fichajes). Los objetivos financieros lo usan para evaluar si el club
  /// gestionó bien el mercado ("balance de transferencias positivo"), en vez
  /// del balance acumulado total que casi siempre es positivo.
  Future<double> getNetTransferBalance() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return 0;
    final rows =
        await (_database.select(_database.transactions)..where(
              (t) =>
                  t.userId.equals(userId) & t.category.isIn(transferCategories),
            ))
            .get();
    return TransferLedger(rows).net;
  }
  // ── Get Recent Transactions ──────────────────────────────────────────────

  Future<List<db.Transaction>> getRecentTransactions(int limit) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.transactions)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.transactionDate)])
          ..limit(limit))
        .get();
  }

  // ── Watch Transactions (Stream) ───────────────────────────────────────────

  Stream<List<db.Transaction>> watchTransactions() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.transactions)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.transactionDate)]))
        .watch();
  }

  // ── Delete Transaction ────────────────────────────────────────────────────

  Future<void> deleteTransaction(String id) async {
    await _database.deleteTransaction(id);
  }
}
