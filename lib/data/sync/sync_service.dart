import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import 'package:drift/drift.dart' as drift;
import '../../core/logging/app_logger.dart';
import 'sync_mappers.dart';

class SyncService {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final Connectivity _connectivity = Connectivity();

  bool _isSyncing = false;
  // R7-FIX: peticiones de sync recibidas durante un sync en curso (coalescing)
  bool _syncQueued = false;
  Timer? _autoSyncTimer;
  StreamSubscription? _connectivitySubscription;

  // Test mode flag
  final bool _testMode;

  SyncService({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
  }) : _database = database,
       _firebaseService = firebaseService,
       _testMode = false;

  // Constructor for testing
  SyncService.test({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
  }) : _database = database,
       _firebaseService = firebaseService,
       _testMode = true;

  // ── Start Auto Sync ───────────────────────────────────────────────────────

  void startAutoSync({Duration interval = const Duration(minutes: 5)}) {
    // In test mode, do not start timers or listen to platform connectivity.
    if (_testMode) {
      _autoSyncTimer?.cancel();
      _connectivitySubscription?.cancel();
      return;
    }

    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer.periodic(interval, (_) async {
      try {
        await syncAll();
      } catch (e, st) {
        AppLogger.error(
          'Auto sync background error',
          exception: e,
          stackTrace: st,
          code: 'AUTO_SYNC_ERROR',
        );
      }
    });

    // Listen to connectivity changes
    _connectivitySubscription?.cancel();
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((
      result,
    ) {
      // connectivity_plus v6+ returns a List<ConnectivityResult>
      // (multiple interfaces can be active at the same time).
      final isOnline = result.any((r) => r != ConnectivityResult.none);
      if (isOnline) {
        syncAll().catchError((e, st) {
          AppLogger.error(
            'Connectivity sync error',
            exception: e,
            stackTrace: st,
            code: 'CONNECTIVITY_SYNC_ERROR',
          );
          return SyncResult.error(e.toString());
        });
      }
    });
  }

  void stopAutoSync() {
    _autoSyncTimer?.cancel();
    _connectivitySubscription?.cancel();
  }

  // ── Check if Online ───────────────────────────────────────────────────────

  Future<bool> isOnline() async {
    // In test mode, always return true (mock online state)
    if (_testMode) return true;

    final result = await _connectivity.checkConnectivity();
    // connectivity_plus v6+ returns a List<ConnectivityResult>
    return result.any((r) => r != ConnectivityResult.none);
  }

  // ── Main Sync Method ──────────────────────────────────────────────────────

  /// R7-FIX: si un sync ya está en curso, encolar la petición en vez de lanzar
  /// SyncInProgressException. Antes, las escrituras paralelas (desarrollo
  /// semanal con 15-20 updatePlayer concurrentes, eventos de partido, noticias)
  /// hacían que ~19 de cada 20 syncAll lanzaran excepción: la UI mostraba
  /// "Error" aunque el dato YA estaba guardado, y al reintentar se duplicaba
  /// la operación (p. ej. doble gasto). Ahora el sync extra se encola y se
  /// ejecuta al terminar el actual.
  Future<SyncResult> syncAll() async {
    // SYNC-FIX-RACE: marcar ANTES de cualquier await. Antes había dos awaits
    // (currentUserId/isOnline) entre el chequeo del guard y la asignación →
    // dos llamadas casi simultáneas (timer de auto-sync + listener de red +
    // sync de una escritura) pasaban ambas el guard y corrían
    // upload/download en paralelo.
    if (_isSyncing) {
      _syncQueued = true;
      return SyncResult.success();
    }
    _isSyncing = true;
    _syncQueued = false;

    try {
      if (_firebaseService.currentUserId == null) {
        return SyncResult.noUser();
      }

      if (_testMode) {
        // In test mode, just return success without doing anything
        return SyncResult.success();
      }

      if (!(await isOnline())) {
        return SyncResult.offline();
      }

      final userId = _firebaseService.currentUserId!;

      // 1. Upload local changes to cloud
      await _uploadLocalChanges(userId);

      // 2. Download cloud changes to local
      await _downloadCloudChanges(userId);

      // FIX-AUDIT-E: la "cola de sync" (_processSyncQueue) era código muerto:
      // getPendingSyncItems() devolvía siempre [] (stub sin tabla), así que
      // toda la maquinaria de reintentos fingía garantías inexistentes. Se
      // elimina; la fiabilidad real viene de isSynced=false + syncAll.

      return SyncResult.success();
    } catch (e, st) {
      AppLogger.error(
        'Error en sincronización completa',
        exception: e,
        stackTrace: st,
        code: 'SYNC_ALL_ERROR',
      );
      rethrow; // ✅ CRITICAL: Propagate error to caller instead of silencing it
    } finally {
      // 🔥 CRÍTICO: Garantiza que _isSyncing se resetee sin importar qué pase
      // Evita bloqueos si hay excepciones inesperadas
      _isSyncing = false;
      // R7-FIX: si hubo peticiones encoladas durante este sync, ejecutar una
      // más (sin bloquear al llamador original) y capturar el error para no
      // dejar una excepción asíncrona sin manejar.
      if (_syncQueued) {
        _syncQueued = false;
        unawaited(
          syncAll().catchError((Object e, StackTrace st) {
            AppLogger.error(
              'Sync encolado falló',
              exception: e,
              stackTrace: st,
              code: 'SYNC_QUEUED_ERROR',
            );
            return SyncResult.error(e.toString());
          }),
        );
      }
    }
  }

