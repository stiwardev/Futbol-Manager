import '../local/database.dart' as db;
import '../../core/logging/app_logger.dart';
import '../firebase/firebase_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class TacticsRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final _uuid = const Uuid();

  TacticsRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
  }) : _database = database,
       _firebaseService = firebaseService;

  // ── Create Tactic ─────────────────────────────────────────────────────────

  Future<String> createTactic({
    required String name,
    required String formation,
    required String mentalidad,
    required double presion,
    required double amplitud,
    required double ritmo,
    bool isActive = false,
    // R6-FIX: ownerUserId permite crear tácticas para equipos CPU
    // ('cpu_<teamId>'). Antes, la IA guardaba sus tácticas con el userId del
    // usuario → ~19 filas basura por jornada, nunca encontraba las suyas y
    // contaminaba la lista del jugador.
    String? ownerUserId,
  }) async {
    final userId = ownerUserId ?? _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final tacticId = _uuid.v4();
    final now = DateTime.now();

    final tactic = db.TacticsCompanion(
      id: drift.Value(tacticId),
      userId: drift.Value(userId),
      name: drift.Value(name),
      formation: drift.Value(formation),
      mentalidad: drift.Value(mentalidad),
      presion: drift.Value(presion),
      amplitud: drift.Value(amplitud),
      ritmo: drift.Value(ritmo),
      isActive: drift.Value(isActive),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertTactic(tactic);

    return tacticId;
  }

  // ── Get Tactic ────────────────────────────────────────────────────────────

  Future<db.Tactic?> getTactic(String id) async {
    return await _database.getTactic(id);
  }

  // ── Get All Tactics ───────────────────────────────────────────────────────

  Future<List<db.Tactic>> getAllTactics() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(
      _database.tactics,
    )..where((tbl) => tbl.userId.equals(userId))).get();
  }

  // ── Get Active Tactic ─────────────────────────────────────────────────────

  Future<db.Tactic?> getActiveTactic() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return null;

    final tactics =
        await (_database.select(_database.tactics)..where(
              (tbl) => tbl.userId.equals(userId) & tbl.isActive.equals(true),
            ))
            .get();

    // R6-FIX: descartar tácticas CPU (contaminación histórica bajo el userId
    // del usuario) y devolver la más reciente de forma determinista (antes
    // devolvía `tactics.first` sin orden, pudiendo ser una táctica CPU).
    final userTactics = tactics
        .where((t) => !(t.name.startsWith('CPU ')))
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return userTactics.isNotEmpty ? userTactics.first : null;
  }

  // ── Get Tactic By Team/User ID (for CPU teams) ───────────────────────────

  /// Get active tactic for a specific team (CPU or user)
  /// For CPU teams, userId will be 'cpu_${teamId}'
  Future<db.Tactic?> getTacticByTeamId(String teamId) async {
    final cpuUserId = 'cpu_$teamId';

    final tactics =
        await (_database.select(_database.tactics)..where(
              (tbl) => tbl.userId.equals(cpuUserId) & tbl.isActive.equals(true),
            ))
            .get();
    return tactics.isNotEmpty ? tactics.first : null;
  }

  // ── Get Tactics By Teams (Batch) ──────────────────────────────────────────
  /// Gets active tactics for multiple teams in a single query
  /// Returns a map of teamId -> tactic
  ///
  /// Performance: O(n) where n = teams
  /// vs O(n * r) for individual queries (r = DB roundtrip time)
  ///
  /// Replaces 38 sequential `getTacticByTeamId()` calls with 1 query
  Future<Map<String, db.Tactic>> getTacticsByTeams(Set<String> teamIds) async {
    if (teamIds.isEmpty) return {};

    // Build list of CPU user IDs
    final cpuUserIds = teamIds.map((id) => 'cpu_$id').toList();

    // Fetch all active tactics
    final tactics =
        await (_database.select(_database.tactics)..where(
              (tbl) => tbl.userId.isIn(cpuUserIds) & tbl.isActive.equals(true),
            ))
            .get();

    // Map back to team IDs
    final result = <String, db.Tactic>{};
    for (final tactic in tactics) {
      if (tactic.userId.startsWith('cpu_')) {
        final teamId = tactic.userId.replaceFirst('cpu_', '');
        result[teamId] = tactic;
      }
    }

    return result;
  }

  // ── Update Tactic ─────────────────────────────────────────────────────────

  Future<void> updateTactic(
    String id, {
    String? name,
    String? formation,
    String? mentalidad,
    double? presion,
    double? amplitud,
    double? ritmo,
    bool? isActive,
    // TACTICS-FIX: capitán y lanzadores de balón parado (IDs separados por coma).
    String? captainId,
    String? setPieceTakers,
  }) async {
    final existing = await getTactic(id);
    if (existing == null) throw Exception('Tactic not found');

    final updated = db.TacticsCompanion(
      id: drift.Value(id),
      userId: drift.Value(existing.userId),
      name: drift.Value(name ?? existing.name),
      formation: drift.Value(formation ?? existing.formation),
      mentalidad: drift.Value(mentalidad ?? existing.mentalidad),
      presion: drift.Value(presion ?? existing.presion),
      amplitud: drift.Value(amplitud ?? existing.amplitud),
      ritmo: drift.Value(ritmo ?? existing.ritmo),
      isActive: drift.Value(isActive ?? existing.isActive),
      captainId: drift.Value(captainId ?? existing.captainId),
      setPieceTakers: drift.Value(setPieceTakers ?? existing.setPieceTakers),
      createdAt: drift.Value(existing.createdAt),
      updatedAt: drift.Value(DateTime.now()),
      isSynced: const drift.Value(false),
    );

    await _database.updateTactic(updated);
  }

  // ── Set Active Tactic ─────────────────────────────────────────────────────

  Future<void> setActiveTactic(String id) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    // TX-FIX: desactivar todas + activar la elegida en UNA transacción.
    // Antes era un bucle de updates sueltos: un crash a mitad dejaba al
    // usuario SIN táctica activa (getActiveTactic → null) y la alineación
    // desaparecía de todas las pantallas que la leen.
    await _database.transaction(() async {
      // Deactivate all tactics
      final allTactics = await getAllTactics();
      for (final tactic in allTactics) {
        await updateTactic(tactic.id, isActive: false);
      }

      // Activate the selected one
      await updateTactic(id, isActive: true);
    });
  }

  // ── Add Player Position ───────────────────────────────────────────────────

  Future<void> addPlayerPosition({
    required String tacticId,
    required String playerId,
    required double positionX,
    required double positionY,
    int? playerNumber,
    String? customRole,
  }) async {
    final positionId = _uuid.v4();
    final now = DateTime.now();

    final position = db.PlayerPositionsCompanion(
      id: drift.Value(positionId),
      tacticId: drift.Value(tacticId),
      playerId: drift.Value(playerId),
      positionX: drift.Value(positionX),
      positionY: drift.Value(positionY),
      playerNumber: playerNumber != null
          ? drift.Value(playerNumber)
          : drift.Value.absent(),
      customRole: customRole != null
          ? drift.Value(customRole)
          : drift.Value.absent(),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
    );

    await _database.insertPlayerPosition(position);
    // SYNC-FIX-2: la alineación vive embebida en el doc cloud de la táctica,
    // así que cualquier cambio de posiciones debe marcar la táctica SUCIA
    // (antes no se hacía → las posiciones nuevas nunca subían y la descarga
    // reponía el XI obsoleto del cloud).
    await _database.markTacticUnsynced(tacticId);
  }

  // ── Get Player Positions ──────────────────────────────────────────────────

  Future<List<db.PlayerPosition>> getPlayerPositions(String tacticId) async {
    return await (_database.select(
      _database.playerPositions,
    )..where((tbl) => tbl.tacticId.equals(tacticId))).get();
  }

  /// LINEUP-FIX: ids de jugadores de la alineación guardada para [tacticId].
  /// Vacío si la táctica no tiene alineación guardada (el motor auto-selecciona).
  Future<Set<String>> getStartingPlayerIds(String tacticId) async {
    try {
      final positions = await getPlayerPositions(tacticId);
      return positions.map((p) => p.playerId).toSet();
    } catch (e) {
      // FIX-LOG: devolver vacío hace que el motor auto-seleccione y pierda
      // la alineación guardada; debe quedar rastro de por qué falló.
      AppLogger.warning(
        'tactics_repo: alineación de $tacticId ilegible, el motor '
        'auto-seleccionará: $e',
      );
      return {};
    }
  }

  // ── Update Player Position ────────────────────────────────────────────────

  Future<void> updatePlayerPosition(
    String id, {
    double? positionX,
    double? positionY,
    int? playerNumber,
    String? customRole,
  }) async {
    final existing = await (_database.select(
      _database.playerPositions,
    )..where((tbl) => tbl.id.equals(id))).getSingleOrNull();

    if (existing == null) throw Exception('Player position not found');

    final updated = db.PlayerPositionsCompanion(
      id: drift.Value(id),
      tacticId: drift.Value(existing.tacticId),
      playerId: drift.Value(existing.playerId),
      positionX: drift.Value(positionX ?? existing.positionX),
      positionY: drift.Value(positionY ?? existing.positionY),
      playerNumber: drift.Value(playerNumber ?? existing.playerNumber),
      customRole: drift.Value(customRole ?? existing.customRole),
      createdAt: drift.Value(existing.createdAt),
      updatedAt: drift.Value(DateTime.now()),
    );

    await _database.updatePlayerPosition(updated);
    // SYNC-FIX-2: ver addPlayerPosition.
    await _database.markTacticUnsynced(existing.tacticId);
  }

  // ── Delete Player Position ────────────────────────────────────────────────

  Future<void> deletePlayerPosition(String id) async {
    // SYNC-FIX-2: recuperar tacticId ANTES de borrar para poder marcar la
    // táctica como sucia.
    final existing = await (_database.select(
      _database.playerPositions,
    )..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
    await _database.deletePlayerPosition(id);
    if (existing != null) {
      await _database.markTacticUnsynced(existing.tacticId);
    }
  }

  // ── Watch Tactics (Stream) ────────────────────────────────────────────────

  Stream<List<db.Tactic>> watchTactics() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(
      _database.tactics,
    )..where((tbl) => tbl.userId.equals(userId))).watch();
  }

  // ── Delete Tactic ─────────────────────────────────────────────────────────

  Future<void> deleteTactic(String id) async {
    // TX-FIX: posiciones + táctica en UNA transacción (mismo motivo que
    // setActiveTactic: sin transacción, un crash a mitad deja posiciones
    // huérfanas o una táctica parcialmente borrada).
    await _database.transaction(() async {
      // Delete associated player positions first
      final positions = await getPlayerPositions(id);
      for (final position in positions) {
        await deletePlayerPosition(position.id);
      }

      await _database.deleteTactic(id);
    });
  }
  // ── Save Player Positions (Batch) ─────────────────────────────────────────

  Future<void> savePlayerPositions(
    String tacticId,
    List<db.PlayerPositionsCompanion> positions,
  ) async {
    await _database.transaction(() async {
      // 1. Delete existing positions for this tactic
      final deleteQuery = _database.delete(_database.playerPositions)
        ..where((tbl) => tbl.tacticId.equals(tacticId));
      await deleteQuery.go();

      // 2. Insert new positions
      for (var pos in positions) {
        // Ensure tacticId is set correctly and generate new ID if needed
        final toInsert = pos.copyWith(
          id: pos.id.present ? pos.id : drift.Value(_uuid.v4()),
          tacticId: drift.Value(tacticId),
          createdAt: pos.createdAt.present
              ? pos.createdAt
              : drift.Value(DateTime.now()),
          updatedAt: drift.Value(DateTime.now()),
        );
        await _database.insertPlayerPosition(toInsert);
      }
    });

    // SYNC-FIX-2: CRÍTICO — marcar la táctica sucia DESPUÉS de guardar las
    // posiciones y ANTES del sync. Así la subida embebe la alineación NUEVA.
    // Antes: updateTactic() (llamado antes por la pantalla) sincronizaba el
    // doc con la alineación VIEJA, y savePlayerPositions no marcaba sucio →
    // el XI guardado nunca subía y la descarga lo reponía con el viejo.
    await _database.markTacticUnsynced(tacticId);
  }
}
