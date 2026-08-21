import 'dart:developer' as developer;

import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';
import '../../core/engine/models/match_result.dart';

class LeagueRepository {
  final db.AppDatabase _database;
  final SyncService _syncService;
  final _uuid = const Uuid();

  LeagueRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _syncService = syncService;

  // ── Create League Entry ───────────────────────────────────────────────────

  Future<String> createLeagueEntry({
    required String competitionId,
    required String teamId,
    int position = 1,
    int played = 0,
    int wins = 0,
    int draws = 0,
    int losses = 0,
    int goalsFor = 0,
    int goalsAgainst = 0,
    int goalDifference = 0,
    int points = 0,
    String form = '',
  }) async {
    final leagueId = _uuid.v4();
    final now = DateTime.now();

    final league = db.LeaguesCompanion(
      id: drift.Value(leagueId),
      competitionId: drift.Value(competitionId),
      teamId: drift.Value(teamId),
      position: drift.Value(position),
      played: drift.Value(played),
      wins: drift.Value(wins),
      draws: drift.Value(draws),
      losses: drift.Value(losses),
      goalsFor: drift.Value(goalsFor),
      goalsAgainst: drift.Value(goalsAgainst),
      goalDifference: drift.Value(goalDifference),
      points: drift.Value(points),
      form: drift.Value(form),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
    );

    await _database.insertLeague(league);
    await _syncService.syncAll();

    return leagueId;
  }

  // ── Create League Entry Fast (batch, no sync) ──────────────────────────────

