import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/utils/lineup_helper.dart';
import 'package:futbol_manager/data/local/database.dart' as db;

import 'helpers/test_data_builder.dart';

void main() {
  List<db.Player> buildSquad({
    int gk = 2,
    int def = 5,
    int mid = 5,
    int fwd = 4,
    bool injuredStriker = false,
  }) {
    final players = <db.Player>[];
    var i = 0;

    db.Player make(String position, int rating) => TestPlayerBuilder()
        .withId('p_${i++}')
        .withName('Player $i')
        .withPosition(position, 'Det')
        .withRating(rating)
        .buildDb();

    for (var k = 0; k < gk; k++) {
      players.add(make('portero', 70 + k));
    }
    for (var k = 0; k < def; k++) {
      players.add(make('defensa', 65 + k));
    }
    for (var k = 0; k < mid; k++) {
      players.add(make('medio', 60 + k));
    }
    for (var k = 0; k < fwd; k++) {
      final builder = TestPlayerBuilder()
        ..withId('p_${i++}')
        ..withName(k == 0 && injuredStriker ? 'Injured Striker' : 'Fwd $k')
        ..withPosition('delantero', 'DC')
        ..withRating(90);
      if (k == 0 && injuredStriker) builder.injured();
      players.add(builder.buildDb());
    }
    return players;
  }

  group('📋 LineupHelper.pickStartingEleven', () {
    test('auto-selección respeta la formación 4-3-3', () {
      final squad = buildSquad();
      final xi = LineupHelper.pickStartingEleven(squad, formation: '4-3-3');

      expect(xi.length, 11);
      expect(xi.where((p) => p.position == 'portero').length, 1);
      expect(xi.where((p) => p.position == 'defensa').length, 4);
      expect(xi.where((p) => p.position == 'medio').length, 3);
      expect(xi.where((p) => p.position == 'delantero').length, 3);
    });

    test('elige el mejor portero disponible', () {
      // Porteros rating 70 y 71 → debe entrar el 71.
      final squad = buildSquad(gk: 2);
      final xi = LineupHelper.pickStartingEleven(squad, formation: '4-3-3');
      final keeperRatings = xi
          .where((p) => p.position == 'portero')
          .map((p) => p.rating)
          .toList();
      expect(keeperRatings, [71]);
    });

    test('completa líneas faltantes hasta llegar a 11', () {
      final squad = buildSquad(def: 0);
      final xi = LineupHelper.pickStartingEleven(squad, formation: '4-3-3');
      expect(xi.length, 11);
    });

    test('respeta la alineación preferida del usuario', () {
      final squad = buildSquad();
      final preferred = squad.take(11).map((p) => p.id).toSet();

      final xi = LineupHelper.pickStartingEleven(
        squad,
        formation: '4-3-3',
        preferredIds: preferred,
      );

      expect(xi.length, 11);
      expect(xi.every((p) => preferred.contains(p.id)), isTrue);
    });

    test('completa un XI parcial del usuario hasta 11', () {
      final squad = buildSquad();
      final partial = squad.take(6).map((p) => p.id).toSet();

      final xi = LineupHelper.pickStartingEleven(
        squad,
        formation: '4-3-3',
        preferredIds: partial,
      );

      expect(xi.length, 11);
      expect(
        xi.where((p) => partial.contains(p.id)).length,
        6,
        reason: 'los 6 elegidos del usuario deben mantenerse',
      );
    });

    test('excluye lesionados del XI', () {
      final squad = buildSquad(injuredStriker: true);
      final xi = LineupHelper.pickStartingEleven(squad, formation: '4-3-3');

      expect(
        xi.any((p) => p.name == 'Injured Striker'),
        isFalse,
        reason: 'el lesionado no puede estar en el XI',
      );
    });

    test('formación inválida cae a un XI de 11 válido', () {
      final squad = buildSquad();
      final xi = LineupHelper.pickStartingEleven(squad, formation: 'loco');
      expect(xi.length, 11);
    });

    test('plantilla más corta que 11 devuelve todos los sanos', () {
      final squad = buildSquad(gk: 1, def: 2, mid: 2, fwd: 1);
      final xi = LineupHelper.pickStartingEleven(squad, formation: '4-3-3');
      expect(xi.length, 6);
    });
  });
}