  // ── Upload Local Changes ──────────────────────────────────────────────────

  Future<void> _uploadLocalChanges(String userId) async {
    // 🔥 IDEMPOTENT: Mark → Upload → Confirm pattern prevents duplicates

    // Upload players
    // BUG25-FIX: solo jugadores de ESTA cuenta (antes cruzaba carreras).
    final unsyncedPlayers = await _database.getUnsyncedPlayers(userId);
    for (var player in unsyncedPlayers) {
      try {
        final playerData = _playerToMap(player);
        await _firebaseService.savePlayer(userId, playerData);
        // Only mark synced if upload succeeds (prevents re-upload)
        // SYNC-FIX-3: pasar el timestamp del snapshot subido; si la fila cambió
        // durante la subida (desarrollo semanal, stats), sigue sucia y se
        // re-subirá en el próximo sync (antes se marcaba sincronizada igual y
        // esos cambios NUNCA llegaban al cloud).
        await _database.markPlayerSynced(
          player.id,
          snapshotUpdatedAt: player.updatedAt,
        );
      } catch (e) {
        AppLogger.warning(
          'Failed to upload player ${player.id}, will retry on next sync: $e',
        );
        // Leave as unsynced - will retry automatically on next syncAll()
      }
    }

    // Upload game state
    final unsyncedGameState = await _database.getUnsyncedGameState(userId);
    if (unsyncedGameState != null) {
      try {
        final gameStateData = _gameStateToMap(unsyncedGameState);
        await _firebaseService.saveGameState(userId, gameStateData);
        await _database.markGameStateSynced(unsyncedGameState.id);
      } catch (e) {
        AppLogger.warning(
          'Failed to upload game state, will retry on next sync: $e',
        );
      }
    }

    // Upload user profile
    final unsyncedProfile = await _database.getUnsyncedUserProfile(userId);
    if (unsyncedProfile != null) {
      try {
        final profileData = _userProfileToMap(unsyncedProfile);
        await _firebaseService.saveUserProfile(userId, profileData);
        await _database.markUserProfileSynced(unsyncedProfile.id);
      } catch (e) {
        AppLogger.warning(
          'Failed to upload user profile, will retry on next sync: $e',
        );
      }
    }

    // SYNC-15: upload tácticas (con alineación embebida)
    final unsyncedTactics = await _database.getUnsyncedTactics(userId);
    for (final tactic in unsyncedTactics) {
      try {
        final positions =
            await _database.getPlayerPositionsForTactic(tactic.id);
        await _firebaseService.saveDoc(
          userId,
          'tactics',
          SyncMappers.tacticToMap(tactic, positions),
        );
        await _database.markTacticSynced(tactic.id);
      } catch (e) {
        AppLogger.warning(
          'Failed to upload tactic ${tactic.id}, will retry: $e',
        );
      }
    }

    // SYNC-15: upload instalaciones
    final unsyncedFacilities = await _database.getUnsyncedFacilities(userId);
    for (final facility in unsyncedFacilities) {
      try {
        await _firebaseService.saveDoc(
          userId,
          'facilities',
          SyncMappers.facilityToMap(facility),
        );
        await _database.markFacilitySynced(facility.id);
      } catch (e) {
        AppLogger.warning(
          'Failed to upload facility ${facility.id}, will retry: $e',
        );
      }
    }

    // SYNC-15: upload objetivos
    final unsyncedObjectives = await _database.getUnsyncedObjectives(userId);
    for (final objective in unsyncedObjectives) {
      try {
        await _firebaseService.saveDoc(
          userId,
          'objectives',
          SyncMappers.objectiveToMap(objective),
        );
        await _database.markObjectiveSynced(objective.id);
      } catch (e) {
        AppLogger.warning(
          'Failed to upload objective ${objective.id}, will retry: $e',
        );
      }
    }

    // SYNC-15: upload transacciones
    final unsyncedTransactions =
        await _database.getUnsyncedTransactions(userId);
    for (final transaction in unsyncedTransactions) {
      try {
        await _firebaseService.saveDoc(
          userId,
          'transactions',
          SyncMappers.transactionToMap(transaction),
        );
        await _database.markTransactionSynced(transaction.id);
      } catch (e) {
        AppLogger.warning(
          'Failed to upload transaction ${transaction.id}, will retry: $e',
        );
      }
    }
  }

  // ── Download Cloud Changes (SYNC-15 helpers) ──────────────────────────────

