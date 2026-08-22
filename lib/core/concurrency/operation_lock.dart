import 'dart:async';
import '../../core/logging/app_logger.dart';

/// Excepción lanzada cuando la espera por un lock supera el timeout.
///
/// FIX-LOCK-TIMEOUT: antes los waiters esperaban INDEFINIDAMENTE; una
/// operación colgada dentro del lock (p. ej. I/O de red sin respuesta)
/// bloqueaba la clave para siempre y con ella TODA operación económica del
/// juego (adjustFunds/saveGameState/createPlayer), sin recuperación posible.
class LockWaitTimeoutException implements Exception {
  final String lockKey;
  final Duration timeout;

  LockWaitTimeoutException(this.lockKey, this.timeout);

  @override
  String toString() =>
      'LockWaitTimeoutException: espera por lock "$lockKey" superó '
      '${timeout.inSeconds}s (operación previa colgada)';
}

/// 🔒 CRITICAL OPERATION LOCK
///
/// Previene ejecución simultánea de operaciones críticas que pueden
/// causar inconsistencia de datos (compras de jugadores, transferencias, etc)
///
/// Uso:
/// ```dart
/// await operationLock.acquire('player_purchase_userId', () async {
///   // Esta operación se ejecuta en exclusión mutua
///   await playerRepository.createPlayer(...);
/// });
/// ```
class OperationLock {
  final Map<String, Completer<void>> _locks = {};

  /// FIX-LOCK-TIMEOUT: tiempo máximo de ESPERA por un lock ya adquirido.
  /// No limita la duración de la operación dentro del lock, solo evita que
  /// un waiter quede colgado para siempre si el titular nunca libera.
  static const Duration defaultWaitTimeout = Duration(seconds: 30);

  /// Adquiere un lock para una clave específica y ejecuta la operación
  /// Si el lock ya está adquirido, espera a que se libere (con [waitTimeout]
  /// como límite; al agotarse lanza [LockWaitTimeoutException]).
  Future<T> acquire<T>(
    String lockKey,
    Future<T> Function() operation, {
    Duration waitTimeout = defaultWaitTimeout,
  }) async {
    final deadline = DateTime.now().add(waitTimeout);

    // Si ya existe un lock, esperar a que se libere
    while (_locks.containsKey(lockKey)) {
      AppLogger.warning('Operation $lockKey already in progress - waiting...');
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw LockWaitTimeoutException(lockKey, waitTimeout);
      }
      try {
        await _locks[lockKey]!.future.timeout(remaining);
      } on TimeoutException {
        AppLogger.error(
          'Timeout esperando lock $lockKey tras ${waitTimeout.inSeconds}s',
          code: 'OPERATION_LOCK_TIMEOUT',
        );
        throw LockWaitTimeoutException(lockKey, waitTimeout);
      }
    }

    // Crear nuevo lock
    final completer = Completer<void>();
    _locks[lockKey] = completer;

    try {
      AppLogger.dataOperation(
        operation: 'LOCK_ACQUIRE',
        entity: 'OperationLock',
        details: 'lockKey: $lockKey',
      );

      // Ejecutar operación
      final result = await operation();

      AppLogger.dataOperation(
        operation: 'LOCK_RELEASE',
        entity: 'OperationLock',
        details: 'lockKey: $lockKey (success)',
      );

      return result;
    } catch (e, st) {
      AppLogger.error(
        'Error during locked operation: $lockKey',
        exception: e,
        stackTrace: st,
        code: 'OPERATION_LOCK_ERROR',
      );
      rethrow;
    } finally {
      // Liberar el lock
      _locks.remove(lockKey);
      completer.complete();
    }
  }

  /// Verifica si hay un lock activo para una clave
  bool isLocked(String lockKey) => _locks.containsKey(lockKey);

  /// Obtiene el número de locks activos
  int get activeLocksCount => _locks.length;
}

/// Instancia global del operation lock
final operationLock = OperationLock();
