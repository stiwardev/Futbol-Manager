import 'package:flutter_test/flutter_test.dart';

import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:futbol_manager/data/sync/sync_mappers.dart';

void main() {
  final now = DateTime(2026, 8, 21, 12);

  group('🔄 SyncMappers - round trip fila → mapa → fila', () {
    test('tactic con alineación embebida sobrevive el viaje', () {
      final tactic = db.Tactic(
        id: 't1',
        userId: 'user_a',
        name: 'Pressing 4-3-3',
        formation: '4-3-3',
        mentalidad: 'ofensiva',
        presion: 0.8,
        ritmo: 0.7,
        amplitud: 0.6,
        isActive: true,
        isSynced: false,
        captainId: 'cap_1',
        setPieceTakers: 'p1,p2,p3',
        createdAt: now,
        updatedAt: now,
      );
      final positions = List.generate(
        11,
        (i) => db.PlayerPosition(
          id: 'pos_$i',
          tacticId: 't1',
          playerId: 'player_$i',
          positionX: i.toDouble(),
          positionY: i / 2,
          playerNumber: i + 1,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final map = SyncMappers.tacticToMap(tactic, positions);
      final restored = SyncMappers.tacticFromMap(map, 'fallback_user');

      expect(restored.id.value, 't1');
      expect(restored.userId.value, 'user_a');
      expect(restored.name.value, 'Pressing 4-3-3');
      expect(restored.formation.value, '4-3-3');
      expect(restored.mentalidad.value, 'ofensiva');
      expect(restored.presion.value, 0.8);
      expect(restored.isActive.value, true);
      expect(restored.captainId.value, 'cap_1');
      expect(restored.setPieceTakers.value, 'p1,p2,p3');
      // SYNC-15: al subir al cloud la marca debe quedar limpia.
      expect(restored.isSynced.value, true);

      final restoredPositions = SyncMappers.positionsFromMap(map);
      expect(restoredPositions.length, 11);
      expect(restoredPositions[5].playerId.value, 'player_5');
      expect(restoredPositions[3].positionX.value, 3.0);
      expect(restoredPositions[2].playerNumber.value, 3);
    });

    test('facility sobrevive el viaje con nulos', () {
      final facility = db.Facility(
        id: 'f1',
        userId: 'user_a',
        facilityType: 'academy',
        name: 'La Masia',
        level: 3,
        status: 'upgrading',
        capacity: null,
        efficiency: 72.5,
        upgradeCostMillions: 12,
        upgradeTimeRemaining: 4,
        nextLevelBenefit: '+15% desarrollo',
        progressPct: 40,
        progressLabel: 'En obras',
        isSynced: false,
        createdAt: now,
        updatedAt: now,
      );

      final map = SyncMappers.facilityToMap(facility);
      final restored = SyncMappers.facilityFromMap(map, 'fallback_user');

      expect(restored.id.value, 'f1');
      expect(restored.facilityType.value, 'academy');
      expect(restored.level.value, 3);
      expect(restored.status.value, 'upgrading');
      expect(restored.capacity.present, isFalse);
      expect(restored.efficiency.value, 72.5);
      expect(restored.upgradeCostMillions.value, 12);
      expect(restored.progressLabel.value, 'En obras');
      expect(restored.isSynced.value, true);
    });

    test('objective sobrevive el viaje con deadline', () {
      final deadline = now.add(const Duration(days: 90));
      final objective = db.Objective(
        id: 'o1',
        userId: 'user_a',
        objectiveType: 'league_position',
        title: 'Top 4',
        description: 'Clasificar a Europa',
        season: '2026/2027',
        status: 'active',
        targetValue: 4,
        currentValue: 8,
        reward: '20M',
        deadline: deadline,
        priority: 1,
        progressPct: 50.0,
        rewardClaimed: false,
        isSynced: false,
        createdAt: now,
        updatedAt: now,
      );

      final map = SyncMappers.objectiveToMap(objective);
      final restored = SyncMappers.objectiveFromMap(map, 'fallback_user');

      expect(restored.id.value, 'o1');
      expect(restored.title.value, 'Top 4');
      expect(restored.targetValue.value, 4);
      expect(restored.currentValue.value, 8);
      expect(restored.deadline.value, deadline);
      expect(restored.progressPct.value, 50.0);
      expect(restored.rewardClaimed.value, false);
    });

    test('transaction sobrevive el viaje', () {
      final tx = db.Transaction(
        id: 'tx1',
        userId: 'user_a',
        type: 'income',
        category: 'transfer',
        amount: 25.5,
        description: 'Venta jugador X',
        transactionDate: now,
        relatedEntityId: 'player_x',
        isSynced: false,
        createdAt: now,
      );

      final map = SyncMappers.transactionToMap(tx);
      final restored = SyncMappers.transactionFromMap(map, 'fallback_user');

      expect(restored.id.value, 'tx1');
      expect(restored.type.value, 'income');
      expect(restored.category.value, 'transfer');
      expect(restored.amount.value, 25.5);
      expect(restored.transactionDate.value, now);
      expect(restored.relatedEntityId.value, 'player_x');
    });

    test('mapas del cloud incompletos usan defaults sin crash', () {
      final restored = SyncMappers.facilityFromMap({'id': 'f9'}, 'u');
      expect(restored.name.value, 'Instalación');
      expect(restored.level.value, 1);

      final tactic = SyncMappers.tacticFromMap({'id': 't9'}, 'u');
      expect(tactic.formation.value, '4-3-3');
      expect(SyncMappers.positionsFromMap({}), isEmpty);
    });

    test('acepta tanto ISO strings como DateTime ya normalizados', () {
      final map = {
        'id': 't2',
        'createdAt': now.toIso8601String(),
        'updatedAt': now,
      };
      final restored = SyncMappers.tacticFromMap(map, 'u');
      expect(restored.createdAt.value, now);
      expect(restored.updatedAt.value, now);
    });
  });
}