  /// LWW por updatedAt para tablas sin columna version. Si el cloud es más
  /// nuevo, sobreescribe la fila local.
  Future<void> _upsertIfCloudNewer({
    required Map<String, dynamic> cloudData,
    required DateTime? existingUpdatedAt,
    required Future<void> Function() write,
  }) async {
    final cloudUpdated =
        (cloudData['updatedAt'] as DateTime?) ?? DateTime.now();
    if (existingUpdatedAt == null || cloudUpdated.isAfter(existingUpdatedAt)) {
      await write();
    }
  }

  /// SYNC-FIX-2: reemplaza la alineación local con la embebida en el doc
  /// cloud (fuente de verdad SOLO cuando el doc cloud se aplicó).
  Future<void> _replacePositionsFromCloud(
    String tacticId,
    Map<String, dynamic> map,
  ) async {
    final positions = SyncMappers.positionsFromMap(map);
    if (positions.isEmpty) return;
    await _database.deletePlayerPositionsForTactic(tacticId);
    for (final p in positions) {
      await _database.insertPlayerPosition(p);
    }
  }

  Future<void> _downloadExtendedEntities(String userId) async {
    // Tácticas + alineaciones
    final cloudTactics = await _firebaseService.getAllDocs(userId, 'tactics');
    for (final map in cloudTactics) {
      // SYNC-FIX-1: try/catch por ítem (mismo motivo que players).
      try {
        final id = map['id'] as String?;
        if (id == null) continue;
        final existing = await _database.getTacticById(id);
        if (existing == null) {
          await _database.insertTactic(SyncMappers.tacticFromMap(map, userId));
          await _replacePositionsFromCloud(id, map);
        } else {
          var cloudApplied = false;
          await _upsertIfCloudNewer(
            cloudData: map,
            existingUpdatedAt: existing.updatedAt,
            write: () async {
              cloudApplied = true;
              await _database.updateTactic(
                SyncMappers.tacticFromMap(map, userId),
              );
            },
          );
          // SYNC-FIX-2: la alineación SOLO se reemplaza si el doc cloud fue
          // aplicado (táctica nueva o más nueva que la local). Antes se
          // reemplazaba SIEMPRE → borraba y reinsertaba el XI obsoleto del
          // cloud encima del que el usuario acababa de guardar.
          if (cloudApplied) {
            await _replacePositionsFromCloud(id, map);
          }
        }
      } catch (e) {
        AppLogger.warning(
          'SYNC-FIX-1: fallo descargando tactic ${map['id']}, '
          'se reintentará en el próximo sync: $e',
        );
      }
    }

    // Instalaciones
    final cloudFacilities =
        await _firebaseService.getAllDocs(userId, 'facilities');
    for (final map in cloudFacilities) {
      final id = map['id'] as String?;
      if (id == null) continue;
      final existing = await _database.getFacilityById(id);
      if (existing == null) {
        await _database.insertFacility(
          SyncMappers.facilityFromMap(map, userId),
        );
      } else {
        await _upsertIfCloudNewer(
          cloudData: map,
          existingUpdatedAt: existing.updatedAt,
          write: () => _database.updateFacility(
            SyncMappers.facilityFromMap(map, userId),
          ),
        );
      }
    }

    // Objetivos
    final cloudObjectives =
        await _firebaseService.getAllDocs(userId, 'objectives');
    for (final map in cloudObjectives) {
      final id = map['id'] as String?;
      if (id == null) continue;
      final existing = await _database.getObjectiveById(id);
      if (existing == null) {
        await _database.insertObjective(
          SyncMappers.objectiveFromMap(map, userId),
        );
      } else {
        await _upsertIfCloudNewer(
          cloudData: map,
          existingUpdatedAt: existing.updatedAt,
          write: () => _database.updateObjective(
            SyncMappers.objectiveFromMap(map, userId),
          ),
        );
      }
    }

    // Transacciones (ledger: insert-if-missing)
    final cloudTransactions =
        await _firebaseService.getAllDocs(userId, 'transactions');
    for (final map in cloudTransactions) {
      final id = map['id'] as String?;
      if (id == null) continue;
      final existing = await _database.getTransactionById(id);
      if (existing == null) {
        await _database.insertTransaction(
          SyncMappers.transactionFromMap(map, userId),
        );
      }
    }
  }

  // ── Download Cloud Changes ────────────────────────────────────────────────

