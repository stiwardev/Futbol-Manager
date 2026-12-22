import 'package:futbol_manager/core/domain/entities/match_entity.dart';
import 'package:futbol_manager/core/domain/exceptions/game_business_exceptions.dart';

/// ✅ VALIDADOR PRO-ACTIVO
/// Verifica condiciones críticas ANTES de ejecutar operaciones
/// Lanza excepciones específicas para cada tipo de error
class BusinessValidator {
  /// ✅ Validar que hay dinero suficiente ANTES de gasto
  static void validateHasSufficientFunds({
    required int availableFunds,
    required int requiredAmount,
    String? operationName,
  }) {
    if (availableFunds < requiredAmount) {
      throw InsufficientFundsException(
        required: requiredAmount,
        available: availableFunds,
      );
    }
  }

  /// ✅ Validar cambio de fondos
  ///
  /// SOFT-LOCK-FIX: por defecto el nuevo monto no puede ser negativo, pero
  /// [min] permite un suelo de deuda para flujos que la admiten (coherente
  /// con FIX-FIN-DEUDA del motor financiero: deuda acumulada hasta -99999 M).
  /// Antes saveGameState rechazaba CUALQUIER negativo y el rollover de fin de
  /// temporada quedaba en soft-lock permanente si el premio no cubría la
  /// deuda (excepción → rollback total → reintento infinito).
  static void validateFundsChange({
    required int currentFunds,
    required int newFunds,
    int min = 0,
  }) {
    if (newFunds < min) {
      throw BusinessRuleViolation(
        message:
            'Fondos por debajo del mínimo permitido ($min M). '
            'Intento: $newFunds M (saldo actual: $currentFunds M)',
        code: 'NEGATIVE_FUNDS_ATTEMPTED',
      );
    }
  }

  /// ✅ Validar que un match no ha sido jugado ANTES de editar
  static void validateCanEditMatch(MatchEntity match) {
    if (!match.canBeEdited) {
      throw OperationAlreadyCompletedException(
        entityId: match.id,
        entityType: 'Match',
      );
    }
  }

  /// ✅ Validar que la entidad está activa
  static void validateEntityIsActive({
    required String entityId,
    required String entityType,
    required bool isActive,
  }) {
    if (!isActive) {
      throw BusinessRuleViolation(
        message:
            '$entityType ($entityId) ha sido eliminado y no se puede modificar',
        code: 'ENTITY_DELETED',
      );
    }
  }

  /// ✅ Validar que no hay version conflict
  static void validateVersionCompatibility({
    required int localVersion,
    required int remoteVersion,
    required String entityId,
  }) {
    // Si versión local es MÁS NUEVA que remota, no hay conflicto
    // (Los cambios locales son posteriores)
    if (localVersion < remoteVersion) {
      throw SyncConflictException(
        localVersion: localVersion,
        remoteVersion: remoteVersion,
        entityId: entityId,
      );
    }
  }

  /// ✅ Validar estatus financiero general antes de operaciones críticas
  static void validateFinancialHealth({
    required int funds,
    String? operationName,
  }) {
    if (funds < 0) {
      throw BusinessRuleViolation(
        message:
            'Situación financiera crítica: deuda acumulada. Operación rechazada.',
        code: 'FINANCIAL_DEBT_CRITICAL',
      );
    }
  }

  /// ✅ Validar rango de valores (0-100, 0-999M, etc)
  static void validateRange({
    required int value,
    required int min,
    required int max,
    required String fieldName,
  }) {
    if (value < min || value > max) {
      throw BusinessRuleViolation(
        message: '$fieldName debe estar entre $min y $max, recibido: $value',
        code: 'INVALID_RANGE',
      );
    }
  }

  /// ✅ Validar que no está vacío
  static void validateNotEmpty({
    required String? value,
    required String fieldName,
  }) {
    if (value == null || value.isEmpty) {
      throw BusinessRuleViolation(
        message: '$fieldName no puede estar vacío',
        code: 'FIELD_REQUIRED',
      );
    }
  }

  /// ✅ Validar que el ID existe y es válido
  static void validateEntityExists({
    required String? entityId,
    required String entityType,
  }) {
    if (entityId == null || entityId.isEmpty) {
      throw EntityNotFoundException(
        entityId: entityId ?? 'null',
        entityType: entityType,
      );
    }
  }

  /// ✅ Multi-validación para operación de compra de jugador
  static void validatePlayerPurchase({
    required int playerCost,
    required int availableFunds,
    required String playerId,
    required bool playerIsActive,
  }) {
    // 1. Entidad existente?
    validateEntityExists(entityId: playerId, entityType: 'Player');

    // 2. Entidad activa?
    validateEntityIsActive(
      entityId: playerId,
      entityType: 'Player',
      isActive: playerIsActive,
    );

    // 3. Fondos suficientes?
    validateHasSufficientFunds(
      availableFunds: availableFunds,
      requiredAmount: playerCost,
      operationName: 'Player Purchase',
    );
  }
}
