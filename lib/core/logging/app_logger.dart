import 'package:flutter/foundation.dart';
import 'package:futbol_manager/core/domain/exceptions/game_business_exceptions.dart';

/// CLASE AUXILIAR: Entrada de log
class LogEntry {
  final DateTime timestamp;
  final String level; // 'ERROR', 'WARNING', 'INFO'
  final String message;
  final String? code;
  final Exception? exception;

  LogEntry({
    required this.timestamp,
    required this.level,
    required this.message,
    this.code,
    this.exception,
  });

  @override
  String toString() {
    return '[${timestamp.toString().split('.')[0]}] [$level${code != null ? ':$code' : ''}] $message';
  }
}

/// Sistema CENTRALIZADO de logging y validación - MEJORADO
/// ✅ PROPÓSITO:
/// - Logging consistente en TODO el código
/// - Excepciones específicas de negocio (NUNCA genéricas)
/// - Historial de errores para debugging y análisis
/// - Tracking de operaciones críticas (data, sync)
///
/// ✅ NUNCA USAR:
/// - print()
/// - debugPrint() directo
/// - Exception() genérica
///
/// ✅ SIEMPRE USAR:
/// - AppLogger.info(), .warning(), .error()
/// - AppLogger.throwBusinessRuleViolation(), etc
class AppLogger {
  static const String _prefix = '🎮 FM:';

  // ✅ Histórico de errores para debugging
  static final List<LogEntry> _errorHistory = [];
  static const int _maxHistoryEntries = 100;

  // Categorías de log
  static const String _gameState = '💰 GAME_STATE';
  static const String _data = '💾 DATA';
  static const String _error = '❌ ERROR';
  static const String _warning = '⚠️  WARNING';
  static const String _info = 'ℹ️  INFO';
  static const String _sync = '🔄 SYNC';
  static const String _validation = '✓ VALIDATION';

  /// Log información general
  static void info(String message) {
    if (kDebugMode) {
      debugPrint('$_prefix $_info | $message');
    }
  }

  /// Log de advertencia - algo que debería ser revisado
  static void warning(String message) {
    if (kDebugMode) {
      debugPrint('$_prefix $_warning | $message');
    }
    _addToHistory(
      LogEntry(timestamp: DateTime.now(), level: 'WARNING', message: message),
    );
  }

  /// Log de error - algo que definitivamente está mal
  /// ✅ IMPORTANTE: Registra en historial para debugging
  static void error(
    String message, {
    Object? exception,
    StackTrace? stackTrace,
    String? code,
  }) {
    if (kDebugMode) {
      debugPrint('$_prefix $_error | $message');
      if (exception != null) {
        debugPrint('  Exception: $exception');
      }
      if (stackTrace != null) {
        debugPrint('  StackTrace: $stackTrace');
      }
    }
    _addToHistory(
      LogEntry(
        timestamp: DateTime.now(),
        level: 'ERROR',
        message: message,
        code: code,
        exception: exception is Exception ? exception : null,
      ),
    );
  }

  /// ✅ LANZAR Y LOGUEAR: Fondos insuficientes
  static Never throwInsufficientFunds({
    required int required,
    required int available,
  }) {
    final msg =
        'Fondos insuficientes: requiere $required M, disponible $available M';
    error(msg, code: 'INSUFFICIENT_FUNDS');
    throw InsufficientFundsException(required: required, available: available);
  }

  /// ✅ LANZAR Y LOGUEAR: Operación ya completada
  static Never throwOperationAlreadyCompleted({
    required String entityId,
    required String entityType,
  }) {
    final msg =
        '$entityType ($entityId) ya fue completado y no se puede editar';
    error(msg, code: 'ALREADY_COMPLETED');
    throw OperationAlreadyCompletedException(
      entityId: entityId,
      entityType: entityType,
    );
  }

  /// ✅ LANZAR Y LOGUEAR: Violación de regla de negocio
  static Never throwBusinessRuleViolation({
    required String message,
    String? code,
  }) {
    error(message, code: code ?? 'BUSINESS_RULE');
    throw BusinessRuleViolation(message: message, code: code);
  }

  /// ✅ LANZAR Y LOGUEAR: Conflicto de sincronización
  static Never throwSyncConflict({
    required int localVersion,
    required int remoteVersion,
    required String entityId,
  }) {
    final msg =
        'Conflicto de sincronización en $entityId: local v$localVersion, remote v$remoteVersion';
    error(msg, code: 'SYNC_CONFLICT');
    throw SyncConflictException(
      localVersion: localVersion,
      remoteVersion: remoteVersion,
      entityId: entityId,
    );
  }

  /// ✅ LANZAR Y LOGUEAR: Sincronización en progreso
  static Never throwSyncInProgress() {
    const msg =
        'Sincronización en progreso. Intenta de nuevo en unos momentos.';
    error(msg, code: 'SYNC_IN_PROGRESS');
    throw SyncInProgressException();
  }

  /// ✅ LANZAR Y LOGUEAR: Entidad no encontrada
  static Never throwEntityNotFound({
    required String entityId,
    required String entityType,
  }) {
    final msg = '$entityType con ID $entityId no encontrado';
    error(msg, code: 'NOT_FOUND');
    throw EntityNotFoundException(entityId: entityId, entityType: entityType);
  }

