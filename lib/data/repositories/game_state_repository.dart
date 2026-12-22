import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

import '../../core/services/fixture_generator.dart';
import '../../core/domain/validators/business_validator.dart';
import '../../core/domain/exceptions/game_business_exceptions.dart';
import '../../core/logging/app_logger.dart';
import '../../core/concurrency/operation_lock.dart';

class GameStateRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final _uuid = const Uuid();

  GameStateRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
  }) : _database = database,
       _firebaseService = firebaseService;

  // ── Get Game State ────────────────────────────────────────────────────────

  Future<db.GameState?> getGameState() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return null;

    return await _database.getGameState(userId);
  }

  // ── Create or Update Game State ───────────────────────────────────────────

  Future<void> saveGameState({
    required int fundsMillions,
    required int energyPct,
    required int approvalPct,
    // NEW FIELDS - Fase 1
    String? currentSeason,
    int? currentWeek,
    int? currentGameweek,
    String? teamId,
    String? teamName,
    String? clubBadgeUrl,
    String? leagueId,
    String? leagueName,
    int? leaguePosition,
    int? leaguePoints,
    int? leagueWins,
    int? leagueDraws,
    int? leagueLosses,
    int? clubReputation,
    int? managerReputation,
    int? fanSatisfaction,
    String? nextMatchId,
    String? nextMatchDate,
    bool triggerSync = true,
  }) async {
    // 🔒 CRITICAL: Serialize all game state updates (granular per user)
    final userId = _firebaseService.localUserId;
    if (userId == null) {
      // ✅ Excepción específica, no genérica
      AppLogger.throwEntityNotFound(
        entityId: 'local_user',
        entityType: 'LocalDB',
      );
    }

    await operationLock.acquire('gamestate_update_$userId', () async {
      try {
        // SOFT-LOCK-FIX: permitir deuda acumulada hasta -99999M, coherente
        // con adjustFunds(min: -99999) del FIX-FIN-DEUDA. Antes se rechazaba
        // cualquier negativo y el rollover de fin de temporada (que escribe
        // deuda + premio vía saveGameState) lanzaba excepción → rollback
        // total → partida atrapada para siempre en la pantalla de fin de
        // temporada cuando el premio no cubría la deuda.
        BusinessValidator.validateFundsChange(
          currentFunds: 0,
          newFunds: fundsMillions,
          min: -99999,
        );

        final existing = await _database.getGameState(userId);
        final now = DateTime.now();

        if (existing == null) {
          // Create new
          final gameState = db.GameStatesCompanion(
            id: drift.Value(_uuid.v4()),
            userId: drift.Value(userId),
            fundsMillions: drift.Value(fundsMillions),
            energyPct: drift.Value(energyPct),
            approvalPct: drift.Value(approvalPct),
            // NEW FIELDS - use absentIfNull for optional fields with defaults
            currentSeason: currentSeason != null
                ? drift.Value(currentSeason)
                : drift.Value.absent(),
            currentWeek: currentWeek != null
                ? drift.Value(currentWeek)
                : drift.Value.absent(),
            currentGameweek: currentGameweek != null
                ? drift.Value(currentGameweek)
                : drift.Value.absent(),
            teamId: teamId != null ? drift.Value(teamId) : drift.Value.absent(),
            teamName: teamName != null
                ? drift.Value(teamName)
                : drift.Value.absent(),
            clubBadgeUrl: drift.Value(clubBadgeUrl),
            leagueId: leagueId != null
                ? drift.Value(leagueId)
                : drift.Value.absent(),
            leagueName: leagueName != null
                ? drift.Value(leagueName)
                : drift.Value.absent(),
            leaguePosition: leaguePosition != null
                ? drift.Value(leaguePosition)
                : drift.Value.absent(),
            leaguePoints: leaguePoints != null
                ? drift.Value(leaguePoints)
                : drift.Value.absent(),
            leagueWins: leagueWins != null
                ? drift.Value(leagueWins)
                : drift.Value.absent(),
            leagueDraws: leagueDraws != null
                ? drift.Value(leagueDraws)
                : drift.Value.absent(),
            leagueLosses: leagueLosses != null
                ? drift.Value(leagueLosses)
                : drift.Value.absent(),
            clubReputation: clubReputation != null
                ? drift.Value(clubReputation)
                : drift.Value.absent(),
            managerReputation: managerReputation != null
                ? drift.Value(managerReputation)
                : drift.Value.absent(),
            fanSatisfaction: fanSatisfaction != null
                ? drift.Value(fanSatisfaction)
                : drift.Value.absent(),
            nextMatchId: drift.Value(nextMatchId),
            nextMatchDate: drift.Value(nextMatchDate),
            createdAt: drift.Value(now),
            updatedAt: drift.Value(now),
            isSynced: const drift.Value(false),
          );
          await _database.insertGameState(gameState);

          AppLogger.dataOperation(
            operation: 'CREATE',
            entity: 'GameState',
            details:
                'Initial: $fundsMillions M, energy: $energyPct%, approval: $approvalPct%',
          );
        } else {
          // Update existing
          final gameState = db.GameStatesCompanion(
            id: drift.Value(existing.id),
            userId: drift.Value(userId),
            fundsMillions: drift.Value(fundsMillions),
            energyPct: drift.Value(energyPct),
            approvalPct: drift.Value(approvalPct),
            // NEW FIELDS
            currentSeason: drift.Value(currentSeason ?? existing.currentSeason),
            currentWeek: drift.Value(currentWeek ?? existing.currentWeek),
            currentGameweek: drift.Value(
              currentGameweek ?? existing.currentGameweek,
            ),
            teamId: drift.Value(teamId ?? existing.teamId),
            teamName: drift.Value(teamName ?? existing.teamName),
            clubBadgeUrl: drift.Value(clubBadgeUrl ?? existing.clubBadgeUrl),
            leagueId: drift.Value(leagueId ?? existing.leagueId),
            leagueName: drift.Value(leagueName ?? existing.leagueName),
            leaguePosition: drift.Value(
              leaguePosition ?? existing.leaguePosition,
            ),
            leaguePoints: drift.Value(leaguePoints ?? existing.leaguePoints),
            leagueWins: drift.Value(leagueWins ?? existing.leagueWins),
            leagueDraws: drift.Value(leagueDraws ?? existing.leagueDraws),
            leagueLosses: drift.Value(leagueLosses ?? existing.leagueLosses),
            clubReputation: drift.Value(
              clubReputation ?? existing.clubReputation,
            ),
            managerReputation: drift.Value(
              managerReputation ?? existing.managerReputation,
            ),
            fanSatisfaction: drift.Value(
              fanSatisfaction ?? existing.fanSatisfaction,
            ),
            nextMatchId: drift.Value(nextMatchId ?? existing.nextMatchId),
            nextMatchDate: drift.Value(nextMatchDate ?? existing.nextMatchDate),
            createdAt: drift.Value(existing.createdAt),
            updatedAt: drift.Value(now),
            version: drift.Value(existing.version + 1), // ✅ Increment version
            isSynced: const drift.Value(false),
          );
          await _database.updateGameState(gameState);

          AppLogger.gameStateChange(
            field: 'fundsMillions',
            oldValue: existing.fundsMillions,
            newValue: fundsMillions,
          );
        }

      } on GameBusinessException {
        // ✅ Ya está logueado por AppLogger.throw*
        rethrow;
      } catch (e, st) {
        // ✅ Error inesperado
        AppLogger.error(
          'Error en saveGameState',
          exception: e,
          stackTrace: st,
          code: 'SAVE_GAME_STATE_ERROR',
        );
        rethrow;
      }
    }); // Close operationLock.acquire
  }

  // ── Update Funds ──────────────────────────────────────────────────────────

  /// ✅ ACTUALIZADO: Ahora valida fondos ANTES de actualizar
  ///
  /// FUNDS-LOCK-FIX: la lectura `existing` y la validación ocurren ahora
  /// DENTRO del lock sobre estado FRESCO. Antes se leía fuera del lock y se
  /// pasaba el absoluto `newFunds` a _applyGameStateUpdate: dos flujos
  /// concurrentes computaban sobre snapshots obsoletos y el último escritor
  /// pisaba el ajuste del otro (pérdida/ganancia fantasma de dinero). Para
  /// deltas usa [adjustFunds], que es la variante atómica recomendada.
  Future<void> updateFunds(int newFunds) async {
    try {
      final userId = _firebaseService.localUserId;
      if (userId == null) {
        AppLogger.throwEntityNotFound(
          entityId: 'local_user',
          entityType: 'LocalDB',
        );
      }

      final existing = await getGameState();
      if (existing == null) {
        // FIX-AUDIT-H3.3 (residual): no fabricar un GameState con energía y
        // aprobación inventadas (92%/88%). Sin partida inicializada la
        // operación se ignora, igual que updateEnergy/updateApproval.
        AppLogger.error(
          'updateFunds sin partida inicializada: operación ignorada',
          code: 'GAMESTATE_NOT_INITIALIZED',
        );
        return;
      }

      // FUNDS-LOCK-FIX: validar y escribir con lectura FRESCA dentro del
      // mismo lock (patrón DAT-13b de adjustFunds).
      await operationLock.acquire('gamestate_update_$userId', () async {
        final fresh = await _database.getGameState(userId) ?? existing;

        // ✅ VALIDACIÓN PREVENTIVA contra el estado más reciente
        // SOFT-LOCK-FIX: mismo suelo de deuda que saveGameState/adjustFunds.
        BusinessValidator.validateFundsChange(
          currentFunds: fresh.fundsMillions,
          newFunds: newFunds,
          min: -99999,
        );
        AppLogger.logValidationPassed(
          validationType: 'FundsChange',
          entity: fresh.id,
        );

        await _database.updateGameState(
          db.GameStatesCompanion(
            id: drift.Value(fresh.id),
            userId: drift.Value(userId),
            fundsMillions: drift.Value(newFunds),
            createdAt: drift.Value(fresh.createdAt),
            updatedAt: drift.Value(DateTime.now()),
            isSynced: const drift.Value(false),
            version: drift.Value(fresh.version + 1),
          ),
        );
      });
    } on GameBusinessException {
      rethrow; // Ya logueado
    } catch (e, st) {
      AppLogger.error(
        'Error en updateFunds',
        exception: e,
        stackTrace: st,
        code: 'UPDATE_FUNDS_ERROR',
      );
      rethrow;
    }
  }

  /// DAT-13b-FIX: ajuste ATÓMICO de fondos por delta. Lee el estado FRESCO y
  /// escribe dentro del mismo lock (antes los flujos de compra/venta leían
  /// fuera, computaban el nuevo absoluto tras varios awaits y lo escribían
  /// con saveGameState → dos operaciones concurrentes pisaban fondos y se
  /// podía crear dinero). [min] permite fijar el suelo explícitamente. Por defecto un ingreso
  /// amortiza la deuda sin condonarla y un gasto no puede aumentarla.
  /// Retorna los fondos finales aplicados.
  Future<int> adjustFunds(int deltaMillions, {int? min, int max = 99999}) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) {
      AppLogger.throwEntityNotFound(
        entityId: 'local_user',
        entityType: 'LocalDB',
      );
    }

    var applied = 0;
    await operationLock.acquire('gamestate_update_$userId', () async {
      final existing = await _database.getGameState(userId);
      if (existing == null) return; // Sin partida: nada que ajustar.

      final funds = existing.fundsMillions;
      final floor = min ?? (funds < 0 ? funds : 0);
      applied = (funds + deltaMillions).clamp(floor, max);

      await _database.updateGameState(
        db.GameStatesCompanion(
          id: drift.Value(existing.id),
          userId: drift.Value(userId),
          fundsMillions: drift.Value(applied),
          createdAt: drift.Value(existing.createdAt),
          updatedAt: drift.Value(DateTime.now()),
          isSynced: const drift.Value(false),
          version: drift.Value(existing.version + 1),
        ),
      );
    });

    return applied;
  }

  /// FIN-PURCHASE-FIX: deducción de fondos para compras con validación de
  /// saldo DENTRO del mismo lock (patrón DAT-13b). Antes
  /// FinancialEngine.processPlayerPurchase hacía read-modify-write con valor
  /// absoluto: leía el estado fuera del lock y escribía `funds - coste`, así
  /// que una venta/ajuste concurrente entre lectura y escritura quedaba pisado
  /// (o se creaba dinero). Retorna true si se dedujo el importe completo,
  /// false si no había saldo suficiente o no hay partida inicializada.
  Future<bool> tryDeductFunds(int amountMillions) async {
    if (amountMillions < 0) {
      throw ArgumentError('amountMillions debe ser >= 0');
    }
    final userId = _firebaseService.localUserId;
    if (userId == null) {
      AppLogger.throwEntityNotFound(
        entityId: 'local_user',
        entityType: 'LocalDB',
      );
    }

    var success = false;
    await operationLock.acquire('gamestate_update_$userId', () async {
      final existing = await _database.getGameState(userId);
      if (existing == null) return; // Sin partida: nada que deducir.

      if (existing.fundsMillions < amountMillions) return; // Saldo insuficiente.

      await _database.updateGameState(
        db.GameStatesCompanion(
          id: drift.Value(existing.id),
          userId: drift.Value(userId),
          fundsMillions: drift.Value(existing.fundsMillions - amountMillions),
          createdAt: drift.Value(existing.createdAt),
          updatedAt: drift.Value(DateTime.now()),
          isSynced: const drift.Value(false),
          version: drift.Value(existing.version + 1),
        ),
      );
      success = true;
    });

    return success;
  }

  // ── Update Energy ─────────────────────────────────────────────────────────

  Future<void> updateEnergy(int energyPct) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) {
      AppLogger.throwEntityNotFound(
        entityId: 'local_user',
        entityType: 'LocalDB',
      );
    }

    final existing = await getGameState();
    if (existing == null) {
      // FIX-AUDIT-H3.3: no fabricar un GameState con 618M inventados. Antes
      // llamar updateEnergy/updateApproval sin partida creada creaba una fila
      // con fondos de la nada que luego persistía como saldo real.
      AppLogger.error(
        'updateEnergy sin partida inicializada: operación ignorada',
        code: 'GAMESTATE_NOT_INITIALIZED',
      );
      return;
    }

    // DAT-13-FIX: lectura fresca dentro del lock.
    await _applyGameStateUpdate(energyPct: energyPct);
  }

  // ── Update Approval ───────────────────────────────────────────────────────

  Future<void> updateApproval(int approvalPct) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) {
      AppLogger.throwEntityNotFound(
        entityId: 'local_user',
        entityType: 'LocalDB',
      );
    }

    final existing = await getGameState();
    if (existing == null) {
      // FIX-AUDIT-H3.3: ver nota en updateEnergy — no fabricar 618M.
      AppLogger.error(
        'updateApproval sin partida inicializada: operación ignorada',
        code: 'GAMESTATE_NOT_INITIALIZED',
      );
      return;
    }

    // DAT-13-FIX: lectura fresca dentro del lock.
    await _applyGameStateUpdate(approvalPct: approvalPct);
  }

  /// DAT-13-FIX: escritura de campos concretos con lectura FRESCA dentro del
  /// lock de gamestate. NO usa saveGameState/updateGameState (que adquieren el
  /// mismo lock y OperationLock no es reentrante → deadlock): escribe vía DAO
  /// directo, marcando la fila sucia y versionada.
  Future<void> _applyGameStateUpdate({
    int? fundsMillions,
    int? energyPct,
    int? approvalPct,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) {
      AppLogger.throwEntityNotFound(
        entityId: 'local_user',
        entityType: 'LocalDB',
      );
    }

    await operationLock.acquire('gamestate_update_$userId', () async {
      final existing = await _database.getGameState(userId);
      if (existing == null) return; // Sin partida: nada que actualizar.

      await _database.updateGameState(
        db.GameStatesCompanion(
          id: drift.Value(existing.id),
          userId: drift.Value(userId),
          fundsMillions: drift.Value(
            fundsMillions ?? existing.fundsMillions,
          ),
          energyPct: drift.Value(energyPct ?? existing.energyPct),
          approvalPct: drift.Value(approvalPct ?? existing.approvalPct),
          createdAt: drift.Value(existing.createdAt),
          updatedAt: drift.Value(DateTime.now()),
          isSynced: const drift.Value(false),
          version: drift.Value(existing.version + 1),
        ),
      );
    });

  }

  // ── Watch Game State (Stream) ─────────────────────────────────────────────

  Stream<db.GameState?> watchGameState() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value(null);

    return (_database.select(
      _database.gameStates,
    )..where((tbl) => tbl.userId.equals(userId))).watchSingleOrNull();
  }

  // ── Sync Game State ───────────────────────────────────────────────────────

  /// OFFLINE-ONLY: no-op intencional. La app es 100% local (SQLite); las
  /// filas marcan isSynced=false / version+1 de cara a una futura sincronía
  /// cloud que hoy no existe. No implementar hasta haber backend real.
  Future<void> syncGameState() async {}

  // ══════════════════════════════════════════════════════════════════════════
  // FASE 3: Inicialización de Temporada
  // ══════════════════════════════════════════════════════════════════════════

  /// Inicializa una nueva temporada completa
  ///
  /// - Crea el GameState inicial con el equipo seleccionado
  /// - Genera los 380 fixtures de la temporada (38 jornadas)
  /// - Retorna true si se completó exitosamente
  Future<bool> initializeSeason({
    required String teamId,
    required String teamName,
    required String leagueId,
    required String leagueName,
    required FixtureGenerator fixtureGenerator,
  }) async {
    // SEASON-ROLLBACK-FIX: si la generación de fixtures falla DESPUÉS de crear
    // el GameState, antes quedaba una partida "activa" (teamId/leagueId/GW1)
    // sin calendario → el menú la consideraba reanudable pero no había
    // partidos y la selección de equipo quedaba bloqueada. Si el estado lo
    // creamos en esta llamada, se elimina al fallar.
    String? userId;
    bool createdHere = false;
    try {
      AppLogger.info('🏁 Inicializando temporada para $teamName...');

      userId = _firebaseService.localUserId;

      // Obtener el presupuesto real del equipo seleccionado
      final team = await (_database.select(
        _database.teams,
      )..where((t) => t.id.equals(teamId))).getSingleOrNull();
      final teamBudget = team?.budgetMillions ?? 50;
      AppLogger.dataOperation(
        operation: 'READ',
        entity: 'Team',
        details: 'Presupuesto: $teamBudget M',
      );

      // Calcular reputation del club basado en el rating del equipo
      final teamRating = team?.overallRating ?? 70;
      final clubReputation = _calculateClubReputation(teamRating);
      AppLogger.info('⭐ Rating: $teamRating → Reputación: $clubReputation');

      // 1. Crear GameState inicial
      AppLogger.info('💾 Creando GameState inicial...');
      final preExisting = userId == null
          ? null
          : await _database.getGameState(userId);
      await saveGameState(
        fundsMillions: teamBudget, // Presupuesto del equipo seleccionado
        energyPct: 100,
        approvalPct: 75,
        currentSeason: '2024/2025',
        currentWeek: 1,
        currentGameweek: 1,
        teamId: teamId,
        teamName: teamName,
        leagueId: leagueId,
        leagueName: leagueName,
        leaguePosition: 10, // Posición media inicial
        leaguePoints: 0,
        leagueWins: 0,
        leagueDraws: 0,
        leagueLosses: 0,
        clubReputation: clubReputation,
        managerReputation: 60,
        fanSatisfaction: 75,
        triggerSync: false,
      );
      createdHere = preExisting == null;
      AppLogger.info('✅ GameState creado exitosamente');

      // 2. Generar fixtures de temporada
      bool succeeded = false;
      try {
        AppLogger.info('📅 Generando fixtures de temporada...');
        final fixturesCreated = await fixtureGenerator.generateSeasonFixtures(
          leagueId: leagueId,
          season: '2024/2025',
        );

        if (fixturesCreated <= 0) {
          AppLogger.error(
            '❌ No se crearon fixtures - retornando false',
            code: 'NO_FIXTURES_CREATED',
          );
          return false;
        }

        AppLogger.info('✅ $fixturesCreated fixtures creados exitosamente');
        succeeded = true;
        AppLogger.logInitialization('Season Initialization', success: true);
        return true;
      } finally {
        if (!succeeded && createdHere && userId != null) {
          await _deleteGameStateQuietly(userId);
        }
      }
    } on GameBusinessException catch (e) {
      AppLogger.error(
        'Error de negocio en initializeSeason: ${e.message}',
        code: e.code,
      );
      return false; // No rethrow aquí porque el método retorna bool
    } catch (e, st) {
      // ✅ Ahora con rethrow o manejo apropiado
      AppLogger.error(
        'Error inesperado en initializeSeason',
        exception: e,
        stackTrace: st,
        code: 'INIT_SEASON_ERROR',
      );
      return false;
    }
  }

  /// Avanza a la siguiente jornada
  ///
  /// FIX-DAT13-GW: escritura con lectura FRESCA dentro del lock. Antes leía
  /// el GameState completo fuera del lock y reescribía fundsMillions ABSOLUTO
  /// vía saveGameState → cualquier adjustFunds concurrente (compra, venta,
  /// prima) entre lectura y escritura era pisado por el valor obsoleto.
  /// Ahora solo toca energía/semana/jornada: los fondos NO se reescriben.
  Future<void> advanceGameweek() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) {
      AppLogger.throwEntityNotFound(
        entityId: 'local_user',
        entityType: 'LocalDB',
      );
    }

    await operationLock.acquire('gamestate_update_$userId', () async {
      final gameState = await _database.getGameState(userId);
      if (gameState == null) return;

      // Recuperar energía (+5 por jornada)
      final newEnergy = (gameState.energyPct + 5).clamp(0, 100);

      await _database.updateGameState(
        db.GameStatesCompanion(
          id: drift.Value(gameState.id),
          userId: drift.Value(userId),
          // fundsMillions INTENCIONALMENTE ausente: no se reescribe (delta
          // concurrente preservado).
          energyPct: drift.Value(newEnergy),
          currentWeek: drift.Value(gameState.currentWeek + 1),
          currentGameweek: drift.Value(gameState.currentGameweek + 1),
          createdAt: drift.Value(gameState.createdAt),
          updatedAt: drift.Value(DateTime.now()),
          isSynced: const drift.Value(false),
          version: drift.Value(gameState.version + 1),
        ),
      );
    });

  }

  // ── Update Game State ─────────────────────────────────────────────────────

  Future<void> updateGameState(db.GameStatesCompanion gameState) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) {
      AppLogger.throwEntityNotFound(
        entityId: 'local_user',
        entityType: 'LocalDB',
      );
    }

    // DAT-02-FIX: serializar contra saveGameState y marcar la fila sucia y
    // versionada. Antes: sin lock, sin isSynced=false y sin version+1 → los
    // cambios parciales de fondos/posición (finanzas, club, ofertas, jornada)
    // NUNCA subían al cloud y corrían contra el saveGameState absoluto.
    await operationLock.acquire('gamestate_update_$userId', () async {
      // SOFT-LOCK-FIX: suelo de deuda coherente con FIX-FIN-DEUDA (-99999M).
      // Antes cualquier negativo se clampeaba a 0 en silencio, borrando la
      // deuda acumulada que el motor financiero sí permite.
      if (gameState.fundsMillions.present &&
          gameState.fundsMillions.value < -99999) {
        gameState = gameState.copyWith(fundsMillions: drift.Value(-99999));
      }

      final existing = await _database.getGameState(userId);
      gameState = gameState.copyWith(
        isSynced: const drift.Value(false),
        version: drift.Value((existing?.version ?? 1) + 1),
        updatedAt: drift.Value(DateTime.now()),
      );

      await _database.updateGameState(gameState);
    });
  }

  // ── Calculate Club Reputation ─────────────────────────────────────────────

  /// Calcula la reputación del club basado en el rating del equipo
  /// Esto se usa al inicializar una nueva partida
  int _calculateClubReputation(int teamRating) {
    // REP-CLAMP-FIX: la rama élite devolvía 101-104 para ratings 96-99
    // (reputación es un porcentaje 0-100). Techo en 100.
    if (teamRating >= 85) {
      return (90 + (teamRating - 85)).clamp(90, 100); // 90-100 para élite
    }
    if (teamRating >= 80) {
      return 80 + (teamRating - 80); // 80-89 para muy buenos
    }
    if (teamRating >= 75) return 70 + (teamRating - 75); // 70-79 para buenos
    if (teamRating >= 70) return 60 + (teamRating - 70); // 60-69 para medianos
    if (teamRating >= 65) return 50 + (teamRating - 65); // 50-59 para modestos
    return 40 + (teamRating - 60).clamp(0, 9); // 40-49 para pequeños
  }

  /// SEASON-ROLLBACK-FIX: elimina el GameState del usuario sin propagar el
  /// error (se usa como limpieza tras un fallo; el error original manda).
  Future<void> _deleteGameStateQuietly(String userId) async {
    try {
      await (_database.delete(
        _database.gameStates,
      )..where((tbl) => tbl.userId.equals(userId))).go();
      AppLogger.info('🧹 GameState eliminado por rollback de initializeSeason');
    } catch (e, st) {
      AppLogger.error(
        'No se pudo revertir el GameState tras fallo de initializeSeason',
        exception: e,
        stackTrace: st,
        code: 'INIT_SEASON_ROLLBACK_FAIL',
      );
    }
  }
}

