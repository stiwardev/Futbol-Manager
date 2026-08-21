import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class CompetitionRepository {
  final db.AppDatabase _database;
  final SyncService _syncService;
  final _uuid = const Uuid();

  CompetitionRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _syncService = syncService;

  // ── Create Competition ────────────────────────────────────────────────────

  Future<String> createCompetition({
    required String name,
    required String type,
    required String country,
    int tier = 1,
    String? currentSeason,
  }) async {
    final competitionId = _uuid.v4();
    final now = DateTime.now();

    final competition = db.CompetitionsCompanion(
      id: drift.Value(competitionId),
      name: drift.Value(name),
      type: drift.Value(type),
      country: drift.Value(country),
      tier: drift.Value(tier),
      currentSeason: drift.Value(currentSeason ?? '2024/25'),
      createdAt: drift.Value(now),
    );

    await _database.insertCompetition(competition);
    await _syncService.syncAll();

    return competitionId;
  }

  /// Garantiza que exista una competición con un ID concreto.
  ///
  /// Esto es útil cuando el resto del juego usa `leagueId` como referencia
  /// (por ejemplo en `match.competition`) y queremos que la vista de
  /// competiciones tenga un registro consistente.
  Future<void> ensureCompetition({
    required String id,
    required String name,
    required String type,
    required String country,
    int tier = 1,
    String? currentSeason,
    bool triggerSync = true,
  }) async {
    final existing = await getCompetition(id);
    if (existing != null) return;

    final now = DateTime.now();
    final competition = db.CompetitionsCompanion(
      id: drift.Value(id),
      name: drift.Value(name),
      type: drift.Value(type),
      country: drift.Value(country),
      tier: drift.Value(tier),
      currentSeason: drift.Value(currentSeason ?? '2024/25'),
      createdAt: drift.Value(now),
    );

    await _database.insertCompetition(competition);
    if (triggerSync) {
      await _syncService.syncAll();
    }
  }

  // ── Get Competition ───────────────────────────────────────────────────────

  Future<db.Competition?> getCompetition(String id) async {
    return await _database.getCompetition(id);
  }

  // ── Get All Competitions ──────────────────────────────────────────────────

  Future<List<db.Competition>> getAllCompetitions() async {
    return await (_database.select(
      _database.competitions,
    )..orderBy([(t) => drift.OrderingTerm.asc(t.tier)])).get();
  }

  // ── Get Competitions By Type ──────────────────────────────────────────────

  Future<List<db.Competition>> getCompetitionsByType(String type) async {
    return await (_database.select(
      _database.competitions,
    )..where((tbl) => tbl.type.equals(type))).get();
  }

  // ── Get Competitions By Country ───────────────────────────────────────────

  Future<List<db.Competition>> getCompetitionsByCountry(String country) async {
    return await (_database.select(
      _database.competitions,
    )..where((tbl) => tbl.country.equals(country))).get();
  }

  // ── Update Competition ────────────────────────────────────────────────────

  Future<void> updateCompetition(
    String id, {
    String? name,
    String? type,
    String? country,
    int? tier,
    String? currentSeason,
  }) async {
    final existing = await getCompetition(id);
    if (existing == null) throw Exception('Competition not found');

    final updated = db.CompetitionsCompanion(
      id: drift.Value(id),
      name: drift.Value(name ?? existing.name),
      type: drift.Value(type ?? existing.type),
      country: drift.Value(country ?? existing.country),
      tier: drift.Value(tier ?? existing.tier),
      currentSeason: drift.Value(currentSeason ?? existing.currentSeason),
      createdAt: drift.Value(existing.createdAt),
    );

    await _database.updateCompetition(updated);
    await _syncService.syncAll();
  }

  // ── Advance Season ────────────────────────────────────────────────────────

  Future<void> advanceSeason(String id) async {
    final existing = await getCompetition(id);
    if (existing == null) throw Exception('Competition not found');

    // Parse current season (e.g., "2024/25" -> ["2024", "25"])
    final currentSeason = existing.currentSeason ?? '2024/25';
    final parts = currentSeason.split('/');
    if (parts.length == 2) {
      final year1 = int.parse(parts[0]) + 1;
      final year2 = int.parse(parts[1]) + 1;
      final newSeason = '$year1/${year2.toString().padLeft(2, '0')}';

      await updateCompetition(id, currentSeason: newSeason);
    }
  }

  // ── Watch Competitions (Stream) ───────────────────────────────────────────

  Stream<List<db.Competition>> watchCompetitions() {
    return (_database.select(
      _database.competitions,
    )..orderBy([(t) => drift.OrderingTerm.asc(t.tier)])).watch();
  }

  // ── Delete Competition ────────────────────────────────────────────────────

  Future<void> deleteCompetition(String id) async {
    await _database.deleteCompetition(id);
    await _syncService.syncAll();
  }
}
