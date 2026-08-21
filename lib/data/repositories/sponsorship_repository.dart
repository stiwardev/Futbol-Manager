import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';
import '../local/database.dart' as db;
import '../sync/sync_service.dart';

/// Repository for managing team sponsorships
class SponsorshipRepository {
  final db.AppDatabase _database;
  final SyncService? _syncService;

  SponsorshipRepository({
    required db.AppDatabase database,
    SyncService? syncService,
  }) : _database = database,
       _syncService = syncService {
    if (kDebugMode) {
      debugPrint('✓ SponsorshipRepository initialized');
    }
  }

  // ── Create ─────────────────────────────────────────────────────────────────

  Future<void> createSponsorship(db.SponsorshipsCompanion sponsorship) async {
    await _database.into(_database.sponsorships).insert(sponsorship);
    await _syncIfAvailable();
  }

  // ── Read ───────────────────────────────────────────────────────────────────

  Future<db.Sponsorship?> getSponsorship(String id) async {
    return await (_database.select(
      _database.sponsorships,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<List<db.Sponsorship>> getSponsorshipsByTeam(String teamId) async {
    return await (_database.select(
      _database.sponsorships,
    )..where((t) => t.teamId.equals(teamId))).get();
  }

  Future<List<db.Sponsorship>> getActiveSponsorships(String teamId) async {
    return await (_database.select(
      _database.sponsorships,
    )..where((t) => t.teamId.equals(teamId) & t.status.equals('active'))).get();
  }

  Future<List<db.Sponsorship>> getAllSponsorships() async {
    return await _database.select(_database.sponsorships).get();
  }

  Stream<List<db.Sponsorship>> watchSponsorshipsByTeam(String teamId) {
    return (_database.select(
      _database.sponsorships,
    )..where((t) => t.teamId.equals(teamId))).watch();
  }

  // ── Update ─────────────────────────────────────────────────────────────────

  Future<void> updateSponsorship(
    String id, {
    String? status,
    String? currentSeason,
    bool? bonusEarned,
  }) async {
    final existing = await getSponsorship(id);
    if (existing == null) throw Exception('Sponsorship not found');

    final updated = db.SponsorshipsCompanion(
      id: drift.Value(id),
      teamId: drift.Value(existing.teamId),
      sponsorType: drift.Value(existing.sponsorType),
      sponsorName: drift.Value(existing.sponsorName),
      annualIncome: drift.Value(existing.annualIncome),
      startSeason: drift.Value(existing.startSeason),
      endSeason: drift.Value(existing.endSeason),
      currentSeason: drift.Value(currentSeason ?? existing.currentSeason),
      durationYears: drift.Value(existing.durationYears),
      status: drift.Value(status ?? existing.status),
      bonusCondition: drift.Value(existing.bonusCondition),
      bonusAmount: drift.Value(existing.bonusAmount),
      bonusEarned: drift.Value(bonusEarned ?? existing.bonusEarned),
      userId: drift.Value(existing.userId),
      isSynced: const drift.Value(false),
      createdAt: drift.Value(existing.createdAt),
      updatedAt: drift.Value(DateTime.now()),
    );

    // R1-FIX: replace() reseteaba a default las columnas ausentes; write()
    // solo actualiza las presentes (isSynced, updatedAt, etc. se conservan).
    await (_database.update(
      _database.sponsorships,
    )..where((t) => t.id.equals(id))).write(updated);
    await _syncIfAvailable();
  }

  // ── Delete ─────────────────────────────────────────────────────────────────

  Future<void> deleteSponsorship(String id) async {
    await (_database.delete(
      _database.sponsorships,
    )..where((t) => t.id.equals(id))).go();
    await _syncIfAvailable();
  }

  Future<void> deleteSponsorshipsByTeam(String teamId) async {
    await (_database.delete(
      _database.sponsorships,
    )..where((t) => t.teamId.equals(teamId))).go();
    await _syncIfAvailable();
  }

  // ── Sync ───────────────────────────────────────────────────────────────────

  Future<void> _syncIfAvailable() async {
    if (_syncService != null) {
      await _syncService.syncAll();
    }
  }

  Future<db.Sponsorship?> getUnsyncedSponsorship() =>
      (_database.select(_database.sponsorships)
            ..where((t) => t.isSynced.equals(false))
            ..limit(1))
          .getSingleOrNull();

  Future<void> markSponsorshipSynced(String id) async {
    await (_database.update(_database.sponsorships)
          ..where((t) => t.id.equals(id)))
        .write(const db.SponsorshipsCompanion(isSynced: drift.Value(true)));
  }
}
