import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/models/player_model.dart';

/// GEN-28-FIX: sustituye los tests falsos anteriores (expect(true, isTrue))
/// por tests reales contra una BD Drift en memoria (DataManager.test()).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PlayerRepository (BD en memoria)', () {
    late DataManager dm;

    setUp(() async {
      dm = DataManager.test();
      await dm.initialize();
    });

    test('crea un jugador y lo recupera por id', () async {
      final id = await dm.playerRepository.createPlayerFast(
        teamId: 'test_team',
        name: 'Test Player',
        nationality: 'Spain',
        position: PlayerPosition.medio.name,
        positionDetail: 'CM',
        salary: 50000,
        rating: 70,
        age: 25,
        marketValue: 1000000,
        potential: 80,
      );

      expect(id, isNotEmpty);
      final player = await dm.playerRepository.getPlayer(id);
      expect(player, isNotNull);
      expect(player!.name, 'Test Player');
      expect(player.rating, 70);
      expect(player.salary, 50000);
    });

    test('actualiza el rating y persiste el cambio', () async {
      final id = await dm.playerRepository.createPlayerFast(
        teamId: 'test_team',
        name: 'Updater',
        nationality: 'Germany',
        position: PlayerPosition.delantero.name,
        positionDetail: 'ST',
        salary: 60000,
        rating: 72,
        age: 24,
        marketValue: 1500000,
        potential: 85,
      );

      await dm.playerRepository.updatePlayer(id, rating: 78);
      final updated = await dm.playerRepository.getPlayer(id);
      expect(updated!.rating, 78);
    });

    test('getAllPlayers devuelve los jugadores creados', () async {
      await dm.playerRepository.createPlayerFast(
        teamId: 'test_team',
        name: 'A',
        nationality: 'Spain',
        position: PlayerPosition.portero.name,
        positionDetail: 'GK',
        salary: 40000,
        rating: 68,
        age: 26,
        marketValue: 800000,
        potential: 75,
      );
      await dm.playerRepository.createPlayerFast(
        teamId: 'test_team',
        name: 'B',
        nationality: 'England',
        position: PlayerPosition.defensa.name,
        positionDetail: 'CB',
        salary: 45000,
        rating: 69,
        age: 27,
        marketValue: 900000,
        potential: 76,
      );

      final all = await dm.playerRepository.getAllPlayers(limit: 1000);
      expect(all.length, 2);
    });
  });
}