  Future<void> _downloadCloudChanges(String userId) async {
    // Download players
    final cloudPlayers = await _firebaseService.getAllPlayers(userId);
    for (var playerData in cloudPlayers) {
      // SYNC-FIX-1: try/catch POR ÍTEM. Antes una sola fila problemática
      // abortaba TODO el bucle con una excepción → gameState, perfil,
      // tácticas, instalaciones, objetivos y transacciones dejaban de
      // descargarse, en cada sync sucesivo.
      try {
        // SYNC-FIX-1b: mirar la fila FÍSICA (incluidas soft-deleted). Antes
        // usaba getPlayer() que filtra isActive → un jugador borrado local
        // caía en la rama "insertar nuevo" y lanzaba UNIQUE constraint.
        final existingPlayer = await _database.getPlayerIncludingDeleted(
          playerData['id'],
        );

        if (existingPlayer == null) {
          // Insert new player
          await _database.insertPlayer(
            _mapToPlayerCompanion(playerData, userId),
          );
        } else {
          // ✅ VERSIONADO: Resolver conflictos con versión primaria + timestamp secundaria
          final cloudVersion = (playerData['version'] as int?) ?? 1;
          final cloudUpdated =
              (playerData['updatedAt'] as DateTime?) ?? DateTime.now();

          if (cloudVersion > existingPlayer.version) {
            // Cloud tiene versión más nueva → actualizar
            await _database.updatePlayer(
              _mapToPlayerCompanion(playerData, userId),
            );
          } else if (cloudVersion == existingPlayer.version) {
            // Mismo version → Last-Write-Wins (timestamp)
            if (cloudUpdated.isAfter(existingPlayer.updatedAt)) {
              await _database.updatePlayer(
                _mapToPlayerCompanion(playerData, userId),
              );
            }
            // Si cloud es más antiguo, local se pushea en siguiente sync
          }
          // Si cloudVersion < localVersion, no hacer nada (local es más nuevo)
        }
      } catch (e) {
        AppLogger.warning(
          'SYNC-FIX-1: fallo descargando player ${playerData['id']}, '
          'se reintentará en el próximo sync: $e',
        );
      }
    }

    // Download game state
    final cloudGameState = await _firebaseService.getGameState(userId);
    if (cloudGameState != null) {
      final existingGameState = await _database.getGameState(userId);

      if (existingGameState == null) {
        await _database.insertGameState(
          _mapToGameStateCompanion(cloudGameState, userId),
        );
      } else {
        // ✅ VERSIONADO: Resolver conflictos con versión primaria + timestamp secundaria
        final cloudVersion = (cloudGameState['version'] as int?) ?? 1;
        final cloudUpdated =
            (cloudGameState['updatedAt'] as DateTime?) ?? DateTime.now();

        if (cloudVersion > existingGameState.version) {
          // Cloud tiene versión más nueva → actualizar
          await _database.updateGameState(
            _mapToGameStateCompanion(cloudGameState, userId),
          );
        } else if (cloudVersion == existingGameState.version) {
          // Mismo version → Last-Write-Wins (timestamp)
          if (cloudUpdated.isAfter(existingGameState.updatedAt)) {
            await _database.updateGameState(
              _mapToGameStateCompanion(cloudGameState, userId),
            );
          }
          // Si cloud es más antiguo, local se pushea en siguiente sync
        }
        // Si cloudVersion < localVersion, no hacer nada (local es más nuevo)
      }
    }

    // Download user profile
    final cloudProfile = await _firebaseService.getUserProfile(userId);
    if (cloudProfile != null) {
      final existingProfile = await _database.getUserProfile(userId);

      if (existingProfile == null) {
        await _database.insertUserProfile(
          _mapToUserProfileCompanion(cloudProfile, userId),
        );
      } else {
        // ✅ VERSIONADO: Resolver conflictos con versión primaria + timestamp secundaria
        final cloudVersion = (cloudProfile['version'] as int?) ?? 1;
        final cloudUpdated =
            (cloudProfile['updatedAt'] as DateTime?) ?? DateTime.now();

        if (cloudVersion > existingProfile.version) {
          // Cloud tiene versión más nueva → actualizar
          await _database.updateUserProfile(
            _mapToUserProfileCompanion(cloudProfile, userId),
          );
        } else if (cloudVersion == existingProfile.version) {
          // Mismo version → Last-Write-Wins (timestamp)
          if (cloudUpdated.isAfter(existingProfile.updatedAt)) {
            await _database.updateUserProfile(
              _mapToUserProfileCompanion(cloudProfile, userId),
            );
          }
          // Si cloud es más antiguo, local se pushea en siguiente sync
        }
        // Si cloudVersion < localVersion, no hacer nada (local es más nuevo)
      }
    }

    // SYNC-15: tácticas, instalaciones, objetivos y transacciones
    await _downloadExtendedEntities(userId);
  }

  // FIX-AUDIT-E: _processSyncQueue/_processSyncItem eliminados — eran código
  // muerto sobre un stub que devolvía siempre [] (no existe tabla sync_queue).
  // La fiabilidad real del sync se apoya en isSynced=false + syncAll.

  // ── Force Push All Local Data ─────────────────────────────────────────────