  Future<String> createLeagueEntryFast({
    required String competitionId,
    required String teamId,
    int position = 1,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now();
    await _database.insertLeague(
      db.LeaguesCompanion(
        id: drift.Value(id),
        competitionId: drift.Value(competitionId),
        teamId: drift.Value(teamId),
        position: drift.Value(position),
        played: const drift.Value(0),
        wins: const drift.Value(0),
        draws: const drift.Value(0),
        losses: const drift.Value(0),
        goalsFor: const drift.Value(0),
        goalsAgainst: const drift.Value(0),
        goalDifference: const drift.Value(0),
        points: const drift.Value(0),
        form: const drift.Value(''),
        createdAt: drift.Value(now),
        updatedAt: drift.Value(now),
      ),
    );
    return id;
  }

  // ── Get League Entry ──────────────────────────────────────────────────────

  Future<db.League?> getLeagueEntry(String id) async {
    return await _database.getLeague(id);
  }

  // ── Get League Table ──────────────────────────────────────────────────────

  Future<List<db.League>> getLeagueTable(String competitionId) async {
    return await (_database.select(_database.leagues)
          ..where((tbl) => tbl.isActive.equals(true))
          ..where((tbl) => tbl.competitionId.equals(competitionId))
          ..orderBy([
            (t) => drift.OrderingTerm.desc(t.points),
            (t) => drift.OrderingTerm.desc(t.goalDifference),
            (t) => drift.OrderingTerm.desc(t.goalsFor),
          ]))
        .get();
  }

  // ── Get Team League Entry ─────────────────────────────────────────────────

  // DAT-05-FIX: filtrar soft-deleted (isActive=false) para que getLeagueTable
  // y getTeamLeagueEntry devuelvan exactamente los mismos equipos.
  Future<db.League?> getTeamLeagueEntry(
    String competitionId,
    String teamId,
  ) async {
    return await (_database.select(_database.leagues)..where(
          (tbl) =>
              tbl.competitionId.equals(competitionId) &
              tbl.teamId.equals(teamId) &
              tbl.isActive.equals(true),
        ))
        .getSingleOrNull();
  }

  // ── Update League Entry ───────────────────────────────────────────────────

  Future<void> updateLeagueEntry(
    String id, {
    int? position,
    int? played,
    int? wins,
    int? draws,
    int? losses,
    int? goalsFor,
    int? goalsAgainst,
    int? goalDifference,
    int? points,
    String? form,
    bool skipSync = false,
  }) async {
    // FIX-AUDIT-H4.2: UPDATE PARCIAL. Antes se reconstruía la fila completa
    // desde un snapshot (`campo ?? existing.campo`): un recálculo de
    // posiciones concurrente con un resultado restauraba los puntos/goles
    // viejos (lost update). Con companion disperso solo se escriben los
    // campos pasados; el resto jamás se toca.
    final existing = await getLeagueEntry(id);
    if (existing == null) throw Exception('League entry not found');

    final updated = db.LeaguesCompanion(
      id: drift.Value(id),
      position: position != null
          ? drift.Value(position)
          : const drift.Value.absent(),
      played: played != null ? drift.Value(played) : const drift.Value.absent(),
      wins: wins != null ? drift.Value(wins) : const drift.Value.absent(),
      draws: draws != null ? drift.Value(draws) : const drift.Value.absent(),
      losses: losses != null
          ? drift.Value(losses)
          : const drift.Value.absent(),
      goalsFor: goalsFor != null
          ? drift.Value(goalsFor)
          : const drift.Value.absent(),
      goalsAgainst: goalsAgainst != null
          ? drift.Value(goalsAgainst)
          : const drift.Value.absent(),
      goalDifference: goalDifference != null
          ? drift.Value(goalDifference)
          : const drift.Value.absent(),
      points: points != null
          ? drift.Value(points)
          : const drift.Value.absent(),
      form: form != null ? drift.Value(form) : const drift.Value.absent(),
      updatedAt: drift.Value(DateTime.now()),
      version: drift.Value(existing.version + 1), // ✅ Increment version
    );

    await _database.updateLeague(updated);
    if (!skipSync) await _syncService.syncAll();
  }

  // ── Update Match Result ───────────────────────────────────────────────────

  /// FIX-AUDIT-H4: getter tolerante a duplicados. `getSingleOrNull` lanza
  /// StateError si existen filas duplicadas históricas para
  /// (competitionId, teamId) — antes un único duplicado dejaba la liga
  /// inservible para siempre. Devuelve la primera entrada activa.
  Future<db.League?> _getTeamLeagueEntryTolerant(
    String competitionId,
    String teamId,
  ) async {
    final rows = await (_database.select(_database.leagues)..where(
          (tbl) =>
              tbl.competitionId.equals(competitionId) &
              tbl.teamId.equals(teamId) &
              tbl.isActive.equals(true),
        ))
        .get();
    if (rows.isEmpty) return null;
    return rows.first;
  }

  Future<void> updateMatchResult({
    required String competitionId,
    required String homeTeamId,
    required String awayTeamId,
    required int homeScore,
    required int awayScore,
    bool recalculateAfter = true,
    bool skipSync = false,
  }) async {
    // FIX-AUDIT-H4.1: TODA la secuencia (lecturas + creates + 2 updates +
    // recálculo de posiciones) va en UNA transacción. Antes eran 4-5
    // escrituras encadenadas sin atomicidad: un crash a mitad dejaba la tabla
    // con el resultado contado a UN equipo y no al otro, y dos llamadas
    // concurrentes podían crear entradas duplicadas.
    await _database.transaction(() async {
      // Get both team entries, create if not exist (dentro de la transacción:
      // el check-then-create es atómico respecto a otras transacciones)
      var homeEntry = await _getTeamLeagueEntryTolerant(
        competitionId,
        homeTeamId,
      );
      if (homeEntry == null) {
        await createLeagueEntryFast(
          competitionId: competitionId,
          teamId: homeTeamId,
          position: 0,
        );
        homeEntry = await _getTeamLeagueEntryTolerant(
          competitionId,
          homeTeamId,
        );
      }

      var awayEntry = await _getTeamLeagueEntryTolerant(
        competitionId,
        awayTeamId,
      );
      if (awayEntry == null) {
        await createLeagueEntryFast(
          competitionId: competitionId,
          teamId: awayTeamId,
          position: 0,
        );
        awayEntry = await _getTeamLeagueEntryTolerant(
          competitionId,
          awayTeamId,
        );
      }

      if (homeEntry == null || awayEntry == null) {
        throw Exception('Failed to create team league entries');
      }

      // Calculate result
      String homeResult;
      String awayResult;
      int homePoints;
      int awayPoints;

      String nextForm(String current, String next) {
        final combined = current + next;
        if (combined.length <= 5) return combined;
        return combined.substring(combined.length - 5);
      }

      if (homeScore > awayScore) {
        // Home win
        homeResult = 'W';
        awayResult = 'L';
        homePoints = 3;
        awayPoints = 0;
      } else if (homeScore < awayScore) {
        // Away win
        homeResult = 'L';
        awayResult = 'W';
        homePoints = 0;
        awayPoints = 3;
      } else {
        // Draw
        homeResult = 'D';
        awayResult = 'D';
        homePoints = 1;
        awayPoints = 1;
      }

      // Update home team.
      // FIX-AUDIT-H4.2: skipSync interno — la sync se hace UNA vez fuera de
      // la transacción (red dentro de una transacción SQLite estira la
      // ventana de lock/rollback por latencia).
      await updateLeagueEntry(
        homeEntry.id,
        played: homeEntry.played + 1,
        wins: homeEntry.wins + (homeResult == 'W' ? 1 : 0),
        draws: homeEntry.draws + (homeResult == 'D' ? 1 : 0),
        losses: homeEntry.losses + (homeResult == 'L' ? 1 : 0),
        goalsFor: homeEntry.goalsFor + homeScore,
        goalsAgainst: homeEntry.goalsAgainst + awayScore,
        goalDifference: homeEntry.goalDifference + (homeScore - awayScore),
        points: homeEntry.points + homePoints,
        form: nextForm(homeEntry.form ?? '', homeResult),
        skipSync: true,
      );

      // Update away team
      await updateLeagueEntry(
        awayEntry.id,
        played: awayEntry.played + 1,
        wins: awayEntry.wins + (awayResult == 'W' ? 1 : 0),
        draws: awayEntry.draws + (awayResult == 'D' ? 1 : 0),
        losses: awayEntry.losses + (awayResult == 'L' ? 1 : 0),
        goalsFor: awayEntry.goalsFor + awayScore,
        goalsAgainst: awayEntry.goalsAgainst + homeScore,
        goalDifference: awayEntry.goalDifference + (awayScore - homeScore),
        points: awayEntry.points + awayPoints,
        form: nextForm(awayEntry.form ?? '', awayResult),
        skipSync: true,
      );

      // Recalculate positions (una sola vez, dentro de la transacción)
      if (recalculateAfter) {
        await recalculatePositions(competitionId, skipSync: true);
      }
    });

    // Sync única fuera de la transacción (mismo contrato que antes: si el
    // llamador pidió skipSync, no sincronizamos).
    if (!skipSync) {
      await _syncService.syncAll();
    }
  }

  // ── Recalculate Positions ─────────────────────────────────────────────────

  Future<void> recalculatePositions(
    String competitionId, {
    bool skipSync = false,
  }) async {
    final table = await getLeagueTable(competitionId);

    for (int i = 0; i < table.length; i++) {
      await updateLeagueEntry(table[i].id, position: i + 1, skipSync: skipSync);
    }
  }

  // ── Watch League Table (Stream) ───────────────────────────────────────────

  Stream<List<db.League>> watchLeagueTable(String competitionId) {
    // TEM-20-FIX: filtrar soft-deleted (isActive) para que la vista en vivo
    // devuelva exactamente los mismos equipos que getLeagueTable.
    return (_database.select(_database.leagues)
          ..where(
            (tbl) =>
                tbl.competitionId.equals(competitionId) &
                tbl.isActive.equals(true),
          )
          ..orderBy([
            (t) => drift.OrderingTerm.desc(t.points),
            (t) => drift.OrderingTerm.desc(t.goalDifference),
            (t) => drift.OrderingTerm.desc(t.goalsFor),
          ]))
        .watch();
  }

  // ── Delete League Entry ───────────────────────────────────────────────────

  Future<void> deleteLeagueEntry(String id) async {
    final entry = await getLeagueEntry(id);
    if (entry == null) throw Exception('League entry not found');

    // Soft delete: mark as inactive with deletion timestamp
    final updated = db.LeaguesCompanion(
      id: drift.Value(id),
      deletedAt: drift.Value(DateTime.now()),
      isActive: drift.Value(false),
      version: drift.Value(entry.version + 1),
      updatedAt: drift.Value(DateTime.now()),
    );

    await _database.updateLeague(updated);
    await _syncService.syncAll();
  }

  // ── Reset League ──────────────────────────────────────────────────────────

  Future<void> resetLeague(String competitionId) async {
    final entries = await getLeagueTable(competitionId);

    for (final entry in entries) {
      await updateLeagueEntry(
        entry.id,
        position: 1,
        played: 0,
        wins: 0,
        draws: 0,
        losses: 0,
        goalsFor: 0,
        goalsAgainst: 0,
        goalDifference: 0,
        points: 0,
        form: '',
      );
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // FASE 6: Actualización Masiva de Tabla
  // ══════════════════════════════════════════════════════════════════════════

  /// Actualiza la tabla de liga con múltiples resultados de partidos
  ///
  /// Procesa todos los resultados y luego recalcula posiciones una sola vez
  /// para mejor rendimiento.
  Future<void> updateLeagueTable({
    required String leagueId,
    required List<MatchResult> results,
  }) async {
    if (results.isEmpty) return;

    developer.log(
      '📊 Actualizando tabla de liga con ${results.length} resultados',
    );

    for (final result in results) {
      await updateMatchResult(
        competitionId: leagueId,
        homeTeamId: result.homeTeamId,
        awayTeamId: result.awayTeamId,
        homeScore: result.homeScore,
        awayScore: result.awayScore,
        // TEM-12-FIX: no sincronizar por resultado. updateLeagueTable se llama
        // DENTRO de la transacción de avance de jornada; cada syncAll por
        // resultado = decenas de llamadas de red en la transacción (riesgo de
        // rollback y O(n²) por recálculo de posiciones). Un único sync al final.
        skipSync: true,
      );
    }

    await _syncService.syncAll();
    developer.log('✅ Tabla de liga actualizada');
  }
}
