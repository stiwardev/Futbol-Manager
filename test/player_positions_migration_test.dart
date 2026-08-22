import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/data/local/database.dart' as db;

void main() {
  late db.AppDatabase database;

  setUp(() {
    database = db.AppDatabase.test();
  });

  tearDown(() async {
    await database.close();
  });

  Future<void> insertPlayer(String id, String position) {
    final now = DateTime.now();
    return database.into(database.players).insert(
          db.PlayersCompanion.insert(
            id: id,
            name: 'Jugador $id',
            teamId: 'team_1',
            age: 25,
            nationality: const Value('Spain'),
            position: position,
            positionDetail: const Value('Det'),
            rating: 70,
            potential: const Value(80),
            marketValue: 1000000,
            salary: 20000,
            isSynced: const Value(false),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<List<db.Player>> allPlayers() =>
      (database.select(database.players)).get();

  test('convierte códigos FIFA a posiciones generales en español', () async {
    await insertPlayer('p1', 'GK');
    await insertPlayer('p2', 'CB');
    await insertPlayer('p3', 'CDM');
    await insertPlayer('p4', 'ST');

    await DataManager.normalizePlayerPositionsOn(database);

    final byId = {for (final p in await allPlayers()) p.id: p};
    expect(byId['p1']!.position, 'portero');
    expect(byId['p2']!.position, 'defensa');
    expect(byId['p3']!.position, 'medio');
    expect(byId['p4']!.position, 'delantero');
  });

  test('no toca posiciones ya canónicas ni valores desconocidos', () async {
    await insertPlayer('ok1', 'portero');
    await insertPlayer('ok2', 'defensa');
    await insertPlayer('raro', 'Xyz');

    await DataManager.normalizePlayerPositionsOn(database);

    final byId = {for (final p in await allPlayers()) p.id: p};
    expect(byId['ok1']!.position, 'portero');
    expect(byId['ok2']!.position, 'defensa');
    expect(byId['raro']!.position, 'Xyz');
  });

  test('es idempotente', () async {
    await insertPlayer('p1', 'GK');
    await insertPlayer('p2', 'CB');

    await DataManager.normalizePlayerPositionsOn(database);
    await DataManager.normalizePlayerPositionsOn(database);

    final byId = {for (final p in await allPlayers()) p.id: p};
    expect(byId['p1']!.position, 'portero');
    expect(byId['p2']!.position, 'defensa');
  });
}