  /// ✅ LANZAR Y LOGUEAR: Violación de integridad de datos
  static Never throwDataIntegrity({
    required String message,
    required String detail,
  }) {
    error('$message - $detail', code: 'DATA_INTEGRITY');
    throw DataIntegrityException(message: message, detail: detail);
  }

  /// Log de cambios en GameState
  static void gameStateChange({
    required String field,
    required Object? oldValue,
    required Object? newValue,
  }) {
    if (kDebugMode) {
      debugPrint('$_prefix $_gameState | $field: $oldValue → $newValue');
    }
  }

  /// Log de cambios en AuthState
  static void authStateChange({
    required String reason,
    String? oldProvider,
    String? newProvider,
    String? oldEmail,
    String? newEmail,
  }) {
    if (kDebugMode) {
      final oldLabel = oldProvider != null ? '$oldProvider($oldEmail)' : 'null';
      final newLabel = newProvider != null ? '$newProvider($newEmail)' : 'null';
      debugPrint('$_prefix 🔐 AUTH | $reason: $oldLabel → $newLabel');
    }
  }

  /// Log de operación de datos (lectura, escritura, eliminación)
  static void dataOperation({
    required String operation, // 'CREATE', 'READ', 'UPDATE', 'DELETE'
    required String entity, // 'Player', 'Match', 'Transaction'
    required String details,
  }) {
    if (kDebugMode) {
      debugPrint('$_prefix $_data | [$operation] $entity: $details');
    }
  }

  /// ✅ Log de evento de sincronización
  static void logSyncEvent({
    required String entity,
    required bool upload,
    required bool success,
    String? details,
  }) {
    final direction = upload ? '⬆️ UP' : '⬇️ DOWN';
    final status = success ? '✅' : '❌';
    final msg =
        '$status [$direction] $entity${details != null ? ': $details' : ''}';

    if (kDebugMode) {
      debugPrint('$_prefix $_sync | $msg');
    }

    if (!success) {
      _addToHistory(
        LogEntry(
          timestamp: DateTime.now(),
          level: 'WARNING',
          message: msg,
          code: 'SYNC_FAILED',
        ),
      );
    }
  }

  /// ✅ Log de validación (ejecutada correctamente)
  static void logValidationPassed({
    required String validationType,
    required String entity,
  }) {
    if (kDebugMode) {
      debugPrint('$_prefix $_validation | [$validationType] $entity ✓');
    }
  }

  // ── VALIDADORES PREVENTIVOS ────────────────────────────────────────

  /// ✅ Validar cambio de fondos (no puede ser negativo sin control)
  static void validateFundsChange(int oldValue, int newValue) {
    if (newValue < 0) {
      throwBusinessRuleViolation(
        message: 'Dinero negativo detectado: $newValue (anterior: $oldValue)',
        code: 'NEGATIVE_FUNDS',
      );
    }

    // Advertencia si cambio drástico (más de 500M de una vez)
    final diff = (newValue - oldValue).abs();
    if (diff > 500) {
      warning('Cambio grande en fondos: $oldValue → $newValue (Δ=$diff)M');
    }
  }

  /// ✅ Validar que un porcentaje esté entre 0-100
  static void validatePercentage(String field, int oldValue, int newValue) {
    if (newValue < 0 || newValue > 100) {
      throwBusinessRuleViolation(
        message: '$field fuera de rango: $newValue% (anterior: $oldValue%)',
        code: 'INVALID_PERCENTAGE',
      );
    }
  }

  /// Detectar cambios sospechosos de jugadores
  static void validatePlayerData({
    required String playerId,
    required String? oldTeamId,
    required String? newTeamId,
    required int? oldOverall,
    required int? newOverall,
  }) {
    if (oldTeamId != newTeamId && newTeamId != null) {
      info('Jugador#$playerId transferido: $oldTeamId → $newTeamId');
    }

    if (oldOverall != null && newOverall != null) {
      final diff = newOverall - oldOverall;
      if (diff.abs() > 5) {
        warning(
          'Cambio grande en overall jugador#$playerId: $oldOverall → $newOverall',
        );
      }
    }
  }

  /// Log de inicialización
  static void logInitialization(String component, {bool success = true}) {
    final status = success ? '✅' : '❌';
    info('$status Inicialización: $component');
  }

  // ── HISTORIAL Y DEBUGGING ──────────────────────────────────────────

  /// Obtener últimos N errores (para debugging/reporting)
  static List<LogEntry> getErrorHistory({int limit = 20}) {
    return _errorHistory.toList().reversed.take(limit).toList();
  }

  /// Limpiar historial de errores
  static void clearErrorHistory() {
    _errorHistory.clear();
  }

  /// Privado: Agregar al historial
  static void _addToHistory(LogEntry entry) {
    _errorHistory.add(entry);
    if (_errorHistory.length > _maxHistoryEntries) {
      _errorHistory.removeAt(0);
    }
  }

  /// Obtener formato legible del historial (para debugging)
  static String getErrorHistoryAsString() {
    if (_errorHistory.isEmpty) return 'Sin errores registrados';
    return _errorHistory.map((e) => e.toString()).join('\n');
  }

  /// ✅ Espiar historial en consola
  static void printErrorHistory() {
    debugPrint('\n$_prefix === ERROR HISTORY ===');
    for (final entry in getErrorHistory()) {
      debugPrint('  $entry');
    }
    debugPrint('$_prefix === END HISTORY ===\n');
  }
}
