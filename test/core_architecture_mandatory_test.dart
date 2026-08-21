import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/domain/entities/player_entity.dart';
import 'package:futbol_manager/core/domain/entities/match_entity.dart';
import 'package:futbol_manager/core/domain/exceptions/game_business_exceptions.dart';
import 'package:futbol_manager/core/domain/validators/business_validator.dart';

/// ✅ 4 TESTS OBLIGATORIOS DE ARQUITECTURA
///
/// Estos tests DEBEN pasar para confirmar que:
/// 1. Las validaciones funcionan correctamente
/// 2. Las excepciones son específicas y manejables
/// 3. La arquitectura está implementada correctamente
/// 4. Los datos son consistentes

void main() {
  group('🧪 Arquitectura - 4 Tests Obligatorios', () {
    // ╔════════════════════════════════════════════════════════════════════════╗
    // ║ 🥇 TEST 1: DINERO - Compra sin fondos                                 ║
    // ╚════════════════════════════════════════════════════════════════════════╝

    test(
      '💰 TEST 1: validateHasSufficientFunds - Debe lanzar InsufficientFundsException',
      () {
        // ARRANGE
        const availableFunds = 50; // Solo 50M
        const requiredAmount = 100; // Quiero 100M

        // ACT & ASSERT
        expect(
          () => BusinessValidator.validateHasSufficientFunds(
            availableFunds: availableFunds,
            requiredAmount: requiredAmount,
          ),
          throwsA(isA<InsufficientFundsException>()),
        );
      },
    );

    test(
      '💰 TEST 1a: InsufficientFundsException - Contiene detalles correctos',
      () {
        // ARRANGE
        const available = 50;
        const required = 100;

        // ACT & ASSERT
        expect(
          () => throw InsufficientFundsException(
            required: required,
            available: available,
          ),
          throwsA(
            isA<InsufficientFundsException>()
                .having((e) => e.available, 'available', available)
                .having((e) => e.required, 'required', required)
                .having((e) => e.code, 'code', 'INSUFFICIENT_FUNDS'),
          ),
        );
      },
    );

    // ╔════════════════════════════════════════════════════════════════════════╗
    // ║ 🥈 TEST 2: MATCH - Jugar match 2 veces (ya completado)                ║
    // ╚════════════════════════════════════════════════════════════════════════╝

    test(
      '⚽ TEST 2: validateCanEditMatch - Match completado NO se puede editar',
      () {
        // ARRANGE
        final completedMatch = MatchEntity(
          id: 'match_001',
          homeTeamId: 'team_1',
          awayTeamId: 'team_2',
          status: 'completed', // ✅ Marked as completed
          scheduledDate: DateTime.now().subtract(const Duration(days: 1)),
          finishDate: DateTime.now(), // ✅ Has finish date
          homeScore: 2,
          awayScore: 1,
          version: 1,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          isActive: true,
        );

        // ACT & ASSERT
        expect(
          () => BusinessValidator.validateCanEditMatch(completedMatch),
          throwsA(isA<OperationAlreadyCompletedException>()),
        );
      },
    );

    test(
      '⚽ TEST 2a: MatchEntity.canBeEdited - Property funciona correctamente',
      () {
        // ARRANGE
        final completedMatch = MatchEntity(
          id: 'match_001',
          homeTeamId: 'team_1',
          awayTeamId: 'team_2',
          status: 'completed',
          finishDate: DateTime.now(),
          version: 1,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          isActive: true,
        );

        final pendingMatch = MatchEntity(
          id: 'match_002',
          homeTeamId: 'team_1',
          awayTeamId: 'team_2',
          status: 'scheduled',
          scheduledDate: DateTime.now().add(const Duration(days: 1)),
          version: 1,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          isActive: true,
        );

        // ACT & ASSERT
        expect(
          completedMatch.canBeEdited,
          false,
          reason: 'Completed match cannot be edited',
        );
        expect(
          pendingMatch.canBeEdited,
          true,
          reason: 'Pending match can be edited',
        );
      },
    );

    // ╔════════════════════════════════════════════════════════════════════════╗
    // ║ 🥉 TEST 3: SYNC - Conflicto de versión                                ║
    // ╚════════════════════════════════════════════════════════════════════════╝

    test(
      '🔄 TEST 3: validateVersionCompatibility - Detecta conflicto de sync',
      () {
        // ARRANGE
        const localVersion = 2;
        const remoteVersion = 5; // Remote más nuevo
        const entityId = 'player_001';

        // ACT & ASSERT
        expect(
          () => BusinessValidator.validateVersionCompatibility(
            localVersion: localVersion,
            remoteVersion: remoteVersion,
            entityId: entityId,
          ),
          throwsA(isA<SyncConflictException>()),
        );
      },
    );

    test(
      '🔄 TEST 3a: SyncConflictException - Contiene versiones correctas',
      () {
        // ARRANGE
        const localV = 2;
        const remoteV = 5;
        const entityId = 'player_001';

        // ACT & ASSERT
        expect(
          () => throw SyncConflictException(
            localVersion: localV,
            remoteVersion: remoteV,
            entityId: entityId,
          ),
          throwsA(
            isA<SyncConflictException>()
                .having((e) => e.localVersion, 'localVersion', localV)
                .having((e) => e.remoteVersion, 'remoteVersion', remoteV)
                .having((e) => e.code, 'code', 'SYNC_CONFLICT'),
          ),
        );
      },
    );

    // ╔════════════════════════════════════════════════════════════════════════╗
    // ║ 🧹 TEST 4: DELETE - Soft delete (isActive = false)                    ║
    // ╚════════════════════════════════════════════════════════════════════════╝

    test('🧹 TEST 4: PlayerEntity.markDeleted() - Soft delete funciona', () {
      // ARRANGE
      final player = PlayerEntity(
        id: 'player_001',
        name: 'Mbappé',
        imagePath: '/path/to/image',
        nationality: '🇫🇷',
        position: 'ST',
        positionDetail: 'Center Forward',
        teamId: 'team_1',
        salary: 100,
        rating: 95,
        age: 25,
        marketValue: 150,
        currentForm: 8.5,
        isHot: true,
        isFavourite: false,
        isYoungPlayer: false,
        isInjured: false,
        isSynced: true,
        isGrayscale: false,
        version: 1,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        isActive: true, // ✅ Inicialmente activo
      );

      // ACT
      final deletedPlayer = player.markDeleted();

      // ASSERT
      expect(
        deletedPlayer.isActive,
        false,
        reason: 'markDeleted() debe poner isActive = false',
      );
      expect(
        deletedPlayer.deletedAt,
        isNotNull,
        reason: 'markDeleted() debe establecer deletedAt',
      );
      expect(
        deletedPlayer.version,
        greaterThan(player.version),
        reason: 'markDeleted() debe incrementar version',
      );
      expect(
        player.isActive,
        true,
        reason: 'Original player debe permanecer sin cambios (immutable)',
      );
    });

    test(
      '🧹 TEST 4a: MatchEntity.markDeleted() - Match se marca como borrado',
      () {
        // ARRANGE
        final match = MatchEntity(
          id: 'match_001',
          homeTeamId: 'team_1',
          awayTeamId: 'team_2',
          version: 1,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          isActive: true,
        );

        // ACT
        final deletedMatch = match.markDeleted();

        // ASSERT
        expect(deletedMatch.isActive, false);
        expect(deletedMatch.deletedAt, isNotNull);
        expect(deletedMatch.version, 2);
      },
    );

    // ╔════════════════════════════════════════════════════════════════════════╗
    // ║ 📊 TESTS ADICIONALES - Validaciones preventivas                       ║
    // ╚════════════════════════════════════════════════════════════════════════╝

    test('✅ Validar fondos negativos lanza excepción', () {
      expect(
        () => BusinessValidator.validateFundsChange(
          currentFunds: 100,
          newFunds: -50,
        ),
        throwsA(isA<BusinessRuleViolation>()),
      );
    });

    test('✅ validateFundsChange - Fondos válidos no lanzan excepción', () {
      // No debe lanzar
      BusinessValidator.validateFundsChange(currentFunds: 100, newFunds: 50);
      BusinessValidator.validateFundsChange(currentFunds: 50, newFunds: 100);
      BusinessValidator.validateFundsChange(currentFunds: 0, newFunds: 0);
    });

    test('✅ validateRange - Rango válido', () {
      // No debe lanzar
      BusinessValidator.validateRange(
        value: 50,
        min: 0,
        max: 100,
        fieldName: 'Energy',
      );
    });

    test('✅ validateRange - Fuera de rango lanza excepción', () {
      expect(
        () => BusinessValidator.validateRange(
          value: 150,
          min: 0,
          max: 100,
          fieldName: 'Energy',
        ),
        throwsA(isA<BusinessRuleViolation>()),
      );
    });

    test('✅ validateEntityExists - Entidad válida', () {
      // No debe lanzar
      BusinessValidator.validateEntityExists(
        entityId: 'player_001',
        entityType: 'Player',
      );
    });

    test('✅ validateEntityExists - Entidad null lanza excepción', () {
      expect(
        () => BusinessValidator.validateEntityExists(
          entityId: null,
          entityType: 'Player',
        ),
        throwsA(isA<EntityNotFoundException>()),
      );
    });
  });
}
