import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../../models/player_model.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';
import '../../core/concurrency/operation_lock.dart';
import '../../core/logging/app_logger.dart';
import '../../core/services/game_clock.dart';

class PlayerRepository {
  final db.AppDatabase _database;
  final FirebaseService? _firebaseService;
  final _uuid = const Uuid();

  PlayerRepository({
    required db.AppDatabase database,
    FirebaseService? firebaseService,
  }) : _database = database,
       _firebaseService = firebaseService;

  // Helper for sync in test mode
  // ── Get All Players ───────────────────────────────────────────────────────

  /// Gets all players with pagination support
  /// [limit] - Maximum number of players to return (default 100)
  /// [offset] - Number of players to skip (default 0)
  ///
  /// IMPORTANT: Always use pagination to prevent memory exhaustion.
  /// Large queries without limits can crash the app with 10k+ players.
  Future<List<db.Player>> getAllPlayers({
    int limit = 100,
    int offset = 0,
  }) async {
    final userId = _firebaseService?.localUserId;

    if (userId == null) {
      // Test mode: no userId filter, but respect limit/offset for pagination
      return await (_database.select(_database.players)
            ..limit(limit, offset: offset)
            ..where((t) => t.isActive.equals(true))
            ..orderBy([(t) => drift.OrderingTerm.desc(t.rating)]))
          .get();
    }

    return await (_database.select(_database.players)
          ..limit(limit, offset: offset)
          ..where((t) => t.isActive.equals(true))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.rating)])
          ..where((t) => t.userId.equals(userId)))
        .get();
  }

  /// La media cambia al desarrollar jugadores. Recorrer por id evita que
  /// un jugador cambie de página y se procese dos veces o se omita.
  /// Cada página se lee y escribe en una transacción breve. Drift reutiliza
  /// el UPDATE preparado y emite una sola invalidación para toda la página.
  Future<int> applyPlayerDevelopment(
    db.PlayersCompanion? Function(db.Player) calculate, {
    int minimumAge = 0,
  }) async {
    const pageSize = 200;
    final userId = _firebaseService?.localUserId;
    final table = _database.players;
    String? cursor;
    var processed = 0;
    while (true) {
      final count = await _database.transaction(() async {
        final query = _database.select(table)
          ..where((t) => t.isActive.equals(true))
          ..where(
            (t) =>
                t.transferStatus.isNull() |
                t.transferStatus.equals('retired').not(),
          )
          ..where((t) => t.age.isBiggerOrEqualValue(minimumAge))
          ..orderBy([(t) => drift.OrderingTerm.asc(t.id)])
          ..limit(pageSize);
        if (userId != null) query.where((t) => t.userId.equals(userId));
        final last = cursor;
        if (last != null) query.where((t) => t.id.isBiggerThanValue(last));
        final page = await query.get();
        if (page.isEmpty) return 0;
        cursor = page.last.id;
        final now = DateTime.now();
        await _database.batch((batch) {
          for (final player in page) {
            final changes = calculate(player);
            if (changes == null) continue;
            batch.update(
              table,
              changes.copyWith(
                version: drift.Value(player.version + 1),
                updatedAt: drift.Value(now),
                isSynced: const drift.Value(false),
              ),
              where: (t) => t.id.equals(player.id),
            );
          }
        });
        return page.length;
      });
      processed += count;
      if (count < pageSize) return processed;
    }
  }

  /// Gets count of all players (for pagination UI)
  Future<int> getPlayerCount() async {
    final userId = _firebaseService?.localUserId;

    final query = _database.select(_database.players)
      ..where((t) => t.isActive.equals(true));
    if (userId != null) {
      query.where((t) => t.userId.equals(userId));
    }

    return await query.get().then((players) => players.length);
  }

  // ── Get Player by ID ──────────────────────────────────────────────────────

  Future<db.Player?> getPlayer(String id) async {
    return await _database.getPlayer(id);
  }

  // ── Create Player ─────────────────────────────────────────────────────────

  Future<void> createPlayer({
    required String name,
    required String imagePath,
    required String nationality,
    required PlayerPosition position,
    required String positionDetail,
    required int salary,
    required int rating,
    bool isFavourite = false,
    bool isHot = false,
    bool isInjured = false,
    bool isYoungPlayer = false,
    bool isGrayscale = false,
    int? speed,
    int? technique,
    int? physical,
    List<PlayerSkillChip>? skills,
    // NEW FIELDS - Fase 1
    required int age,
    required String birthDate,
    int? heightCm,
    int? weightKg,
    required String contractEndDate,
    required int contractYearsRemaining,
    int? releaseClause,
    required int marketValue,
    String transferStatus = 'not_for_sale',
    double currentForm = 7.0,
    int morale = 75,
    int fitnessLevel = 100,
    String? injuryType,
    int injuryWeeksRemaining = 0,
    required int potential,
    int yearsAtClub = 0,
    int appearances = 0,
    int goals = 0,
    int assists = 0,
  }) async {
    // 🔒 CRITICAL: Serialize player creation to prevent UUID collisions (granular per user)
    final userId = _firebaseService?.localUserId;
    if (userId == null) {
      AppLogger.throwEntityNotFound(
        entityId: 'local_user',
        entityType: 'LocalDB',
      );
    }

    await operationLock.acquire('player_create_$userId', () async {
      try {
        final playerId = _uuid.v4();
        final now = DateTime.now();

        // ✅ EXECUTE
        final player = db.PlayersCompanion(
          id: drift.Value(playerId),
          name: drift.Value(name),
          imagePath: drift.Value(imagePath),
          nationality: drift.Value(nationality),
          position: drift.Value(position.name),
          positionDetail: drift.Value(positionDetail),
          salary: drift.Value(salary),
          rating: drift.Value(rating),
          isFavourite: drift.Value(isFavourite),
          isHot: drift.Value(isHot),
          isInjured: drift.Value(isInjured),
          isYoungPlayer: drift.Value(isYoungPlayer),
          isGrayscale: drift.Value(isGrayscale),
          speed: drift.Value(speed),
          technique: drift.Value(technique),
          physical: drift.Value(physical),
          // NEW FIELDS
          age: drift.Value(age),
          birthDate: drift.Value(birthDate),
          heightCm: drift.Value(heightCm),
          weightKg: drift.Value(weightKg),
          contractEndDate: drift.Value(contractEndDate),
          contractYearsRemaining: drift.Value(contractYearsRemaining),
          releaseClause: drift.Value(releaseClause),
          marketValue: drift.Value(marketValue),
          transferStatus: drift.Value(transferStatus),
          currentForm: drift.Value(currentForm),
          morale: drift.Value(morale),
          fitnessLevel: drift.Value(fitnessLevel),
          injuryType: drift.Value(injuryType),
          injuryWeeksRemaining: drift.Value(injuryWeeksRemaining),
          potential: drift.Value(potential),
          yearsAtClub: drift.Value(yearsAtClub),
          appearances: drift.Value(appearances),
          goals: drift.Value(goals),
          assists: drift.Value(assists),
          createdAt: drift.Value(now),
          updatedAt: drift.Value(now),
          isSynced: const drift.Value(false),
          userId: drift.Value(userId),
        );

        await _database.insertPlayer(player);

        // ✅ LOG
        AppLogger.dataOperation(
          operation: 'CREATE',
          entity: 'Player',
          details: 'playerId: $playerId, name: $name',
        );

        // Trigger sync
      } catch (e, st) {
        AppLogger.error(
          'Error creating player',
          exception: e,
          stackTrace: st,
          code: 'PLAYER_CREATE_ERROR',
        );
        rethrow;
      }
    });
  }

  // ── Update Player ─────────────────────────────────────────────────────────

  Future<void> updatePlayer(
    String id, {
    String? name,
    String? imagePath,
    String? nationality,
    PlayerPosition? position,
    String? positionDetail,
    String? teamId,
    bool clearTeamId = false,
    int? salary,
    int? rating,
    bool? isFavourite,
    bool? isHot,
    bool? isInjured,
    bool? isYoungPlayer,
    bool? isGrayscale,
    int? speed,
    int? technique,
    int? physical,
    // NEW FIELDS - Fase 1
    int? age,
    String? birthDate,
    int? heightCm,
    int? weightKg,
    String? contractEndDate,
    int? contractYearsRemaining,
    int? releaseClause,
    int? marketValue,
    String? transferStatus,
    double? currentForm,
    int? morale,
    int? fitnessLevel,
    String? injuryType,
    int? injuryWeeksRemaining,
    int? potential,
    int? yearsAtClub,
    int? appearances,
    int? goals,
    int? assists,
  }) async {
    // 🔒 FIX-AUDIT-H5.1: lock + UPDATE PARCIAL.
    // Antes este método (el más frecuente del juego) leía un snapshot,
    // reconstruía la FILA COMPLETA con `campo ?? existing.campo` y la
    // reescribía sin lock: dos updates concurrentes (desarrollo semanal vs
    // moral vs lesión) se pisaban mutuamente y revertían campos que nadie
    // estaba tocando (lost updates). Ahora:
    //  1) operationLock serializa las acciones individuales por jugador.
    //  2) El companion SOLO lleva los campos pasados → Drift escribe un
    //     UPDATE parcial y los campos ausentes jamás se sobreescriben.
    await operationLock.acquire('player_update_$id', () async {
      try {
        final updated = db.PlayersCompanion(
          name: name != null ? drift.Value(name) : const drift.Value.absent(),
          imagePath: imagePath != null
              ? drift.Value(imagePath)
              : const drift.Value.absent(),
          nationality: nationality != null
              ? drift.Value(nationality)
              : const drift.Value.absent(),
          position: position != null
              ? drift.Value(position.name)
              : const drift.Value.absent(),
          positionDetail: positionDetail != null
              ? drift.Value(positionDetail)
              : const drift.Value.absent(),
          salary: salary != null
              ? drift.Value(salary)
              : const drift.Value.absent(),
          rating: rating != null
              ? drift.Value(rating)
              : const drift.Value.absent(),
          isFavourite: isFavourite != null
              ? drift.Value(isFavourite)
              : const drift.Value.absent(),
          isHot: isHot != null
              ? drift.Value(isHot)
              : const drift.Value.absent(),
          isInjured: isInjured != null
              ? drift.Value(isInjured)
              : const drift.Value.absent(),
          isYoungPlayer: isYoungPlayer != null
              ? drift.Value(isYoungPlayer)
              : const drift.Value.absent(),
          isGrayscale: isGrayscale != null
              ? drift.Value(isGrayscale)
              : const drift.Value.absent(),
          speed: speed != null
              ? drift.Value(speed)
              : const drift.Value.absent(),
          technique: technique != null
              ? drift.Value(technique)
              : const drift.Value.absent(),
          physical: physical != null
              ? drift.Value(physical)
              : const drift.Value.absent(),
          // NEW FIELDS
          age: age != null ? drift.Value(age) : const drift.Value.absent(),
          birthDate: birthDate != null
              ? drift.Value(birthDate)
              : const drift.Value.absent(),
          heightCm: heightCm != null
              ? drift.Value(heightCm)
              : const drift.Value.absent(),
          weightKg: weightKg != null
              ? drift.Value(weightKg)
              : const drift.Value.absent(),
          contractEndDate: contractEndDate != null
              ? drift.Value(contractEndDate)
              : const drift.Value.absent(),
          contractYearsRemaining: contractYearsRemaining != null
              ? drift.Value(contractYearsRemaining)
              : const drift.Value.absent(),
          releaseClause: releaseClause != null
              ? drift.Value(releaseClause)
              : const drift.Value.absent(),
          marketValue: marketValue != null
              ? drift.Value(marketValue)
              : const drift.Value.absent(),
          transferStatus: transferStatus != null
              ? drift.Value(transferStatus)
              : const drift.Value.absent(),
          currentForm: currentForm != null
              ? drift.Value(currentForm)
              : const drift.Value.absent(),
          morale: morale != null
              ? drift.Value(morale)
              : const drift.Value.absent(),
          fitnessLevel: fitnessLevel != null
              ? drift.Value(fitnessLevel)
              : const drift.Value.absent(),
          injuryType: injuryType != null
              ? drift.Value(injuryType)
              : const drift.Value.absent(),
          injuryWeeksRemaining: injuryWeeksRemaining != null
              ? drift.Value(injuryWeeksRemaining)
              : const drift.Value.absent(),
          potential: potential != null
              ? drift.Value(potential)
              : const drift.Value.absent(),
          yearsAtClub: yearsAtClub != null
              ? drift.Value(yearsAtClub)
              : const drift.Value.absent(),
          appearances: appearances != null
              ? drift.Value(appearances)
              : const drift.Value.absent(),
          goals: goals != null
              ? drift.Value(goals)
              : const drift.Value.absent(),
          assists: assists != null
              ? drift.Value(assists)
              : const drift.Value.absent(),
          // B10-FIX: clearTeamId mueve al jugador al pool de agentes libres.
          // IMPORTANTE: Players.teamId es NOT NULL (database.dart), así que NO
          // se puede escribir NULL: se usa el centinela 'free_agent' (misma
          // convención que el generador de agentes libres del mercado).
          teamId: clearTeamId
              ? const drift.Value('free_agent')
              : (teamId != null
                    ? drift.Value(teamId)
                    : const drift.Value.absent()),
          updatedAt: drift.Value(DateTime.now()),
          isSynced: const drift.Value(false),
        );

        // La actualización por lotes puede intercalarse con las acciones
        // individuales. Incrementar la versión sobre la fila real en SQLite.
        final table = _database.players;
        final columns = updated.toColumns(true)
          ..['version'] = table.version + const drift.Constant(1);
        final affected =
            await (_database.update(table)
                  ..where((t) => t.id.equals(id) & t.isActive.equals(true)))
                .write(drift.RawValuesInsertable<db.Player>(columns));
        if (affected == 0) {
          AppLogger.throwEntityNotFound(entityId: id, entityType: 'Player');
        }

        // ✅ LOG
        AppLogger.dataOperation(
          operation: 'UPDATE',
          entity: 'Player',
          details: 'playerId: $id',
        );
      } catch (e, st) {
        AppLogger.error(
          'Error updating player',
          exception: e,
          stackTrace: st,
          code: 'PLAYER_UPDATE_ERROR',
        );
        rethrow;
      }
    });
  }

  // ── Delete Player ─────────────────────────────────────────────────────────

  Future<void> deletePlayer(String id) async {
    // 🔒 CRITICAL: Serialize deletion to ensure DB+Firebase consistency
    await operationLock.acquire('player_delete_$id', () async {
      try {
        // ✅ VALIDATE
        final player = await _database.getPlayer(id);
        if (player == null) {
          AppLogger.throwEntityNotFound(entityId: id, entityType: 'Player');
        }

        // ✅ EXECUTE
        // Soft delete: mark as inactive with deletion timestamp
        // SYNC-FIX-TOMBSTONE: la fila marcada como borrada debe quedar SUCIA
        // (isSynced=false) para que el sync suba la lápida al cloud. Antes
        // quedaba "sincronizada": siendo invitado u offline el DELETE remoto
        // nunca ocurría ni se reintentaba, y en restauración multi-dispositivo
        // el jugador resucitaba (además de romper la descarga, ver
        // getPlayerIncludingDeleted).
        final updated = db.PlayersCompanion(
          id: drift.Value(id),
          deletedAt: drift.Value(DateTime.now()),
          isActive: drift.Value(false),
          version: drift.Value(player.version + 1),
          updatedAt: drift.Value(DateTime.now()),
          isSynced: const drift.Value(false),
        );

        await _database.updatePlayer(updated);

        // OFFLINE-ONLY: antes se encaba el borrado al cloud aquí; ya no hay
        // backend. El soft-delete local es la fuente de verdad.

        // ✅ LOG
        AppLogger.dataOperation(
          operation: 'DELETE',
          entity: 'Player',
          details: 'playerId: $id (soft delete)',
        );
      } catch (e, st) {
        AppLogger.error(
          'Error deleting player',
          exception: e,
          stackTrace: st,
          code: 'PLAYER_DELETE_ERROR',
        );
        rethrow;
      }
    });
  }

  // ── Get Player Skills ─────────────────────────────────────────────────────

  Future<db.PlayerSkill?> getPlayerSkills(String playerId) async {
    return await _database.getPlayerSkills(playerId);
  }

  // ── Watch Players (Stream) ────────────────────────────────────────────────

  Stream<List<db.Player>> watchPlayers() {
    final userId = _firebaseService?.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.players)
          ..where((tbl) => tbl.isActive.equals(true))
          ..where((tbl) => tbl.userId.equals(userId)))
        .watch();
  }

  /// MARKET-SQL-FIX: jugadores COMPRABLES con las condiciones de mercado
  /// aplicadas EN SQL. Antes el mercado hacía `watchPlayers()` (TODA la tabla:
  /// miles de filas tras varias temporadas, incluidos retirados, vendidos y
  /// la propia plantilla) ×4 pestañas y filtraba en cliente. Ahora la BD solo
  /// emite lo realmente comprable; los filtros interactivos (posición,
  /// búsqueda, orden) siguen en cliente por ser volátiles.
  Stream<List<db.Player>> watchMarketPlayers({required String excludeTeamId}) {
    final userId = _firebaseService?.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.players)..where(
          (tbl) =>
              tbl.isActive.equals(true) &
              tbl.userId.equals(userId) &
              tbl.teamId.equals(excludeTeamId).not() &
              tbl.teamId.equals('').not() &
              tbl.teamId.equals('free_agent').not() &
              (tbl.transferStatus.isNull() |
                  (tbl.transferStatus.equals('completed').not() &
                      tbl.transferStatus.equals('retired').not())),
        ))
        .watch();
  }

  /// MARKET-SQL-FIX: agentes libres disponibles (sin equipo o pseudo-equipo
  /// 'free_agent', excluyendo retirados), filtrado EN SQL.
  Stream<List<db.Player>> watchFreeAgents() {
    final userId = _firebaseService?.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.players)..where(
          (tbl) =>
              tbl.isActive.equals(true) &
              tbl.userId.equals(userId) &
              (tbl.teamId.equals('') | tbl.teamId.equals('free_agent')) &
              tbl.transferStatus.equals('retired').not(),
        ))
        .watch();
  }

  // ── Season baseline ratings (for objectives) ─────────────────────────────

  /// Ensures that the baseline rating snapshot exists for every player in
  /// [teamId] for the given [season].
  ///
  /// This is idempotent and safe to call multiple times.
  Future<void> ensureSeasonRatingBaselines({
    required String season,
    required String teamId,
  }) async {
    final userId = _firebaseService?.localUserId;
    if (userId == null) return;

    final players = await getPlayersByTeam(teamId);
    if (players.isEmpty) return;

    final now = DateTime.now();

    for (final p in players) {
      final existing =
          await (_database.select(_database.seasonPlayerRatings)..where(
                (t) =>
                    t.userId.equals(userId) &
                    t.season.equals(season) &
                    t.playerId.equals(p.id),
              ))
              .getSingleOrNull();

      if (existing != null) {
        // OBJ-FIX: backfill de baselineAppearances para filas creadas antes
        // de v10 (quedaron con null). Se toma el total actual como punto de
        // partida para no contar minutos de temporadas anteriores.
        if (existing.baselineAppearances == null) {
          await (_database.update(_database.seasonPlayerRatings)..where(
                (t) =>
                    t.userId.equals(userId) &
                    t.season.equals(season) &
                    t.playerId.equals(p.id),
              ))
              .write(
                db.SeasonPlayerRatingsCompanion(
                  baselineAppearances: drift.Value(p.appearances),
                  updatedAt: drift.Value(now),
                ),
              );
        }
        continue;
      }

      await _database
          .into(_database.seasonPlayerRatings)
          .insert(
            db.SeasonPlayerRatingsCompanion.insert(
              userId: userId,
              season: season,
              playerId: p.id,
              baselineRating: p.rating,
              baselineAppearances: drift.Value(p.appearances),
              createdAt: now,
              updatedAt: now,
            ),
          );
    }
  }

  /// Returns a map playerId -> baselineRating for the given [season].
  Future<Map<String, int>> getSeasonRatingBaselines({
    required String season,
    required Iterable<String> playerIds,
  }) async {
    final userId = _firebaseService?.localUserId;
    if (userId == null) return {};

    final ids = playerIds.toList();
    if (ids.isEmpty) return {};

    final rows =
        await (_database.select(_database.seasonPlayerRatings)..where(
              (t) =>
                  t.userId.equals(userId) &
                  t.season.equals(season) &
                  t.playerId.isIn(ids),
            ))
            .get();

    return {for (final r in rows) r.playerId: r.baselineRating};
  }

  /// OBJ-FIX: devuelve un map playerId -> apariciones acumuladas al iniciar
  /// la temporada, para medir objetivos "minutos a canteranos" por temporada.
  Future<Map<String, int>> getSeasonAppearanceBaselines({
    required String season,
    required Iterable<String> playerIds,
  }) async {
    final userId = _firebaseService?.localUserId;
    if (userId == null) return {};

    final ids = playerIds.toList();
    if (ids.isEmpty) return {};

    final rows =
        await (_database.select(_database.seasonPlayerRatings)..where(
              (t) =>
                  t.userId.equals(userId) &
                  t.season.equals(season) &
                  t.playerId.isIn(ids),
            ))
            .get();

    return {
      for (final r in rows)
        if (r.baselineAppearances != null) r.playerId: r.baselineAppearances!,
    };
  }

  // ── Youth promotions (OBJ-FIX) ────────────────────────────────────────────

  /// Registra la promoción de un canterano al primer equipo en [season].
  /// Idempotente por (userId, season, playerId).
  Future<void> recordYouthPromotion({
    required String season,
    required String playerId,
    required String playerName,
  }) async {
    final userId = _firebaseService?.localUserId;
    if (userId == null) return;

    final existing =
        await (_database.select(_database.youthPromotions)..where(
              (t) =>
                  t.userId.equals(userId) &
                  t.season.equals(season) &
                  t.playerId.equals(playerId),
            ))
            .getSingleOrNull();
    if (existing != null) return;

    await _database
        .into(_database.youthPromotions)
        .insert(
          db.YouthPromotionsCompanion.insert(
            userId: userId,
            season: season,
            playerId: playerId,
            playerName: playerName,
            createdAt: DateTime.now(),
          ),
        );
  }

  /// Cuenta las promociones de canteranos registradas en [season].
  Future<int> countYouthPromotions({required String season}) async {
    final userId = _firebaseService?.localUserId;
    if (userId == null) return 0;

    final count =
        await (_database.selectOnly(_database.youthPromotions)
              ..addColumns([_database.youthPromotions.playerId.count()])
              ..where(
                _database.youthPromotions.userId.equals(userId) &
                    _database.youthPromotions.season.equals(season),
              ))
            .getSingleOrNull();

    return count?.read(_database.youthPromotions.playerId.count()) ?? 0;
  }

  // ── Watch Players by Team (Stream) ────────────────────────────────────────

  Stream<List<db.Player>> watchPlayersByTeam(String teamId) {
    final userId = _firebaseService?.localUserId;
    if (userId == null) {
      // Test mode (or no auth context): return players only by team.
      return (_database.select(_database.players)
            ..where((tbl) => tbl.isActive.equals(true))
            ..where((tbl) => tbl.teamId.equals(teamId))
            ..orderBy([(t) => drift.OrderingTerm.desc(t.rating)]))
          .watch();
    }

    return (_database.select(_database.players)
          ..where((tbl) => tbl.isActive.equals(true))
          ..where(
            (tbl) => tbl.userId.equals(userId) & tbl.teamId.equals(teamId),
          )
          ..orderBy([(t) => drift.OrderingTerm.desc(t.rating)]))
        .watch();
  }

  // ── Create Player Fast (batch import, no sync) ────────────────────────────

  /// Temporada simulada actual (para derivar contratos/nacimientos coherentes
  /// con el reloj de juego). Fallback '2024/2025' si no hay partida creada.
  Future<String> _currentSeasonOrDefault() async {
    try {
      final userId = _firebaseService?.localUserId;
      final query = _database.select(_database.gameStates);
      if (userId != null) {
        query.where((t) => t.userId.equals(userId));
      }
      final gs = await query.getSingleOrNull();
      final s = gs?.currentSeason;
      if (s != null && s.isNotEmpty) return s;
    } catch (e) {
      // Sin partida legible: usar el default del GameClock.
      AppLogger.info(
        'player_repo: sin GameState legible, temporada por defecto: $e',
      );
    }
    return '2024/2025';
  }

  Future<String> createPlayerFast({
    required String teamId,
    required String name,
    required String position,
    required String positionDetail,
    required String nationality,
    required int age,
    required int rating,
    required int potential,
    required int marketValue,
    required int salary,
  }) async {
    // USERID-FIX: garantizar identidad real antes de insertar. El
    // localUserId es 'guest_<uuid>'/'test_user'; el antiguo fallback literal
    // 'guest' insertaba jugadores INVISIBLES para cualquier filtro userId.
    final firebase = _firebaseService;
    var userId = firebase?.localUserId ?? firebase?.currentUserId;
    if (userId == null || userId.isEmpty) {
      // Mismo camino que DataManager.initialize: garantizar id invitado.
      try {
        await firebase?.ensureGuestUserId();
      } catch (_) {}
      userId = firebase?.localUserId ?? firebase?.currentUserId;
    }
    userId ??= 'guest'; // Último recurso: SOLO tests sin FirebaseService.
    final playerId = _uuid.v4();
    final now = DateTime.now();

    // FIX-CONTRATO-SIM: derivar nacimiento y contrato de la TEMPORADA
    // SIMULADA actual. Antes: '2026-06-30' hardcodeado con 1 año restante →
    // en carreras futuras TODO jugador generado figuraba "contrato por
    // vencer" para siempre (contractScore=1.0) y la IA lo vendía barato;
    // además birthDate se anclaba al año REAL y divergía del campo age
    // simulado (+1 por temporada en el lifecycle).
    final season = await _currentSeasonOrDefault();
    final startYear = GameClock.seasonStartYear(season);
    // Canteranos firman más largo (3 años); el resto 2 años.
    final contractYears = age <= 18 ? 3 : 2;

    final player = db.PlayersCompanion(
      id: drift.Value(playerId),
      name: drift.Value(name),
      imagePath: const drift.Value(''),
      nationality: drift.Value(nationality),
      position: drift.Value(position),
      positionDetail: drift.Value(positionDetail),
      teamId: drift.Value(teamId),
      salary: drift.Value(salary),
      rating: drift.Value(rating),
      isFavourite: const drift.Value(false),
      isHot: const drift.Value(false),
      isInjured: const drift.Value(false),
      isYoungPlayer: drift.Value(age <= 21),
      isGrayscale: const drift.Value(false),
      age: drift.Value(age),
      birthDate: drift.Value('${startYear - age}-06-15'),
      contractEndDate: drift.Value('${startYear + contractYears}-06-30'),
      contractYearsRemaining: drift.Value(contractYears),
      marketValue: drift.Value(marketValue),
      potential: drift.Value(potential),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isSynced: const drift.Value(false),
      userId: drift.Value(userId),
    );

    // TX-FIX: jugador + skills en UNA transacción. Antes dos inserts
    // independientes: un fallo a mitad dejaba un jugador sin fila de skills
    // (stats nulas → rutas de reparación y ratings corruptos).
    await _database.transaction(() async {
      await _database.insertPlayer(player);

      // Crear PlayerSkills basadas en posición y rating
      final skillsId = _uuid.v4();
      final s = _skillsForPosition(position, rating);
      final now2 = DateTime.now();
      await _database.insertPlayerSkills(
        db.PlayerSkillsCompanion(
          id: drift.Value(skillsId),
          playerId: drift.Value(playerId),
          pace: drift.Value(s[0]),
          shooting: drift.Value(s[1]),
          passing: drift.Value(s[2]),
          dribbling: drift.Value(s[3]),
          defending: drift.Value(s[4]),
          physical: drift.Value(s[5]),
          tackling: drift.Value(s[6]),
          positioning: drift.Value(s[7]),
          vision: drift.Value(s[8]),
          crossing: drift.Value(s[9]),
          finishing: drift.Value(s[10]),
          heading: drift.Value(s[11]),
          shortPassing: drift.Value(s[12]),
          longPassing: drift.Value(s[13]),
          ballControl: drift.Value(s[14]),
          acceleration: drift.Value(s[15]),
          stamina: drift.Value(s[16]),
          strength: drift.Value(s[17]),
          aggression: drift.Value(s[18]),
          composure: drift.Value(s[19]),
          createdAt: drift.Value(now2),
          updatedAt: drift.Value(now2),
          isSynced: const drift.Value(false),
        ),
      );
    });

    return playerId;
  }

  // ── Skills helper ─────────────────────────────────────────────────────────

  /// Genera 20 atributos de habilidad según posición y rating general.
  /// Orden: pace, shooting, passing, dribbling, defending, physical,
  ///        tackling, positioning, vision, crossing, finishing, heading,
  ///        shortPassing, longPassing, ballControl, acceleration,
  ///        stamina, strength, aggression, composure
  List<int> _skillsForPosition(String position, int r) {
    int c(int v) => v.clamp(30, 99);
    switch (position) {
      case 'portero':
        return [
          c(r - 5),
          c(r - 35),
          c(r - 5),
          c(r - 25),
          c(r + 5),
          c(r + 5),
          c(r - 10),
          c(r + 15),
          c(r - 5),
          c(r - 25),
          c(r - 35),
          c(r - 5),
          c(r - 5),
          c(r),
          c(r - 15),
          c(r - 5),
          c(r),
          c(r + 5),
          c(r),
          c(r + 10),
        ];
      case 'defensa':
        return [
          c(r - 10),
          c(r - 22),
          c(r - 5),
          c(r - 15),
          c(r + 15),
          c(r + 10),
          c(r + 15),
          c(r + 10),
          c(r),
          c(r - 10),
          c(r - 22),
          c(r + 15),
          c(r - 5),
          c(r),
          c(r - 5),
          c(r - 10),
          c(r + 5),
          c(r + 15),
          c(r + 10),
          c(r),
        ];
      case 'medio':
        return [
          c(r),
          c(r - 5),
          c(r + 10),
          c(r),
          c(r + 5),
          c(r + 5),
          c(r),
          c(r + 5),
          c(r + 10),
          c(r),
          c(r - 10),
          c(r),
          c(r + 10),
          c(r + 5),
          c(r + 5),
          c(r),
          c(r + 10),
          c(r),
          c(r),
          c(r + 5),
        ];
      default: // delantero
        return [
          c(r + 5),
          c(r + 15),
          c(r - 5),
          c(r + 10),
          c(r - 22),
          c(r),
          c(r - 22),
          c(r + 15),
          c(r),
          c(r - 5),
          c(r + 15),
          c(r),
          c(r - 5),
          c(r - 10),
          c(r + 5),
          c(r + 10),
          c(r - 5),
          c(r),
          c(r + 5),
          c(r + 10),
        ];
    }
  }

  // ── Sync Players ──────────────────────────────────────────────────────────

  Future<void> syncPlayers() async {}

  // ════════════════════════════════════════════════════════════════════════════
  // FASE 2: Métodos para Match Engine
  // ════════════════════════════════════════════════════════════════════════════

  /// Gets all players for a specific team with pagination
  /// [teamId] - Team ID to filter by
  /// [limit] - Maximum number of players (default 100, typical squad 25)
  /// [offset] - Number of players to skip
  Future<List<db.Player>> getPlayersByTeam(
    String teamId, {
    int limit = 100,
    int offset = 0,
  }) async {
    final userId = _firebaseService?.localUserId;

    final query = _database.select(_database.players)
      ..where((tbl) => tbl.isActive.equals(true))
      ..where((tbl) => tbl.teamId.equals(teamId))
      ..orderBy([(t) => drift.OrderingTerm.desc(t.rating)])
      ..limit(limit, offset: offset);

    if (userId != null) {
      query.where((tbl) => tbl.userId.equals(userId));
    }

    return await query.get();
  }

  /// Gets player count for a specific team
  Future<int> getPlayerCountByTeam(String teamId) async {
    final userId = _firebaseService?.localUserId;

    final query = _database.select(_database.players)
      ..where((tbl) => tbl.isActive.equals(true))
      ..where((tbl) => tbl.teamId.equals(teamId));

    if (userId != null) {
      query.where((tbl) => tbl.userId.equals(userId));
    }

    return await query.get().then((players) => players.length);
  }

  // ── Get Players By Teams (Batch) ──────────────────────────────────────────
  /// Gets all players for multiple teams in a single query
  /// Returns a map of teamId -> list of players
  ///
  /// Performance: O(n * m) where n = teams, m = players per team
  /// vs O(n * m * r) for individual queries (r = DB roundtrip time)
  ///
  /// Replaces 38 sequential `getPlayersByTeam()` calls with 1 query
  Future<Map<String, List<db.Player>>> getPlayersByTeams(
    Set<String> teamIds,
  ) async {
    if (teamIds.isEmpty) return {};

    final userId = _firebaseService?.localUserId;

    // Fetch all players for all teams
    final query = _database.select(_database.players)
      ..where((tbl) => tbl.isActive.equals(true))
      ..where((tbl) => tbl.teamId.isIn(teamIds.toList()));

    if (userId != null) {
      query.where((tbl) => tbl.userId.equals(userId));
    }

    final allPlayers = await query.get();

    // Group by teamId
    final result = <String, List<db.Player>>{};
    for (final teamId in teamIds) {
      result[teamId] = [];
    }

    for (final player in allPlayers) {
      result[player.teamId]?.add(player);
    }

    // Sort each team's players by rating
    for (final teamId in result.keys) {
      result[teamId]!.sort((a, b) => b.rating.compareTo(a.rating));
    }

    return result;
  }

  // ── Get Available Players (not injured) ───────────────────────────────────

  Future<List<db.Player>> getAvailablePlayers({String? teamId}) async {
    var query = _database.select(_database.players)
      ..where(
        (tbl) =>
            // DAT-05-FIX: excluir soft-deleted (isActive=false); antes la IA y
            // los scouts veían jugadores "borrados".
            tbl.isActive.equals(true) &
            // FIX-AUDIT-C3: excluir también a los lesionados reales. Antes el
            // filtro solo miraba injuryWeeksRemaining (columna que NADIE
            // asignaba >0), así que un jugador con isInjured=true seguía
            // apareciendo como disponible para alineaciones, IA y scouts.
            tbl.isInjured.equals(false) &
            (tbl.injuryWeeksRemaining.equals(0) |
                tbl.injuryWeeksRemaining.isNull()),
      );

    if (teamId != null) {
      query = query..where((tbl) => tbl.teamId.equals(teamId));
    }

    return await query.get();
  }

  /// Convierte db.Player a Player model para el engine
  Player dbPlayerToModel(db.Player dbPlayer) {
    PlayerPosition position;
    switch (dbPlayer.position.toLowerCase()) {
      case 'delantero':
      case 'st':
      case 'cf':
      case 'fw':
        position = PlayerPosition.delantero;
        break;
      case 'medio':
      case 'cm':
      case 'cdm':
      case 'cam':
      case 'mf':
        position = PlayerPosition.medio;
        break;
      case 'defensa':
      case 'cb':
      case 'lb':
      case 'rb':
      case 'df':
        position = PlayerPosition.defensa;
        break;
      case 'portero':
      case 'gk':
        position = PlayerPosition.portero;
        break;
      default:
        position = PlayerPosition.medio;
    }

    return Player(
      name: dbPlayer.name,
      imagePath: dbPlayer.imagePath ?? '',
      nationality: dbPlayer.nationality ?? '',
      position: position,
      positionDetail: dbPlayer.positionDetail ?? '',
      salary: dbPlayer.salary,
      rating: dbPlayer.rating,
      isFavourite: dbPlayer.isFavourite,
      isHot: dbPlayer.isHot,
      isInjured: dbPlayer.isInjured,
      isYoungPlayer: dbPlayer.isYoungPlayer,
      isGrayscale: dbPlayer.isGrayscale,
      expandedStats:
          dbPlayer.speed != null &&
              dbPlayer.technique != null &&
              dbPlayer.physical != null
          ? PlayerStats(
              speed: dbPlayer.speed!,
              technique: dbPlayer.technique!,
              physical: dbPlayer.physical!,
            )
          : null,
    );
  }
}
