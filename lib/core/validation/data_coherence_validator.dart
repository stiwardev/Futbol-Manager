import 'package:flutter/material.dart';
import '../logging/app_logger.dart';

/// Suite de validación de coherencia de datos
/// Ejecutar periódicamente para validar que la app está en estado consistente
class DataCoherenceValidator {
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
