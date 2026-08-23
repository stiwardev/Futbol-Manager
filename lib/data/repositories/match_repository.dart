import 'package:flutter/foundation.dart' show debugPrint;
import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';
import '../../core/engine/models/match_result.dart';
import '../../core/engine/models/match_event.dart';
import '../../core/logging/app_logger.dart';
import '../../core/concurrency/operation_lock.dart';

/// R-extra: extrae la jornada del matchDate ('GW07' → 7). Los fixtures usan
/// 'GWxx'; si el formato no tiene número, devuelve null.
int? _parseGameweek(String? matchDate) {
  if (matchDate == null || matchDate.isEmpty) return null;
  final match = RegExp(r'(\d+)').firstMatch(matchDate);
  return match != null ? int.tryParse(match.group(1)!) : null;
}

class MatchSeed {
  final String homeTeamId;
  final String awayTeamId;
  final String homeTeamName;
  final String awayTeamName;
  final String competition;
  final String matchDate;
  final String status;

  const MatchSeed({
    required this.homeTeamId,
    required this.awayTeamId,
    required this.homeTeamName,
    required this.awayTeamName,
    required this.competition,
    required this.matchDate,
    this.status = 'scheduled',
  });
}

class MatchRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final _uuid = const Uuid();

  MatchRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
  }) : _database = database,
       _firebaseService = firebaseService;

  // ── Create Match ──────────────────────────────────────────────────────────

  Future<String> createMatch({
    required String homeTeamId,
    required String awayTeamId,
    required String homeTeamName,
    required String awayTeamName,
    required String competition,
    required String matchDate,
    int homeScore = 0,
    int awayScore = 0,
    String status = 'scheduled',
    int? attendance,
  }) async {
    try {
      // ✅ VALIDATE
      final userId = _firebaseService.localUserId;
      if (userId == null) {
        AppLogger.throwEntityNotFound(
          entityId: 'local_user',
          entityType: 'LocalDB',
        );
      }

      final matchId = _uuid.v4();
      final now = DateTime.now();

      // ✅ EXECUTE
      final match = db.MatchesCompanion(
        id: drift.Value(matchId),
        userId: drift.Value(userId),
        homeTeamId: drift.Value(homeTeamId),
        awayTeamId: drift.Value(awayTeamId),
        homeTeamName: drift.Value(homeTeamName),
        awayTeamName: drift.Value(awayTeamName),
        homeScore: drift.Value(homeScore),
        awayScore: drift.Value(awayScore),
        competition: drift.Value(competition),
        matchDate: drift.Value(matchDate),
        gameweek: drift.Value(_parseGameweek(matchDate)),
        status: drift.Value(status),
        attendance: drift.Value(attendance),
        createdAt: drift.Value(now),
        updatedAt: drift.Value(now),
        isSynced: const drift.Value(false),
      );

      await _database.insertMatch(match);

      // ✅ LOG
      AppLogger.dataOperation(
        operation: 'CREATE',
        entity: 'Match',
        details: 'matchId: $matchId, $homeTeamName vs $awayTeamName',
      );

      // Trigger sync only if user is logged in to Firebase

      return matchId;
    } catch (e, st) {
      AppLogger.error(
        'Error creating match',
        exception: e,
        stackTrace: st,
        code: 'MATCH_CREATE_ERROR',
      );
      rethrow;
    }
  }

  Future<String> createMatchFast({
    required String homeTeamId,
    required String awayTeamId,
    required String homeTeamName,
    required String awayTeamName,
    required String competition,
    required String matchDate,
    String status = 'scheduled',
  }) async {
    try {
      // ✅ VALIDATE
      final userId = _firebaseService.localUserId;
      if (userId == null) {
        AppLogger.throwEntityNotFound(
          entityId: 'local_user',
          entityType: 'LocalDB',
        );
      }

      final matchId = _uuid.v4();
      final now = DateTime.now();

      // ✅ EXECUTE
      final match = db.MatchesCompanion(
        id: drift.Value(matchId),
        userId: drift.Value(userId),
        homeTeamId: drift.Value(homeTeamId),
        awayTeamId: drift.Value(awayTeamId),
        homeTeamName: drift.Value(homeTeamName),
        awayTeamName: drift.Value(awayTeamName),
        homeScore: const drift.Value(0),
        awayScore: const drift.Value(0),
        competition: drift.Value(competition),
        matchDate: drift.Value(matchDate),
        gameweek: drift.Value(_parseGameweek(matchDate)),
        status: drift.Value(status),
        attendance: const drift.Value(null),
        createdAt: drift.Value(now),
        updatedAt: drift.Value(now),
        isSynced: const drift.Value(false),
      );

      await _database.insertMatch(match);
      // NO hacer sync - se hará al final en batch

      return matchId;
    } catch (e, st) {
      AppLogger.error(
        'Error creating match fast',
        exception: e,
        stackTrace: st,
        code: 'MATCH_CREATE_FAST_ERROR',
      );
      rethrow;
    }
  }

  /// Inserta muchos partidos en batch (sin sync) para inicializaciones.
  ///
  /// Se ejecuta dentro de una transacción y divide en chunks para evitar
  /// overhead y límites internos.
  Future<int> createMatchesFastBatch(List<MatchSeed> matches) async {
    try {
      // ✅ VALIDATE
      if (matches.isEmpty) return 0;

      final userId = _firebaseService.localUserId;
      if (userId == null) {
        AppLogger.throwEntityNotFound(
          entityId: 'local_user',
          entityType: 'LocalDB',
        );
      }

      final now = DateTime.now();

      // SQLite / drift pueden degradar con batches gigantes.
      const chunkSize = 200;
      int inserted = 0;

      // ✅ EXECUTE
      await _database.transaction(() async {
        for (int i = 0; i < matches.length; i += chunkSize) {
          final end = (i + chunkSize < matches.length)
              ? i + chunkSize
              : matches.length;
          final chunk = matches.sublist(i, end);

          final companions = List<db.MatchesCompanion>.generate(chunk.length, (
            j,
          ) {
            final m = chunk[j];
            return db.MatchesCompanion(
              id: drift.Value(_uuid.v4()),
              userId: drift.Value(userId),
              homeTeamId: drift.Value(m.homeTeamId),
              awayTeamId: drift.Value(m.awayTeamId),
              homeTeamName: drift.Value(m.homeTeamName),
              awayTeamName: drift.Value(m.awayTeamName),
              homeScore: const drift.Value(0),
              awayScore: const drift.Value(0),
              competition: drift.Value(m.competition),
              matchDate: drift.Value(m.matchDate),
              // R-extra: poblar gameweek desde 'GWxx' (antes nunca se
              // poblaba → el dashboard mostraba siempre "Jornada 1/38").
              gameweek: drift.Value(_parseGameweek(m.matchDate)),
              status: drift.Value(m.status),
              attendance: const drift.Value(null),
              createdAt: drift.Value(now),
              updatedAt: drift.Value(now),
              isSynced: const drift.Value(false),
            );
          });

          await _database.batch((b) {
            b.insertAll(_database.matches, companions);
          });

          inserted += companions.length;
        }
      });

      // ✅ LOG
      AppLogger.dataOperation(
        operation: 'CREATE',
        entity: 'Match',
        details: 'batch: $inserted matches created',
      );

      return inserted;
    } catch (e, st) {
      AppLogger.error(
        'Error creating matches batch',
        exception: e,
        stackTrace: st,
        code: 'MATCH_BATCH_CREATE_ERROR',
      );
      rethrow;
    }
  }

  /// TEM-02-FIX: borra solo los partidos NO terminados (y sus stats/eventos)
  /// de una competición. Antes (deleteMatchesForCompetition) se borraban
  /// TODOS los partidos, incluidos los 380 terminados de la temporada
  /// anterior: al regenerar fixtures en el cambio de temporada el histórico
  /// desaparecía (getLastMatchForTeam/calendario quedaban vacíos).
  Future<void> deleteUnfinishedMatchesForCompetition(
    String competitionId,
  ) async {
    try {
      // ✅ VALIDATE
      final userId = _firebaseService.localUserId;
      if (userId == null) {
        AppLogger.throwEntityNotFound(
          entityId: 'local_user',
          entityType: 'LocalDB',
        );
      }

      // ✅ EXECUTE
      final sw = Stopwatch()..start();
      await _database.transaction(() async {
        // Borrado masivo por SQL: evita cargar miles de IDs en Dart.
        // Solo partidos no finalizados (scheduled/live huérfanos).
        await _database.customStatement(
          'DELETE FROM match_events WHERE match_id IN (SELECT id FROM matches WHERE user_id = ? AND competition = ? AND status != \'finished\')',
          [userId, competitionId],
        );
        await _database.customStatement(
          'DELETE FROM match_stats WHERE match_id IN (SELECT id FROM matches WHERE user_id = ? AND competition = ? AND status != \'finished\')',
          [userId, competitionId],
        );
        await _database.customStatement(
          'DELETE FROM matches WHERE user_id = ? AND competition = ? AND status != \'finished\'',
          [userId, competitionId],
        );
      });
      sw.stop();

      // ✅ LOG
      AppLogger.dataOperation(
        operation: 'DELETE',
        entity: 'Match',
        details: 'competitionId: $competitionId (no terminados)',
      );
    } catch (e, st) {
      AppLogger.error(
        'Error deleting unfinished matches for competition',
        exception: e,
        stackTrace: st,
        code: 'MATCHES_DELETE_COMPETITION_ERROR',
      );
      rethrow;
    }
  }

  // ── Get Match ─────────────────────────────────────────────────────────────

  Future<db.Matche?> getMatch(String id) async {
    return await _database.getMatchData(id);
  }

  // ── Get All Matches ───────────────────────────────────────────────────────

  /// Gets all matches with pagination support
  /// [limit] - Maximum number of matches (default 100)
  /// [offset] - Number of matches to skip
  ///
  /// CRITICAL: Always use pagination! Without it, loading all historical
  /// matches (38 jornadas * 70 años = 2660+ matches) causes memory crash.
  Future<List<db.Matche>> getAllMatches({
    int limit = 100,
    int offset = 0,
    // TEM-05-FIX: filtrar por equipo en la query (el calendario cargaba
    // getAllMatches() sin filtro → solo 100 de los 380 partidos de la liga
    // → los del usuario quedaban fuera y el calendario salía incompleto).
    String? teamId,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    final query = _database.select(_database.matches)
      ..where((tbl) => tbl.isActive.equals(true))
      ..where((tbl) => tbl.userId.equals(userId));
    if (teamId != null && teamId.isNotEmpty) {
      query.where(
        (tbl) => tbl.homeTeamId.equals(teamId) | tbl.awayTeamId.equals(teamId),
      );
    }

    return await (query
          ..limit(limit, offset: offset)
          ..orderBy([(t) => drift.OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  /// Gets total count of all matches (for pagination)
  Future<int> getMatchCount() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return 0;

    final query = _database.select(_database.matches)
      ..where((tbl) => tbl.isActive.equals(true))
      ..where((tbl) => tbl.userId.equals(userId));

    return await query.get().then((matches) => matches.length);
  }

  // ── Update Match ──────────────────────────────────────────────────────────

  Future<void> updateMatch(
    String id, {
    int? homeScore,
    int? awayScore,
    String? status,
    int? attendance,
    bool? standingsApplied,
    bool skipSync = false,
  }) async {
    try {
      // ✅ VALIDATE
      final existing = await getMatch(id);
      if (existing == null) {
        AppLogger.throwEntityNotFound(entityId: id, entityType: 'Match');
      }

      // ✅ EXECUTE
      final updated = db.MatchesCompanion(
        id: drift.Value(id),
        userId: drift.Value(existing.userId),
        homeTeamId: drift.Value(existing.homeTeamId),
        awayTeamId: drift.Value(existing.awayTeamId),
        homeTeamName: drift.Value(existing.homeTeamName),
        awayTeamName: drift.Value(existing.awayTeamName),
        homeScore: drift.Value(homeScore ?? existing.homeScore),
        awayScore: drift.Value(awayScore ?? existing.awayScore),
        competition: drift.Value(existing.competition),
        matchDate: drift.Value(existing.matchDate),
        status: drift.Value(status ?? existing.status),
        attendance: drift.Value(attendance ?? existing.attendance),
        standingsApplied: drift.Value(
          standingsApplied ?? existing.standingsApplied,
        ),
        createdAt: drift.Value(existing.createdAt),
        updatedAt: drift.Value(DateTime.now()),
        version: drift.Value(existing.version + 1), // ✅ Increment version
        isSynced: const drift.Value(false),
      );

      await _database.updateMatch(updated);

      // ✅ LOG
      AppLogger.dataOperation(
        operation: 'UPDATE',
        entity: 'Match',
        details: 'matchId: $id',
      );

    } catch (e, st) {
      AppLogger.error(
        'Error updating match',
        exception: e,
        stackTrace: st,
        code: 'MATCH_UPDATE_ERROR',
      );
      rethrow;
    }
  }

  Future<void> markStandingsApplied(
    String matchId, {
    bool skipSync = false,
  }) async {
    await updateMatch(matchId, standingsApplied: true, skipSync: skipSync);
  }

  // ── Add Match Event ───────────────────────────────────────────────────────

  Future<void> addMatchEvent({
    required String matchId,
    required int minute,
    required String eventType,
    required String playerId,
    String? secondaryPlayerId,
    String? description,
    required String teamSide,
    // FIX-AUDIT-H2.2: permite insertar eventos SIN disparar un syncAll por
    // evento (saveMatchResult ya sincroniza una vez al final). Red dentro de
    // la transacción de guardado de resultado = bloqueos y rollbacks masivos.
    bool skipSync = false,
  }) async {
    final eventId = _uuid.v4();
    final now = DateTime.now();

    final event = db.MatchEventsCompanion(
      id: drift.Value(eventId),
      matchId: drift.Value(matchId),
      minute: drift.Value(minute),
      eventType: drift.Value(eventType),
      playerId: drift.Value(playerId),
      secondaryPlayerId: drift.Value(secondaryPlayerId),
      description: drift.Value(description ?? ''),
      createdAt: drift.Value(now),
    );

    await _database.insertMatchEvent(event);
  }

  // ── Get Match Events ──────────────────────────────────────────────────────

  Future<List<db.MatchEvent>> getMatchEvents(String matchId) async {
    return await (_database.select(_database.matchEvents)
          ..where((tbl) => tbl.matchId.equals(matchId))
          ..orderBy([(t) => drift.OrderingTerm.asc(t.minute)]))
        .get();
  }

  // ── Batch Insert Match Events ─────────────────────────────────────────────

  /// Inserta múltiples eventos de partido en batch para mejor rendimiento
  /// Útil durante la simulación para persistir eventos antiguos y liberar memoria
  Future<void> batchInsertMatchEvents(
    String matchId,
    List<MatchEvent> matchEvents,
  ) async {
    if (matchEvents.isEmpty) return;

    try {
      final now = DateTime.now();

      await _database.transaction(() async {
        for (final event in matchEvents) {
          final eventId = _uuid.v4();

          final dbEvent = db.MatchEventsCompanion(
            id: drift.Value(eventId),
            matchId: drift.Value(matchId),
            minute: drift.Value(event.minute),
            eventType: drift.Value(_mapEventType(event.type)),
            playerId: drift.Value(event.playerId),
            secondaryPlayerId: drift.Value(event.secondaryPlayerId),
            description: drift.Value(event.description),
            createdAt: drift.Value(now),
          );

          await _database.insertMatchEvent(dbEvent);
        }
      });

      AppLogger.dataOperation(
        operation: 'CREATE',
        entity: 'MatchEvents',
        details: 'matchId: $matchId, count: ${matchEvents.length}',
      );

      if (_firebaseService.currentUserId != null) {
        // ✅ Sync asíncronamente (await recomendado)
      }
    } catch (e, st) {
      AppLogger.error(
        'Error en batchInsertMatchEvents',
        exception: e,
        stackTrace: st,
        code: 'BATCH_INSERT_MATCH_EVENTS_ERROR',
      );
      rethrow;
    }
  }

  // ── Save Match Stats ──────────────────────────────────────────────────────

  Future<void> saveMatchStats({
    required String matchId,
    required String teamSide,
    required double possession,
    required int shots,
    required int shotsOnTarget,
    required double expectedGoals,
    required int passes,
    required double passAccuracy,
    required int corners,
    required int fouls,
    required int yellowCards,
    required int redCards,
    required int offsides,
    // FIX-AUDIT-H2.1: skipSync para poder llamar dentro de la transacción de
    // saveMatchResult (la sync final la cubre una sola vez, fuera).
    bool skipSync = false,
  }) async {
    try {
      // ✅ VALIDATE
      final match = await getMatch(matchId);
      if (match == null) {
        AppLogger.throwEntityNotFound(entityId: matchId, entityType: 'Match');
      }

      // ✅ EXECUTE
      final statsId = _uuid.v4();
      final now = DateTime.now();

      final stats = db.MatchStatsCompanion(
        id: drift.Value(statsId),
        matchId: drift.Value(matchId),
        teamSide: drift.Value(teamSide),
        possession: drift.Value(possession),
        shots: drift.Value(shots),
        shotsOnTarget: drift.Value(shotsOnTarget),
        expectedGoals: drift.Value(expectedGoals),
        passes: drift.Value(passes),
        passAccuracy: drift.Value(passAccuracy),
        corners: drift.Value(corners),
        fouls: drift.Value(fouls),
        yellowCards: drift.Value(yellowCards),
        redCards: drift.Value(redCards),
        offsides: drift.Value(offsides),
        createdAt: drift.Value(now),
      );

      await _database.insertMatchStats(stats);

      // ✅ LOG
      AppLogger.dataOperation(
        operation: 'CREATE',
        entity: 'MatchStats',
        details: 'matchId: $matchId, teamSide: $teamSide',
      );

    } catch (e, st) {
      AppLogger.error(
        'Error saving match stats',
        exception: e,
        stackTrace: st,
        code: 'MATCH_STATS_SAVE_ERROR',
      );
      rethrow;
    }
  }

  // ── Get Match Stats ───────────────────────────────────────────────────────

  Future<List<db.MatchStat>> getMatchStats(String matchId) async {
    return await (_database.select(
      _database.matchStats,
    )..where((tbl) => tbl.matchId.equals(matchId))).get();
  }

  // ── Watch Matches (Stream) ────────────────────────────────────────────────

  Stream<List<db.Matche>> watchMatches() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.matches)
          ..where((tbl) => tbl.isActive.equals(true))
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.matchDate)]))
        .watch();
  }

  // ── Watch Match (Stream) ──────────────────────────────────────────────────

  Stream<db.Matche?> watchMatch(String matchId) {
    return (_database.select(_database.matches)
          ..where((tbl) => tbl.isActive.equals(true))
          ..where((tbl) => tbl.id.equals(matchId)))
        .watchSingleOrNull();
  }

  // ── Watch Match Events (Stream) ───────────────────────────────────────────

  Stream<List<db.MatchEvent>> watchMatchEvents(String matchId) {
    return (_database.select(_database.matchEvents)
          ..where((tbl) => tbl.matchId.equals(matchId))
          ..orderBy([(t) => drift.OrderingTerm.asc(t.minute)]))
        .watch();
  }

  // ── Delete Match ──────────────────────────────────────────────────────────

  Future<void> deleteMatch(String id) async {
    try {
      // ✅ VALIDATE
      final match = await getMatch(id);
      if (match == null) {
        AppLogger.throwEntityNotFound(entityId: id, entityType: 'Match');
      }

      // ✅ EXECUTE
      // Soft delete: mark as inactive with deletion timestamp
      final updated = db.MatchesCompanion(
        id: drift.Value(id),
        deletedAt: drift.Value(DateTime.now()),
        isActive: drift.Value(false),
        version: drift.Value(match.version + 1),
        updatedAt: drift.Value(DateTime.now()),
      );

      await _database.updateMatch(updated);

      // ✅ LOG
      AppLogger.dataOperation(
        operation: 'DELETE',
        entity: 'Match',
        details: 'matchId: $id (soft delete)',
      );

    } catch (e, st) {
      AppLogger.error(
        'Error deleting match',
        exception: e,
        stackTrace: st,
        code: 'MATCH_DELETE_ERROR',
      );
      rethrow;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // FASE 2: Guardar Resultado Completo de Simulación
  // ══════════════════════════════════════════════════════════════════════════

  /// Guarda el resultado completo de un partido simulado
  /// Actualiza: Match, MatchStats (2), MatchEvents (todos)
  /// MEC-P4-13-FIX: se eliminaron los parámetros muertos `minute` y `half`
  /// (ningún llamador los usaba).
  Future<void> saveMatchResult(
    MatchResult result, {
    int? attendance,
  }) async {
    // 🔒 CRITICAL: Serialize ALL match result operations to prevent stat corruption
    await operationLock.acquire('match_result_${result.matchId}', () async {
      try {
        // ✅ VALIDATE
        final match = await getMatch(result.matchId);
        if (match == null) {
          AppLogger.throwEntityNotFound(
            entityId: result.matchId,
            entityType: 'Match',
          );
        }

        // MEC-P4-01-FIX: la idempotencia NO debe mirar los eventos. Los
        // `onEventsBatch` (live_match:323-330, time_manager:612-614) persisten
        // eventos en BD DURANTE la simulación cuando superan maxEventsInMemory
        // (100) — el guard anterior ("¿hay eventos?") hacía return temprano y
        // el partido quedaba 'scheduled' sin stats ni stats de carrera →
        // hasUserPlayedThisGameweek=false → jornada bloqueada (soft-lock).
        // La señal correcta de "ya persistido" es el propio partido.
        if (match.status == 'finished' && match.homeScore != null) {
          debugPrint(
            '⚠️ saveMatchResult: partido ${result.matchId} ya finalizado, '
            'omitiendo re-ejecución',
          );
          return;
        }

        // ✅ EXECUTE
        // FIX-AUDIT-H2.1: TODAS las escrituras del resultado van ahora en UNA
        // transacción de Drift. Antes eran 6+ escrituras encadenadas con solo
        // un lock (exclusión mutua, NO atomicidad): si la app moría a mitad
        // quedaban estados permanentes inválidos — partido 'finished' sin
        // stats/eventos (el guard bloqueaba re-ejecutarlo) o stats duplicadas
        // (saveMatchStats era insert-only). Con la transacción, o se persiste
        // todo o nada.
        await _database.transaction(() async {
          // 1. Actualizar el Match con resultado final
          await updateMatch(
            result.matchId,
            homeScore: result.homeScore,
            awayScore: result.awayScore,
            status: 'finished',
            attendance: attendance,
            skipSync: true,
          );

          // FIX-AUDIT-H2.1b: stats IDEMPOTENTES — borrar filas previas de
          // este (matchId, side) antes de insertar, para que un reintento tras
          // un fallo nunca duplique estadísticas (antes insert-only).
          await (_database.delete(_database.matchStats)
                ..where(
                  (tbl) =>
                      tbl.matchId.equals(result.matchId) &
                      tbl.teamSide.equals('home'),
                ))
              .go();
          await (_database.delete(_database.matchStats)
                ..where(
                  (tbl) =>
                      tbl.matchId.equals(result.matchId) &
                      tbl.teamSide.equals('away'),
                ))
              .go();

          // EVENTS-IDEMPOTENT-FIX: borrar TAMBIÉN los eventos previos de este
          // partido antes de re-insertar. `onEventsBatch` persiste lotes en BD
          // DURANTE la simulación (>100 eventos); si la app muere a mitad, el
          // partido queda 'scheduled' (rejugable) pero con eventos huérfanos.
          // Al rejugar, sin este borrado el timeline acumulaba los eventos del
          // intento abortado mezclados con los nuevos (goles duplicados,
          // cronología corrupta). Mismo patrón idempotente que las stats:
          // result.events contiene SIEMPRE el historial completo del partido,
          // así que borrar-todo-e-insertar-todo es seguro.
          await (_database.delete(_database.matchEvents)
                ..where((tbl) => tbl.matchId.equals(result.matchId)))
              .go();

          // 2. Guardar estadísticas del equipo local
          await saveMatchStats(
            matchId: result.matchId,
            teamSide: 'home',
            possession: result.homePossession.toDouble(),
            shots: result.homeShots,
            shotsOnTarget: result.homeShotsOnTarget,
            expectedGoals: result.homeXg ?? 0.0,
            passes: result.homePasses,
            passAccuracy: result.homePasses > 0
                ? (result.homePasses * 0.75) // Estimación 75% precisión
                : 0.0,
            corners: result.homeCorners,
            fouls: result.homeFouls,
            yellowCards: result.homeYellowCards,
            redCards: result.homeRedCards,
            offsides: 0, // MatchResult no tiene offsides
            skipSync: true,
          );

          // 3. Guardar estadísticas del equipo visitante
          await saveMatchStats(
            matchId: result.matchId,
            teamSide: 'away',
            possession: result.awayPossession.toDouble(),
            shots: result.awayShots,
            shotsOnTarget: result.awayShotsOnTarget,
            expectedGoals: result.awayXg ?? 0.0,
            passes: result.awayPasses,
            passAccuracy: result.awayPasses > 0
                ? (result.awayPasses * 0.75)
                : 0.0,
            corners: result.awayCorners,
            fouls: result.awayFouls,
            yellowCards: result.awayYellowCards,
            redCards: result.awayRedCards,
            offsides: 0,
            skipSync: true,
          );

          // 4. Guardar todos los eventos del partido.
          // FIX-AUDIT-H2.2: inserción directa SIN syncAll por evento (había
          // hasta ~20 syncAll secuenciales dentro del guardado; el sync final
          // único, fuera de la transacción, cubre todo).
          final nowEvents = DateTime.now();
          for (final event in result.events) {
            await _database.insertMatchEvent(
              db.MatchEventsCompanion(
                id: drift.Value(_uuid.v4()),
                matchId: drift.Value(result.matchId),
                minute: drift.Value(event.minute),
                eventType: drift.Value(_mapEventType(event.type)),
                playerId: drift.Value(event.playerId),
                secondaryPlayerId: drift.Value(event.secondaryPlayerId),
                description: drift.Value(event.description),
                createdAt: drift.Value(nowEvents),
              ),
            );
          }

          // R10-FIX: persistir estadísticas de carrera (goles/asistencias/
          // apariciones) a partir de los eventos. Antes, player.goals/
          // appearances nunca se actualizaban → los objetivos de "minutos a
          // canteranos" eran imposibles y el historial mundial no tenía
          // goleadores. (Debe ir ANTES de clearEvents.)
          await _persistCareerStats(result);

          // MEC-P4-15-FIX: aplicar lesiones del partido a la BD para TODOS los
          // partidos (usuario y CPU). Antes solo live_match_screen lo hacía y
          // su cadena estaba muerta: el engine nunca generaba eventos de lesión.
          // Idempotente: saveMatchResult hace return si el partido ya está
          // 'finished', así que no se duplica al re-guardar.
          await _applyInjuriesFromEvents(result);
        });

        // 5. Liberar memoria: limpiar eventos ya persistidos
        result.clearEvents();

        // ✅ LOG
        AppLogger.dataOperation(
          operation: 'UPDATE',
          entity: 'Match',
          details:
              'Result saved: ${result.homeScore}-${result.awayScore} for ${result.matchId}',
        );

        // Final sync after all sub-operations.
        // FIX-AUDIT-H2.1: FUERA de la transacción (red dentro de una
        // transacción SQLite estira la ventana de lock/rollback por latencia).
      } catch (e, st) {
        AppLogger.error(
          'Error saving match result',
          exception: e,
          stackTrace: st,
          code: 'MATCH_RESULT_SAVE_ERROR',
        );
        rethrow;
      }
    });
  }

  /// R10-FIX: persiste estadísticas de carrera a partir de los eventos del
  /// partido (goles, asistencias y apariciones por jugador).
  ///
  /// Los eventos del motor usan ids compuestos 'teamId_Nombre_Apellido'
  /// (match_engine: '${team.id}_${player.name.replaceAll(' ', '_')}'), así
  /// que se resuelven contra la plantilla real por el mismo esquema.
  /// Limitación conocida: solo cuentan apariciones los jugadores con al
  /// menos un evento (los porteros sin intervenciones no se marcan).
  Future<void> _persistCareerStats(MatchResult result) async {
    try {
      // FIX-EVENTOS-PODADOS: usar el historial COMPLETO. Antes solo veía los
      // eventos que quedaban en memoria al terminar: en partidos con >100
      // eventos, los goles/asistencias tempranos (ya persistidos vía
      // onEventsBatch) no contaban para la carrera → pichichi corrupto.
      final events = [...result.archivedEvents, ...result.events];
      if (events.isEmpty) return;

      final homePlayers = await (_database.select(
        _database.players,
      )..where((t) => t.teamId.equals(result.homeTeamId))).get();
      final awayPlayers = await (_database.select(
        _database.players,
      )..where((t) => t.teamId.equals(result.awayTeamId))).get();

      final playersByEventId = <String, db.Player>{
        for (final p in homePlayers)
          '${result.homeTeamId}_${p.name.replaceAll(' ', '_')}': p,
        for (final p in awayPlayers)
          '${result.awayTeamId}_${p.name.replaceAll(' ', '_')}': p,
      };

      final goals = <String, int>{};
      final assists = <String, int>{};
      final appeared = <String>{};

      for (final e in events) {
        if (playersByEventId.containsKey(e.playerId)) {
          appeared.add(e.playerId);
          if (e.type == EventType.goal) {
            goals[e.playerId] = (goals[e.playerId] ?? 0) + 1;
          }
        }
        final assistId = e.secondaryPlayerId;
        if (assistId != null && playersByEventId.containsKey(assistId)) {
          assists[assistId] = (assists[assistId] ?? 0) + 1;
        }
      }

      for (final eventId in appeared) {
        final p = playersByEventId[eventId]!;
        await _database.updatePlayer(
          db.PlayersCompanion(
            id: drift.Value(p.id),
            appearances: drift.Value(p.appearances + 1),
            goals: drift.Value(p.goals + (goals[eventId] ?? 0)),
            assists: drift.Value(p.assists + (assists[eventId] ?? 0)),
            // SEASON-STATS-FIX (v11): acumuladores de temporada en paralelo a
            // los de carrera. El rollover los resetea; alimentan el pichichi
            // histórico y la importancia IA sin inflarse entre temporadas.
            seasonGoals: drift.Value(
              p.seasonGoals + (goals[eventId] ?? 0),
            ),
            seasonAssists: drift.Value(
              p.seasonAssists + (assists[eventId] ?? 0),
            ),
            updatedAt: drift.Value(DateTime.now()),
            // DAT-11-FIX: marcar sucio y versionar (antes las stats de carrera
            // cambiaban localmente pero isSynced seguía true → nunca subían y
            // la versión no reflejaba el cambio).
            isSynced: const drift.Value(false),
            version: drift.Value(p.version + 1),
          ),
        );
      }
    } catch (e, st) {
      // No romper el guardado del partido si falla el tracking de stats
      AppLogger.error(
        'Error persistiendo stats de carrera',
        exception: e,
        stackTrace: st,
        code: 'CAREER_STATS_ERROR',
      );
    }
  }

  /// MEC-P4-15-FIX: aplica los eventos de lesión del partido a los jugadores
  /// (isInjured=true + forma baja). Resuelve los IDs compuestos
  /// 'teamId_Nombre_Apellido' contra las plantillas reales, igual que
  /// [_persistCareerStats].
  Future<void> _applyInjuriesFromEvents(MatchResult result) async {
    try {
      // FIX-EVENTOS-PODADOS: historial completo (ver _persistCareerStats).
      final injuryEvents = [
        ...result.archivedEvents,
        ...result.events,
      ].where((e) => e.type == EventType.injuryMatch).toList();
      if (injuryEvents.isEmpty) return;

      final homePlayers = await (_database.select(
        _database.players,
      )..where((t) => t.teamId.equals(result.homeTeamId))).get();
      final awayPlayers = await (_database.select(
        _database.players,
      )..where((t) => t.teamId.equals(result.awayTeamId))).get();

      final playersByEventId = <String, db.Player>{
        for (final p in homePlayers)
          '${result.homeTeamId}_${p.name.replaceAll(' ', '_')}': p,
        for (final p in awayPlayers)
          '${result.awayTeamId}_${p.name.replaceAll(' ', '_')}': p,
      };

      final injuredIds = <String>{};
      for (final e in injuryEvents) {
        final player = playersByEventId[e.playerId];
        if (player == null || player.isInjured) continue;
        injuredIds.add(player.id);
      }

      for (final playerId in injuredIds) {
        final p = playersByEventId.values.firstWhere(
          (x) => x.id == playerId,
        );
        // FIX-AUDIT-C3: asignar duración real de la baja. Antes solo se ponía
        // isInjured=true sin injuryWeeksRemaining, así que la lesión no
        // caducaba por semanas y getAvailablePlayers (que filtraba solo por
        // esa columna) seguía devolviendo al jugador como disponible.
        // Duración 1-4 semanas (leve-moderada), coherente con el countdown
        // semanal de PlayerDevelopmentEngine.processInjuriesAndRecovery.
        final weeksOut = 1 + DateTime.now().millisecondsSinceEpoch % 4;
        await _database.updatePlayer(
          db.PlayersCompanion(
            id: drift.Value(p.id),
            isInjured: const drift.Value(true),
            injuryType: const drift.Value('match'),
            injuryWeeksRemaining: drift.Value(weeksOut),
            currentForm: const drift.Value(5.0), // Forma baja por lesión
            updatedAt: drift.Value(DateTime.now()),
            isSynced: const drift.Value(false),
            version: drift.Value(p.version + 1),
          ),
        );
        debugPrint(
          '🚑 ${p.name} lesionado en el partido ${result.matchId} '
          '($weeksOut semanas)',
        );
      }
    } catch (e, st) {
      // No romper el guardado del partido si falla la aplicación de lesiones.
      AppLogger.error(
        'Error aplicando lesiones del partido',
        exception: e,
        stackTrace: st,
        code: 'MATCH_INJURIES_ERROR',
      );
    }
  }

  /// Mapea el tipo de evento del engine al formato de BD
  /// Se mapean TODOS los tipos explícitamente: antes el default convertía
  /// córners, faltas, paradas y ocasiones en 'goal', inflando los goles de la
  /// cronología leída desde BD.
  String _mapEventType(EventType engineType) {
    switch (engineType) {
      case EventType.goal:
        return 'goal';
      case EventType.assist:
        return 'assist';
      case EventType.shotOnTarget:
        return 'shot_on_target';
      case EventType.missedChance:
        return 'missed_chance';
      case EventType.bigChance:
        return 'bigChance';
      case EventType.missedShot:
        return 'missed_shot';
      case EventType.yellowCard:
        return 'yellow_card';
      case EventType.redCard:
        return 'red_card';
      case EventType.substitution:
        return 'substitution';
      case EventType.injuryMatch:
        return 'injury';
      case EventType.recoveryBoost:
        return 'recovery_boost';
      case EventType.penalty:
        return 'penalty';
      case EventType.ownGoal:
        return 'ownGoal';
      case EventType.missedPenalty:
        return 'missedPenalty';
      case EventType.saveGoalkeeper:
        return 'saveGoalkeeper';
      case EventType.foul:
        return 'foul';
      case EventType.corner:
        return 'corner';
      case EventType.freeKick:
        return 'free_kick';
      case EventType.offsideFlag:
        return 'offside';
      case EventType.diveAttempt:
        return 'dive_attempt';
    }
  }

  /// Gets all matches for a specific gameweek
  /// [leagueId] - League to filter by
  /// [gameweek] - Gameweek number (1-38)
  /// [limit] - Maximum matches (default 100, typical is ~10 for a 20-team league)
  /// [offset] - Skip matches
  Future<List<db.Matche>> getMatchesByGameweek(
    String leagueId,
    int gameweek, {
    int limit = 100,
    int offset = 0,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    // matchDate contains gameweek as "GW1", "GW2", etc.
    final gw = gameweek.toString().padLeft(2, '0');
    return await (_database.select(_database.matches)
          ..where(
            (tbl) =>
                tbl.isActive.equals(true) &
                tbl.userId.equals(userId) &
                tbl.competition.equals(leagueId) &
                tbl.matchDate.equals('GW$gw'),
          )
          ..limit(limit, offset: offset))
        .get();
  }

  /// Obtiene el próximo partido del equipo del usuario
  Future<db.Matche?> getNextMatchForTeam(
    String teamId, {
    String? leagueId,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return null;

    final query = _database.select(_database.matches)
      ..where(
        (tbl) =>
            tbl.isActive.equals(true) &
            tbl.userId.equals(userId) &
            tbl.status.equals('scheduled') &
            (tbl.homeTeamId.equals(teamId) | tbl.awayTeamId.equals(teamId)),
      );

    if (leagueId != null && leagueId.isNotEmpty) {
      query.where((tbl) => tbl.competition.equals(leagueId));
    }

    final matches =
        await (query
              ..orderBy([(t) => drift.OrderingTerm.asc(t.matchDate)])
              ..limit(1))
            .get();

    return matches.isNotEmpty ? matches.first : null;
  }

  /// Obtiene el último partido jugado del equipo del usuario
  Future<db.Matche?> getLastMatchForTeam(
    String teamId, {
    String? leagueId,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return null;

    final query = _database.select(_database.matches)
      ..where(
        (tbl) =>
            tbl.isActive.equals(true) &
            tbl.userId.equals(userId) &
            tbl.status.equals('finished') &
            (tbl.homeTeamId.equals(teamId) | tbl.awayTeamId.equals(teamId)),
      );

    if (leagueId != null && leagueId.isNotEmpty) {
      query.where((tbl) => tbl.competition.equals(leagueId));
    }

    final matches =
        await (query
              ..orderBy([(t) => drift.OrderingTerm.desc(t.matchDate)])
              ..limit(1))
            .get();

    return matches.isNotEmpty ? matches.first : null;
  }
}
