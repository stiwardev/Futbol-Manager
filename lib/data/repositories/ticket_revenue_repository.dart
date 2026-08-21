import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';
import '../local/database.dart' as db;
import '../sync/sync_service.dart';

/// Repository for managing ticket revenue configurations per team
class TicketRevenueRepository {
  final db.AppDatabase _database;
  final SyncService? _syncService;

  TicketRevenueRepository({
    required db.AppDatabase database,
    SyncService? syncService,
  }) : _database = database,
       _syncService = syncService {
    if (kDebugMode) {
      debugPrint('✓ TicketRevenueRepository initialized');
    }
  }

  // ── Create ─────────────────────────────────────────────────────────────────

  Future<void> createTicketRevenueConfig(
    db.TicketRevenueConfigsCompanion config,
  ) async {
    await _database.into(_database.ticketRevenueConfigs).insert(config);
    await _syncIfAvailable();
  }

  // ── Read ───────────────────────────────────────────────────────────────────

  Future<db.TicketRevenueConfig?> getTicketRevenueConfig(String id) async {
    return await (_database.select(
      _database.ticketRevenueConfigs,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<db.TicketRevenueConfig?> getConfigByTeam(String teamId) async {
    return await (_database.select(_database.ticketRevenueConfigs)
          ..where((t) => t.teamId.equals(teamId))
          ..limit(1))
        .getSingleOrNull();
  }

  Future<List<db.TicketRevenueConfig>> getAllConfigs() async {
    return await _database.select(_database.ticketRevenueConfigs).get();
  }

  Stream<db.TicketRevenueConfig?> watchConfigByTeam(String teamId) {
    return (_database.select(_database.ticketRevenueConfigs)
          ..where((t) => t.teamId.equals(teamId))
          ..limit(1))
        .watchSingleOrNull();
  }

  // ── Update ─────────────────────────────────────────────────────────────────

  Future<void> updateTicketRevenueConfig(
    String id, {
    int? stadiumCapacity,
    int? baseTicketPrice,
    double? popularityFactor,
    double? avgAttendanceRate,
  }) async {
    final existing = await getTicketRevenueConfig(id);
    if (existing == null) throw Exception('TicketRevenueConfig not found');

    final updated = db.TicketRevenueConfigsCompanion(
      id: drift.Value(id),
      teamId: drift.Value(existing.teamId),
      stadiumCapacity: drift.Value(stadiumCapacity ?? existing.stadiumCapacity),
      baseTicketPrice: drift.Value(baseTicketPrice ?? existing.baseTicketPrice),
      popularityFactor: drift.Value(
        popularityFactor ?? existing.popularityFactor,
      ),
      avgAttendanceRate: drift.Value(
        avgAttendanceRate ?? existing.avgAttendanceRate,
      ),
      userId: drift.Value(existing.userId),
      isSynced: const drift.Value(false),
      createdAt: drift.Value(existing.createdAt),
      updatedAt: drift.Value(DateTime.now()),
    );

    // R1-FIX: replace() reseteaba a default las columnas ausentes; write()
    // solo actualiza las presentes.
    await (_database.update(
      _database.ticketRevenueConfigs,
    )..where((t) => t.id.equals(id))).write(updated);
    await _syncIfAvailable();
  }

  Future<void> updateAttendanceRate(
    String teamId,
    double attendanceRate,
  ) async {
    final existing = await getConfigByTeam(teamId);
    if (existing == null) return;

    await updateTicketRevenueConfig(
      existing.id,
      avgAttendanceRate: attendanceRate,
    );
  }

  // ── Delete ─────────────────────────────────────────────────────────────────

  Future<void> deleteTicketRevenueConfig(String id) async {
    await (_database.delete(
      _database.ticketRevenueConfigs,
    )..where((t) => t.id.equals(id))).go();
    await _syncIfAvailable();
  }

  Future<void> deleteConfigByTeam(String teamId) async {
    await (_database.delete(
      _database.ticketRevenueConfigs,
    )..where((t) => t.teamId.equals(teamId))).go();
    await _syncIfAvailable();
  }

  // ── Sync ───────────────────────────────────────────────────────────────────

  Future<void> _syncIfAvailable() async {
    if (_syncService != null) {
      await _syncService.syncAll();
    }
  }

  Future<db.TicketRevenueConfig?> getUnsyncedConfig() =>
      (_database.select(_database.ticketRevenueConfigs)
            ..where((t) => t.isSynced.equals(false))
            ..limit(1))
          .getSingleOrNull();

  Future<void> markConfigSynced(String id) async {
    await (_database.update(
      _database.ticketRevenueConfigs,
    )..where((t) => t.id.equals(id))).write(
      const db.TicketRevenueConfigsCompanion(isSynced: drift.Value(true)),
    );
  }
}