  Future<void> forcePushAll() async {
    final userId = _firebaseService.currentUserId;
    if (userId == null) return;

    // Push all players
    final players = (await _database.getAllPlayers())
        .where((p) => p.userId == userId)
        .toList();
    final playerMaps = players.map((p) => _playerToMap(p)).toList();
    await _firebaseService.batchSavePlayers(userId, playerMaps);

    // Mark all as synced
    for (var player in players) {
      await _database.markPlayerSynced(
        player.id,
        snapshotUpdatedAt: player.updatedAt,
      );
    }

    // Push game state
    final gameState = await _database.getGameState(userId);
    if (gameState != null) {
      await _firebaseService.saveGameState(userId, _gameStateToMap(gameState));
      await _database.markGameStateSynced(gameState.id);
    }

    // SYNC-15: push tácticas (con alineación), instalaciones, objetivos y
    // transacciones. forcePushAll es un backup completo: sube TODO, no solo
    // lo no-sincronizado.
    final tactics = await _database.getAllTactics(userId);
    for (final tactic in tactics) {
      final positions = await _database.getPlayerPositionsForTactic(tactic.id);
      await _firebaseService.saveDoc(
        userId,
        'tactics',
        SyncMappers.tacticToMap(tactic, positions),
      );
      await _database.markTacticSynced(tactic.id);
    }

    final facilities = await _database.getAllFacilities(userId);
    for (final facility in facilities) {
      await _firebaseService.saveDoc(
        userId,
        'facilities',
        SyncMappers.facilityToMap(facility),
      );
      await _database.markFacilitySynced(facility.id);
    }

    final objectives = await _database.getAllObjectives(userId);
    for (final objective in objectives) {
      await _firebaseService.saveDoc(
        userId,
        'objectives',
        SyncMappers.objectiveToMap(objective),
      );
      await _database.markObjectiveSynced(objective.id);
    }

    final transactions = await _database.getAllTransactionsForUser(userId);
    for (final transaction in transactions) {
      await _firebaseService.saveDoc(
        userId,
        'transactions',
        SyncMappers.transactionToMap(transaction),
      );
      await _database.markTransactionSynced(transaction.id);
    }
  }

  // ── Force Pull All Cloud Data ─────────────────────────────────────────────

  Future<void> forcePullAll() async {
    final userId = _firebaseService.currentUserId;
    if (userId == null) return;

    // FIX-AUDIT-H1.6: descargar TODO el cloud a memoria ANTES de borrar nada
    // local. Antes clearAllData() corría primero: si la red caía a mitad de
    // la descarga (o cualquier error), la partida local quedaba VACÍA o
    // parcial y sin rollback. Ahora el borrado solo ocurre si la descarga
    // completa tuvo éxito, y las escrituras van en una transacción.
    final cloudPlayers = await _firebaseService.getAllPlayers(userId);
    final cloudGameState = await _firebaseService.getGameState(userId);
    final cloudProfile = await _firebaseService.getUserProfile(userId);
    // SYNC-15: descargar TODO antes de borrar nada local (mismo principio
    // FIX-AUDIT-H1.6 que players/gameState/profile).
    final cloudTactics = await _firebaseService.getAllDocs(userId, 'tactics');
    final cloudFacilities =
        await _firebaseService.getAllDocs(userId, 'facilities');
    final cloudObjectives =
        await _firebaseService.getAllDocs(userId, 'objectives');
    final cloudTransactions =
        await _firebaseService.getAllDocs(userId, 'transactions');

    // SYNC-FIX-PULL: el borrado va DENTRO de la transacción. Antes
    // clearAllData() corría fuera: si cualquier inserción fallaba a mitad,
    // la transacción hacía rollback pero la BD ya estaba VACIADA → partida
    // local destruida sin rollback real.
    await _database.transaction(() async {
      await _database.clearAllData();

      for (final playerData in cloudPlayers) {
        await _database.insertPlayer(_mapToPlayerCompanion(playerData, userId));
      }
      if (cloudGameState != null) {
        await _database.insertGameState(
          _mapToGameStateCompanion(cloudGameState, userId),
        );
      }
      if (cloudProfile != null) {
        await _database.insertUserProfile(
          _mapToUserProfileCompanion(cloudProfile, userId),
        );
      }

      for (final map in cloudTactics) {
        final id = map['id'] as String?;
        if (id == null) continue;
        await _database.insertTactic(SyncMappers.tacticFromMap(map, userId));
        final positions = SyncMappers.positionsFromMap(map);
        for (final p in positions) {
          await _database.insertPlayerPosition(p);
        }
      }

      for (final map in cloudFacilities) {
        if (map['id'] == null) continue;
        await _database.insertFacility(
          SyncMappers.facilityFromMap(map, userId),
        );
      }

      for (final map in cloudObjectives) {
        if (map['id'] == null) continue;
        await _database.insertObjective(
          SyncMappers.objectiveFromMap(map, userId),
        );
      }

      for (final map in cloudTransactions) {
        if (map['id'] == null) continue;
        await _database.insertTransaction(
          SyncMappers.transactionFromMap(map, userId),
        );
      }
    });
  }

  // ── Converters ────────────────────────────────────────────────────────────

