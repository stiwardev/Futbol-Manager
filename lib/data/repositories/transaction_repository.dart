import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class TransactionRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final SyncService _syncService;
  final _uuid = const Uuid();

  TransactionRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _firebaseService = firebaseService,
       _syncService = syncService;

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

    final transaction = db.TransactionsCompanion(
      id: drift.Value(transactionId),
      userId: drift.Value(userId),
      type: drift.Value(type),
      category: drift.Value(category),
      amount: drift.Value(amount),
      description: drift.Value(description),
      relatedEntityId: drift.Value(relatedEntityId),
      transactionDate: drift.Value(transactionDate ?? now),
      createdAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertTransaction(transaction);
    await _syncService.syncAll();

    return transactionId;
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
    final transfers = await getTransactionsByCategory('transfer');
    double net = 0;
    for (final tx in transfers) {
      net += tx.type == 'income' ? tx.amount : -tx.amount;
    }
    return net;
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
    await _syncService.syncAll();
  }
}
