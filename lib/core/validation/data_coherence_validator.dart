import 'package:flutter/material.dart';
import '../logging/app_logger.dart';
import '../../data/local/database.dart' as db;

/// Suite de validación de coherencia de datos
/// Ejecutar periódicamente para validar que la app está en estado consistente
class DataCoherenceValidator {
  /// COHERENCE-ACTIVATE-FIX: esta clase NO tenía ningún llamador en toda la
  /// app (código muerto desde su creación). [runDatabaseValidation] es el
  /// punto de entrada de alto nivel: se autoabastece leyendo la BD y ejecuta
  /// los checks REALES y alcanzables. Se invoca tras inicializar el DataManager
  /// (main.dart).
  static Future<List<String>> runDatabaseValidation(
    db.AppDatabase database,
  ) async {
    final errors = <String>[];

    try {
      // ── Economía ──
      final gameStates = await database.select(database.gameStates).get();
      final gs = gameStates.isEmpty ? null : gameStates.first;
      if (gs != null) {
        // Suelo de deuda documentado (FIX-FIN-DEUDA): por debajo de -99999M
        // el estado es imposible/corrupto.
        if (gs.fundsMillions < -99999) {
          errors.add(
            '❌ CRÍTICO: Fondos imposibles (${gs.fundsMillions}M < -99999M)',
          );
          AppLogger.error(
            'Coherencia: fondos imposibles ${gs.fundsMillions}M',
            code: 'COHERENCE_FUNDS_CORRUPT',
          );
        }
      }

      // ── Plantilla vs equipos ──
      final teams = await database.select(database.teams).get();
      final teamIds = teams.map((t) => t.id).toSet();
      final players = await database.select(database.players).get();

      final playersPerTeam = <String, int>{};
      final orphanPlayers = <db.Player>[];
      for (final p in players) {
        playersPerTeam.update(p.teamId, (v) => v + 1, ifAbsent: () => 1);
        // GAMEPLAY-CHECK-FIX: el check original "jugador en 2 equipos" era
        // INALCANZABLE (una fila de players solo trae un teamId). El check
        // alcanzable y útil equivalente es detectar HUÉRFANOS: teamId que no
        // existe en teams ni es el sentinel 'free_agent'.
        final isFreeAgent = p.teamId == 'free_agent';
        final isRetired = p.transferStatus == 'retired';
        if (!isFreeAgent && !isRetired && !teamIds.contains(p.teamId)) {
          orphanPlayers.add(p);
        }
      }

      for (final p in orphanPlayers.take(10)) {
        errors.add('❌ CRÍTICO: Jugador huérfano #${p.id} (${p.name}) → '
            'teamId "${p.teamId}" no existe');
        AppLogger.error(
          'Jugador huérfano: ${p.id} teamId=${p.teamId}',
          code: 'COHERENCE_ORPHAN_PLAYER',
        );
      }
      if (orphanPlayers.length > 10) {
        errors.add(
          '⚠️ ...y ${orphanPlayers.length - 10} jugadores huérfanos más',
        );
      }

      // ── Límites de plantilla ──
      final squadErrors = validateSquad(
        totalPlayers: players.length,
        expectedCount: players.length,
        playersPerTeam: playersPerTeam,
        duplicateCheck: const [],
      );
      errors.addAll(squadErrors);

      AppLogger.info(
        '🔍 Coherencia BD: ${players.length} jugadores, '
        '${teams.length} equipos, ${errors.length} problema(s)',
      );
    } catch (e) {
      AppLogger.error(
        'Validación de coherencia falló',
        exception: e,
        code: 'COHERENCE_RUN_FAIL',
      );
    }

    return errors;
  }

  /// Valida la coherencia económica del juego
  /// Detecta: dinero negativo, transacciones no registradas, etc
  static List<String> validateEconomy({
    required int currentFunds,
    required int expectedMinimum,
  }) {
    final errors = <String>[];

    // Check 1: Dinero negativo (CRÍTICO)
    if (currentFunds < 0) {
      errors.add('❌ CRÍTICO: Dinero negativo ($currentFunds)');
      AppLogger.error('Dinero negativo detectado: $currentFunds');
    }

    // Check 2: Fondos por debajo del mínimo permitido
    if (currentFunds < expectedMinimum) {
      errors.add('⚠️  Fondos por debajo del mínimo esperado');
      AppLogger.warning('Fondos bajos: $currentFunds < $expectedMinimum');
    }

    return errors;
  }