  Map<String, dynamic> _playerToMap(db.Player player) {
    return {
      'id': player.id,
      'name': player.name,
      'imagePath': player.imagePath,
      'nationality': player.nationality,
      'position': player.position,
      'positionDetail': player.positionDetail,
      'salary': player.salary,
      'rating': player.rating,
      'isFavourite': player.isFavourite,
      'isHot': player.isHot,
      'isInjured': player.isInjured,
      'isYoungPlayer': player.isYoungPlayer,
      'isGrayscale': player.isGrayscale,
      'speed': player.speed,
      'technique': player.technique,
      'physical': player.physical,
      // F3-FIX: datos que R10/B10 empezaron a generar y que antes se perdían
      // en reinstalación/multi-dispositivo (teamId, transferStatus, stats).
      'teamId': player.teamId,
      'transferStatus': player.transferStatus,
      'goals': player.goals,
      'assists': player.assists,
      'appearances': player.appearances,
      'age': player.age,
      'potential': player.potential,
      'marketValue': player.marketValue,
      // FIX-AUDIT-H1.3: campos críticos que se perdían al restaurar desde el
      // cloud (contratos, lesiones con semanas, moral, forma, físico).
      'currentForm': player.currentForm,
      'morale': player.morale,
      'fitnessLevel': player.fitnessLevel,
      'injuryType': player.injuryType,
      'injuryWeeksRemaining': player.injuryWeeksRemaining,
      'releaseClause': player.releaseClause,
      'contractEndDate': player.contractEndDate,
      'contractYearsRemaining': player.contractYearsRemaining,
      'yearsAtClub': player.yearsAtClub,
      'birthDate': player.birthDate,
      'heightCm': player.heightCm,
      'weightKg': player.weightKg,
      // SYNC-FIX-TOMBSTONE: serializar el ciclo de vida del soft-delete.
      // Antes el doc cloud siempre representaba un jugador ACTIVO aunque la
      // fila local estuviera borrada → en restauración u otro dispositivo el
      // jugador resucitaba.
      'isActive': player.isActive,
      'deletedAt': player.deletedAt?.toIso8601String(),
      // FIX-AUDIT-H1.1: la resolución de conflictos LWW compara
      // cloudVersion > local.version, pero este mapa NUNCA subía 'version':
      // Firestore veía siempre null→1 y DOS dispositivos podían ignorarse
      // mutuamente los cambios (split-brain). Sin esto el sync bidireccional
      // no resuelve nada.
      'version': player.version,
      'createdAt': player.createdAt.toIso8601String(),
      'updatedAt': player.updatedAt.toIso8601String(),
      'userId': player.userId,
    };
  }

  db.PlayersCompanion _mapToPlayerCompanion(
    Map<String, dynamic> map,
    String userId,
  ) {
    return db.PlayersCompanion(
      id: drift.Value(map['id']),
      name: drift.Value(map['name']),
      imagePath: drift.Value(map['imagePath']),
      nationality: drift.Value(map['nationality']),
      position: drift.Value(map['position']),
      positionDetail: drift.Value(map['positionDetail']),
      salary: drift.Value(map['salary']),
      rating: drift.Value(map['rating']),
      isFavourite: drift.Value(map['isFavourite'] ?? false),
      isHot: drift.Value(map['isHot'] ?? false),
      isInjured: drift.Value(map['isInjured'] ?? false),
      isYoungPlayer: drift.Value(map['isYoungPlayer'] ?? false),
      isGrayscale: drift.Value(map['isGrayscale'] ?? false),
      speed: drift.Value(map['speed']),
      technique: drift.Value(map['technique']),
      physical: drift.Value(map['physical']),
      // F3-FIX: restaurar los campos nuevos; si el cloud viejo no los tiene,
      // se dejan intactos (Value.absent) en vez de sobreescribir.
      teamId: map['teamId'] != null
          ? drift.Value(map['teamId'] as String)
          : const drift.Value.absent(),
      transferStatus: map['transferStatus'] != null
          ? drift.Value(map['transferStatus'] as String)
          : const drift.Value.absent(),
      goals: drift.Value((map['goals'] as num?)?.toInt() ?? 0),
      assists: drift.Value((map['assists'] as num?)?.toInt() ?? 0),
      appearances: drift.Value((map['appearances'] as num?)?.toInt() ?? 0),
      age: map['age'] != null
          ? drift.Value((map['age'] as num).toInt())
          : const drift.Value.absent(),
      potential: map['potential'] != null
          ? drift.Value((map['potential'] as num).toInt())
          : const drift.Value.absent(),
      marketValue: map['marketValue'] != null
          ? drift.Value((map['marketValue'] as num).toInt())
          : const drift.Value.absent(),
      // FIX-AUDIT-H1.3: restaurar también los campos críticos añadidos a la
      // subida (contratos, lesiones, moral, forma, físico). Si el cloud viejo
      // no los tiene, quedan intactos (absent).
      currentForm: map['currentForm'] != null
          ? drift.Value((map['currentForm'] as num).toDouble())
          : const drift.Value.absent(),
      morale: map['morale'] != null
          ? drift.Value((map['morale'] as num).toInt())
          : const drift.Value.absent(),
      fitnessLevel: map['fitnessLevel'] != null
          ? drift.Value((map['fitnessLevel'] as num).toInt())
          : const drift.Value.absent(),
      injuryType: map['injuryType'] != null
          ? drift.Value(map['injuryType'] as String)
          : const drift.Value.absent(),
      injuryWeeksRemaining: map['injuryWeeksRemaining'] != null
          ? drift.Value((map['injuryWeeksRemaining'] as num).toInt())
          : const drift.Value.absent(),
      releaseClause: map['releaseClause'] != null
          ? drift.Value((map['releaseClause'] as num).toInt())
          : const drift.Value.absent(),
      contractEndDate: map['contractEndDate'] != null
          ? drift.Value(map['contractEndDate'] as String)
          : const drift.Value.absent(),
      contractYearsRemaining: map['contractYearsRemaining'] != null
          ? drift.Value((map['contractYearsRemaining'] as num).toInt())
          : const drift.Value.absent(),
      yearsAtClub: map['yearsAtClub'] != null
          ? drift.Value((map['yearsAtClub'] as num).toInt())
          : const drift.Value.absent(),
      birthDate: map['birthDate'] != null
          ? drift.Value(map['birthDate'] as String)
          : const drift.Value.absent(),
      heightCm: map['heightCm'] != null
          ? drift.Value((map['heightCm'] as num).toInt())
          : const drift.Value.absent(),
      weightKg: map['weightKg'] != null
          ? drift.Value((map['weightKg'] as num).toInt())
          : const drift.Value.absent(),
      // SYNC-FIX-TOMBSTONE: restaurar el ciclo de vida del soft-delete.
      // Cloud viejo sin las claves → se asume activo (compatibilidad).
      isActive: map['isActive'] != null
          ? drift.Value(map['isActive'] as bool)
          : const drift.Value(true),
      deletedAt: map['deletedAt'] != null
          ? drift.Value(DateTime.parse(map['deletedAt'] as String))
          : const drift.Value.absent(),
      version: (map['version'] as num?)?.toInt() != null
          ? drift.Value((map['version'] as num).toInt())
          : const drift.Value.absent(),
      createdAt: drift.Value(DateTime.parse(map['createdAt'])),
      updatedAt: drift.Value(DateTime.parse(map['updatedAt'])),
      isSynced: const drift.Value(true),
      userId: drift.Value(userId),
    );
  }

