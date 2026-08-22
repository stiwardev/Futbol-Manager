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

  Future<void> insertProfile(String id, String userId, {bool synced = true}) {
    final now = DateTime.now();
    return database.into(database.userProfiles).insert(
          db.UserProfilesCompanion.insert(
            id: id,
            userId: userId,
            selectedTeamId: 'bayern',
            isSynced: Value(synced),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  test('migra filas del guest al uid y resetea is_synced', () async {
    await insertProfile('p1', 'guest_abc');
    await insertProfile('p2', 'guest_abc');
    await insertProfile('otra', 'guest_otro');

    final migrated = await DataManager.migrateUserData(
      database,
      'guest_abc',
      'uid_firebase',
    );

    expect(migrated, 2);

    final rows = await (database.select(database.userProfiles)).get();
    final byId = {for (final r in rows) r.id: r};

    expect(byId['p1']!.userId, 'uid_firebase');
    expect(byId['p2']!.userId, 'uid_firebase');
    expect(byId['p1']!.isSynced, false);
    expect(byId['otra']!.userId, 'guest_otro',
        reason: 'no debe tocar filas de otros usuarios');
  });

  test('devuelve 0 cuando no hay filas del usuario viejo', () async {
    await insertProfile('p1', 'guest_x');

    final migrated = await DataManager.migrateUserData(
      database,
      'guest_inexistente',
      'uid_firebase',
    );

    expect(migrated, 0);
    final rows = await (database.select(database.userProfiles)).get();
    expect(rows.single.userId, 'guest_x');
  });

  test('es idempotente: re-ejecutar no duplica ni rompe', () async {
    await insertProfile('p1', 'guest_abc');

    await DataManager.migrateUserData(database, 'guest_abc', 'uid_firebase');
    final second = await DataManager.migrateUserData(
      database,
      'guest_abc',
      'uid_firebase',
    );

    expect(second, 0);
    final rows = await (database.select(database.userProfiles)).get();
    expect(rows.length, 1);
    expect(rows.single.userId, 'uid_firebase');
  });
}