  /// Valida coherencia de plantilla
  /// Detecta: jugadores duplicados, alineaciones inválidas, etc
  static List<String> validateSquad({
    required int totalPlayers,
    required int expectedCount,
    required Map<String, int> playersPerTeam,
    required List<String> duplicateCheck,
  }) {
    final errors = <String>[];

    // Check 1: Cantidad de jugadores
    if (totalPlayers != expectedCount) {
      errors.add(
        '⚠️  Cantidad de jugadores inconsistente: $totalPlayers != $expectedCount',
      );
    }

    // Check 2: Jugadores duplicados
    final seen = <String>{};
    for (final playerId in duplicateCheck) {
      if (seen.contains(playerId)) {
        errors.add('❌ CRÍTICO: Jugador duplicado (#$playerId)');
        AppLogger.error('Jugador duplicado detectado: $playerId');
      }
      seen.add(playerId);
    }

    // Check 3: Validar que no hay equipos sin jugadores
    for (final entry in playersPerTeam.entries) {
      if (entry.value == 0) {
        errors.add('⚠️  Equipo sin jugadores: ${entry.key}');
      }
      if (entry.value > 25) {
        errors.add(
          '⚠️  Equipo con demasiados jugadores: ${entry.key} (${entry.value})',
        );
      }
    }

    return errors;
  }

  /// Valida coherencia de persistencia
  /// Detecta: datos no guardados, sync fallidos, etc
  static List<String> validatePersistence({
    required int lastSyncTime,
    required bool isOnline,
    required int unsavedChanges,
  }) {
    final errors = <String>[];

    // Check 1: Cambios sin guardar por mucho tiempo
    final timeSinceSync = DateTime.now().millisecondsSinceEpoch - lastSyncTime;
    if (isOnline && timeSinceSync > 5 * 60 * 1000 && unsavedChanges > 0) {
      // 5 minutos sin sincronizar teniendo cambios pendientes
      errors.add('⚠️  Cambios sin sincronizar por ${timeSinceSync ~/ 1000}s');
      AppLogger.warning('Datos pendientes de sincronizar');
    }

    // Check 2: Modo offline con cambios
    if (!isOnline && unsavedChanges > 0) {
      AppLogger.info('Modo offline: $unsavedChanges cambios pendientes');
    }

    return errors;
  }

  /// Valida patrones sospechosos de comportamiento
  /// Detecta: cambios imposibles (jugador en 2 equipos), etc
  static List<String> validateGameplayLogic({
    required List<PlayerSnapshot> players,
  }) {
    final errors = <String>[];
    final playerToTeams = <String, Set<String>>{};

    // Mapear jugadores a equipos
    for (final player in players) {
      playerToTeams.putIfAbsent(player.id, () => {});
      playerToTeams[player.id]!.add(player.teamId);
    }

    // Check: Un jugador no puede estar en 2 equipos
    for (final entry in playerToTeams.entries) {
      if (entry.value.length > 1) {
        errors.add(
          '❌ CRÍTICO: Jugador #${entry.key} en múltiples equipos: ${entry.value}',
        );
        AppLogger.error('Jugador en múltiples equipos: ${entry.key}');
      }
    }

    return errors;
  }

  /// Ejecutar toda la suite de validación
  /// Retorna lista de todos los errores encontrados
  static List<String> runFullValidation({
    // Economía
    required int currentFunds,
    required int minimumFunds,
    // Plantilla
    required int totalPlayers,
    required int expectedPlayers,
    required Map<String, int> playersPerTeam,
    required List<String> allPlayerIds,
    // Persistencia
    required int lastSyncTime,
    required bool isOnline,
    required int unsavedChanges,
    // Gameplay
    required List<PlayerSnapshot> players,
  }) {
    final allErrors = <String>[];

    AppLogger.info('🔍 Iniciando validación de coherencia...');

    // Ejecutar todas las validaciones
    allErrors.addAll(
      validateEconomy(
        currentFunds: currentFunds,
        expectedMinimum: minimumFunds,
      ),
    );

    allErrors.addAll(
      validateSquad(
        totalPlayers: totalPlayers,
        expectedCount: expectedPlayers,
        playersPerTeam: playersPerTeam,
        duplicateCheck: allPlayerIds,
      ),
    );

    allErrors.addAll(
      validatePersistence(
        lastSyncTime: lastSyncTime,
        isOnline: isOnline,
        unsavedChanges: unsavedChanges,
      ),
    );

    allErrors.addAll(validateGameplayLogic(players: players));

    // Resumen
    if (allErrors.isEmpty) {
      AppLogger.info('✅ Validación OK - Sin errores detectados');
    } else {
      AppLogger.warning(
        '⚠️  Validación encontró ${allErrors.length} problema(s)',
      );
      for (final error in allErrors) {
        debugPrint('  $error');
      }
    }

    return allErrors;
  }
}

/// Snapshot de jugador para validación
class PlayerSnapshot {
  final String id;
  final String teamId;
  final String name;

  PlayerSnapshot({required this.id, required this.teamId, required this.name});
}