  Map<String, dynamic> _gameStateToMap(db.GameState gameState) {
    return {
      'id': gameState.id,
      'userId': gameState.userId,
      'fundsMillions': gameState.fundsMillions,
      'energyPct': gameState.energyPct,
      'approvalPct': gameState.approvalPct,
      // FIX-AUDIT-H1.3: antes solo se subían fondos/energía/aprobación.
      // Restaurar desde el cloud dejaba una partida SIN teamId ni leagueId →
      // advanceGameweek lanzaba "TeamID o LeagueID no están definidos" y la
      // carrera restaurada era injugable. Se sube el estado completo.
      'currentSeason': gameState.currentSeason,
      'currentWeek': gameState.currentWeek,
      'currentGameweek': gameState.currentGameweek,
      'teamId': gameState.teamId,
      'teamName': gameState.teamName,
      'leagueId': gameState.leagueId,
      'leagueName': gameState.leagueName,
      'leaguePosition': gameState.leaguePosition,
      'leaguePoints': gameState.leaguePoints,
      'leagueWins': gameState.leagueWins,
      'leagueDraws': gameState.leagueDraws,
      'leagueLosses': gameState.leagueLosses,
      'clubReputation': gameState.clubReputation,
      'managerReputation': gameState.managerReputation,
      'fanSatisfaction': gameState.fanSatisfaction,
      'nextMatchId': gameState.nextMatchId,
      'nextMatchDate': gameState.nextMatchDate,
      // FIX-AUDIT-H1.1: ver nota en _playerToMap (LWW roto sin version).
      'version': gameState.version,
      'createdAt': gameState.createdAt.toIso8601String(),
      'updatedAt': gameState.updatedAt.toIso8601String(),
    };
  }

