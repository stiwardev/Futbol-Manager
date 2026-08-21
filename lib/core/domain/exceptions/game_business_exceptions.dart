/// Excepciones de negocio específicas para Game Management
/// ✅ NUNCA usen Exception() genérica - siempre lancen estas
library;

/// Excepción base para todas las operaciones de negocio
abstract class GameBusinessException implements Exception {
  final String message;
  final String? code;
  final dynamic originalException;

  GameBusinessException({
    required this.message,
    this.code,
    this.originalException,
  });

  @override
  String toString() => 'GameBusinessException[$code]: $message';
}

/// ❌ OPERACIÓN RECHAZADA - Validación de negocio falló
class BusinessRuleViolation extends GameBusinessException {
  BusinessRuleViolation({
    required super.message,
    String? code,
    super.originalException,
  }) : super(code: code ?? 'BUSINESS_RULE_VIOLATION');
}

/// ❌ FONDOS INSUFICIENTES
class InsufficientFundsException extends GameBusinessException {
  final int required;
  final int available;

  InsufficientFundsException({
    required this.required,
    required this.available,
    super.originalException,
  }) : super(
         message:
             'Fondos insuficientes: requiere $required M, disponible $available M',
         code: 'INSUFFICIENT_FUNDS',
       );
}

/// ❌ OPERACIÓN YA COMPLETADA
class OperationAlreadyCompletedException extends GameBusinessException {
  final String entityId;
  final String entityType;

  OperationAlreadyCompletedException({
    required this.entityId,
    required this.entityType,
    super.originalException,
  }) : super(
         message:
             '$entityType ($entityId) ya fue completado y no se puede editar',
         code: 'OPERATION_ALREADY_COMPLETED',
       );
}

/// ❌ CONFLICTO DE SINCRONIZACIÓN
class SyncConflictException extends GameBusinessException {
  final int localVersion;
  final int remoteVersion;
  final String entityId;

  SyncConflictException({
    required this.localVersion,
    required this.remoteVersion,
    required this.entityId,
    super.originalException,
  }) : super(
         message:
             'Conflicto de sincronización en $entityId: local v$localVersion, remote v$remoteVersion',
         code: 'SYNC_CONFLICT',
       );
}

/// ❌ ENTIDAD NO ENCONTRADA
class EntityNotFoundException extends GameBusinessException {
  final String entityId;
  final String entityType;

  EntityNotFoundException({
    required this.entityId,
    required this.entityType,
    super.originalException,
  }) : super(
         message: '$entityType con ID $entityId no encontrado',
         code: 'ENTITY_NOT_FOUND',
       );
}

/// ❌ CAMBIOS SIN SINCRONIZAR
class UnsyncedChangesException extends GameBusinessException {
  final int pendingChanges;
  final int minutesSinceLastSync;

  UnsyncedChangesException({
    required this.pendingChanges,
    required this.minutesSinceLastSync,
    super.originalException,
  }) : super(
         message:
             '$pendingChanges cambios sin sincronizar hace $minutesSinceLastSync minutos',
         code: 'UNSYNCED_CHANGES',
       );
}

/// ⚠️ SYNC EN PROGRESO - No permitir operaciones mientras sync corre
class SyncInProgressException extends GameBusinessException {
  SyncInProgressException({super.originalException})
    : super(
        message:
            'Sincronización en progreso. Intenta de nuevo en unos momentos.',
        code: 'SYNC_IN_PROGRESS',
      );
}

/// ❌ VIOLACIÓN DE RESTRICCIÓN DE DATOS
class DataIntegrityException extends GameBusinessException {
  final String detail;

  DataIntegrityException({
    required super.message,
    required this.detail,
    super.originalException,
  }) : super(code: 'DATA_INTEGRITY_VIOLATION');
}
