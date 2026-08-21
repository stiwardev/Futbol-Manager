import 'dart:async';
import '../../core/logging/app_logger.dart';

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

  /// Adquiere un lock para una clave específica y ejecuta la operación
  /// Si el lock ya está adquirido, espera a que se libere
  Future<T> acquire<T>(String lockKey, Future<T> Function() operation) async {
    // Si ya existe un lock, esperar a que se libere
    while (_locks.containsKey(lockKey)) {
      AppLogger.warning('Operation $lockKey already in progress - waiting...');
      await _locks[lockKey]!.future;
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