  db.GameStatesCompanion _mapToGameStateCompanion(
    Map<String, dynamic> map,
    String userId,
  ) {
    int? intOrNull(String key) =>
        map[key] != null ? (map[key] as num).toInt() : null;
    String? strOrNull(String key) => map[key] as String?;

    return db.GameStatesCompanion(
      id: drift.Value(map['id']),
      userId: drift.Value(userId),
      fundsMillions: drift.Value((map['fundsMillions'] as num).toInt()),
      energyPct: drift.Value((map['energyPct'] as num?)?.toInt() ?? 92),
      approvalPct: drift.Value((map['approvalPct'] as num?)?.toInt() ?? 88),
      currentSeason: strOrNull('currentSeason') != null
          ? drift.Value(strOrNull('currentSeason')!)
          : const drift.Value.absent(),
      currentWeek: drift.Value(intOrNull('currentWeek') ?? 1),
      currentGameweek: drift.Value(intOrNull('currentGameweek') ?? 1),
      teamId: strOrNull('teamId') != null
          ? drift.Value(strOrNull('teamId')!)
          : const drift.Value.absent(),
      teamName: strOrNull('teamName') != null
          ? drift.Value(strOrNull('teamName')!)
          : const drift.Value.absent(),
      leagueId: strOrNull('leagueId') != null
          ? drift.Value(strOrNull('leagueId')!)
          : const drift.Value.absent(),
      leagueName: strOrNull('leagueName') != null
          ? drift.Value(strOrNull('leagueName')!)
          : const drift.Value.absent(),
      leaguePosition: intOrNull('leaguePosition') != null
          ? drift.Value(intOrNull('leaguePosition')!)
          : const drift.Value.absent(),
      leaguePoints: intOrNull('leaguePoints') != null
          ? drift.Value(intOrNull('leaguePoints')!)
          : const drift.Value.absent(),
      leagueWins: intOrNull('leagueWins') != null
          ? drift.Value(intOrNull('leagueWins')!)
          : const drift.Value.absent(),
      leagueDraws: intOrNull('leagueDraws') != null
          ? drift.Value(intOrNull('leagueDraws')!)
          : const drift.Value.absent(),
      leagueLosses: intOrNull('leagueLosses') != null
          ? drift.Value(intOrNull('leagueLosses')!)
          : const drift.Value.absent(),
      clubReputation: intOrNull('clubReputation') != null
          ? drift.Value(intOrNull('clubReputation')!)
          : const drift.Value.absent(),
      managerReputation: intOrNull('managerReputation') != null
          ? drift.Value(intOrNull('managerReputation')!)
          : const drift.Value.absent(),
      fanSatisfaction: intOrNull('fanSatisfaction') != null
          ? drift.Value(intOrNull('fanSatisfaction')!)
          : const drift.Value.absent(),
      nextMatchId: strOrNull('nextMatchId') != null
          ? drift.Value(strOrNull('nextMatchId')!)
          : const drift.Value.absent(),
      nextMatchDate: strOrNull('nextMatchDate') != null
          ? drift.Value(strOrNull('nextMatchDate')!)
          : const drift.Value.absent(),
      version: intOrNull('version') != null
          ? drift.Value(intOrNull('version')!)
          : const drift.Value.absent(),
      createdAt: drift.Value(DateTime.parse(map['createdAt'])),
      updatedAt: drift.Value(DateTime.parse(map['updatedAt'])),
      isSynced: const drift.Value(true),
    );
  }

  Map<String, dynamic> _userProfileToMap(db.UserProfile profile) {
    return {
      'id': profile.id,
      'userId': profile.userId,
      'selectedTeamId': profile.selectedTeamId,
      // FIX-AUDIT-H1.1: ver nota en _playerToMap (LWW roto sin version).
      'version': profile.version,
      'createdAt': profile.createdAt.toIso8601String(),
      'updatedAt': profile.updatedAt.toIso8601String(),
    };
  }

  db.UserProfilesCompanion _mapToUserProfileCompanion(
    Map<String, dynamic> map,
    String userId,
  ) {
    return db.UserProfilesCompanion(
      id: drift.Value(map['id']),
      userId: drift.Value(userId),
      selectedTeamId: drift.Value(map['selectedTeamId']),
      createdAt: drift.Value(DateTime.parse(map['createdAt'])),
      updatedAt: drift.Value(DateTime.parse(map['updatedAt'])),
      isSynced: const drift.Value(true),
    );
  }

  // ── Sync User Profile ─────────────────────────────────────────────────────

  Future<void> syncUserProfile() async {
    final userId = _firebaseService.currentUserId;
    if (userId == null) return;

    if (!(await isOnline())) return;

    try {
      final unsyncedProfile = await _database.getUnsyncedUserProfile(userId);
      if (unsyncedProfile != null) {
        final profileData = _userProfileToMap(unsyncedProfile);
        await _firebaseService.saveUserProfile(userId, profileData);
        await _database.markUserProfileSynced(unsyncedProfile.id);
      }
    } catch (e, st) {
      // ✅ RETHROW - NO silenciar fallos de sincronización
      AppLogger.error(
        'Error sincronizando perfil de usuario',
        exception: e,
        stackTrace: st,
        code: 'SYNC_USER_PROFILE_ERROR',
      );
      rethrow;
    }
  }

  // ── Dispose ───────────────────────────────────────────────────────────────

  void dispose() {
    stopAutoSync();
  }
}

// ── Sync Result ───────────────────────────────────────────────────────────

class SyncResult {
  final bool success;
  final String? message;

  SyncResult.success() : success = true, message = null;

  SyncResult.error(String error) : success = false, message = error;

  SyncResult.alreadySyncing()
    : success = false,
      message = 'Sync already in progress';

  SyncResult.noUser() : success = false, message = 'No user logged in';

  SyncResult.offline() : success = false, message = 'No internet connection';
}
