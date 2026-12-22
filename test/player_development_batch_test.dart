import 'package:futbol_manager/data/repositories/player_repository.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:futbol_manager/core/engine/player_development_engine.dart';
import 'package:futbol_manager/core/services/player_rating_changes_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DataManager dm;

  setUp(() async {
    dm = DataManager.test();
    await dm.initialize();
  });
  tearDown(() => dm.dispose());

  Future<void> seed(int count) async {
    final now = DateTime(2025, 8, 15);
    await dm.database.batch((b) {
      for (var i = 0; i < count; i++) {
        b.insert(
          dm.database.players,
          db.PlayersCompanion.insert(
            id: 'p$i',
            name: 'Jugador $i',
            teamId: 'club${i % 20}',
            position: 'medio',
            age: i.isEven || i == 1 ? 21 : 33,
            rating: 60 + i % 25,
            marketValue: 5000000,
            salary: 25000,
            createdAt: now,
            updatedAt: now,
            userId: Value(i == 1 ? 'otra_carrera' : 'test_user'),
            isActive: Value(i != 2),
            transferStatus: Value(i == 3 ? 'retired' : null),
            isSynced: const Value(true),
            morale: const Value(85),
            speed: const Value(65),
            technique: const Value(70),
            physical: const Value(72),
          ),
        );
      }
    });
  }

  test(
    'Varias páginas con cambios de media, sin saltos ni duplicados',
    () async {
      await seed(456);
      final seen = <String>{};
      // DataManager.test omite la identidad en su repositorio de jugadores.
      // Inyectarla aquí para probar el mismo filtro que utiliza Android.
      final repo = PlayerRepository(
        database: dm.database,
        firebaseService: dm.firebaseService,
      );
      final processed = await repo.applyPlayerDevelopment((p) {
        expect(seen.add(p.id), isTrue);
        return db.PlayersCompanion(rating: Value(100 - p.rating));
      });
      expect(processed, 453);
      final rows = await dm.database.select(dm.database.players).get();
      expect(rows, hasLength(456));
      for (final row in rows) {
        final i = int.parse(row.id.substring(1));
        final changed = i == 0 || i > 3;
        final original = 60 + i % 25;
        expect(row.rating, changed ? 100 - original : original);
        expect(row.version, changed ? 2 : 1);
        expect(row.isSynced, !changed);
        expect(row.morale, 85);
      }
    },
  );

  test('El declive solo guarda veteranos que cambian', () async {
    await seed(221);
    final engine = PlayerDevelopmentEngine(
      dataManager: dm,
      ratingChangesService: PlayerRatingChangesService(),
      seed: 31,
    );
    await engine.processAgingDecline();
    final rows = await dm.database.select(dm.database.players).get();
    var updates = 0;
    for (final p in rows) {
      final i = int.parse(p.id.substring(1));
      final changed =
          p.speed != 65 ||
          p.technique != 70 ||
          p.physical != 72 ||
          p.rating != 60 + i % 25;
      expect(p.version, changed ? 2 : 1);
      if (changed) {
        expect(i, greaterThan(3));
        expect(p.age, 33);
        updates++;
      }
    }
    expect(updates, inInclusiveRange(1, 107));
  });

  test('Desarrollo y lesión simultáneos mantienen los dos cambios', () async {
    await seed(5);
    final repo = dm.playerRepository;
    await Future.wait([
      repo.updatePlayer('p0', isInjured: true, injuryWeeksRemaining: 3),
      repo.applyPlayerDevelopment(
        (_) => const db.PlayersCompanion(speed: Value(82)),
      ),
    ]);
    final p = (await repo.getPlayer('p0'))!;
    expect(p.isInjured, isTrue);
    expect(p.injuryWeeksRemaining, 3);
    expect(p.speed, 82);
    expect(p.version, 3);
    await expectLater(repo.updatePlayer('p2', speed: 99), throwsA(anything));
  });

  test('Un error de escritura revierte la página completa', () async {
    await seed(12);
    await dm.database.customStatement(
      "CREATE TRIGGER fail_dev BEFORE UPDATE ON players WHEN OLD.id='p8' "
      "BEGIN SELECT RAISE(ABORT, 'fallo de prueba'); END",
    );
    await expectLater(
      dm.playerRepository.applyPlayerDevelopment(
        (_) => const db.PlayersCompanion(speed: Value(98)),
      ),
      throwsA(anything),
    );
    final rows = await dm.database.select(dm.database.players).get();
    expect(rows.every((p) => p.speed == 65 && p.version == 1), isTrue);
  });
}
