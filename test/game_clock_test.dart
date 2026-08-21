import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/services/game_clock.dart';

void main() {
  group('GameClock', () {
    test('seasonStartYear parsea formatos YYYY/YYYY y YYYY/YY', () {
      expect(GameClock.seasonStartYear('2024/2025'), 2024);
      expect(GameClock.seasonStartYear('2024/25'), 2024);
      expect(GameClock.seasonStartYear(null), GameClock.defaultSeasonStartYear);
      expect(GameClock.seasonStartYear(''), GameClock.defaultSeasonStartYear);
      expect(GameClock.seasonStartYear('basura'), GameClock.defaultSeasonStartYear);
    });

    test('la temporada empieza el 15 de agosto del año inicial', () {
      final d = GameClock.seasonStart('2024/2025');
      expect(d.year, 2024);
      expect(d.month, DateTime.august);
      expect(d.day, 15);
    });

    test('GW1 = inicio de temporada', () {
      final d = GameClock.now(currentSeason: '2024/2025', currentGameweek: 1);
      expect(d, DateTime(2024, 8, 15));
    });

    test('cada jornada avanza exactamente 7 días', () {
      final gw1 = GameClock.now(currentSeason: '2024/2025', currentGameweek: 1);
      final gw2 = GameClock.now(currentSeason: '2024/2025', currentGameweek: 2);
      final gw38 = GameClock.now(currentSeason: '2024/2025', currentGameweek: 38);
      expect(gw2.difference(gw1).inDays, 7);
      expect(gw38.difference(gw1).inDays, 37 * 7);
    });

    test('jornadas negativas o cero se acotan a GW1', () {
      expect(
        GameClock.now(currentSeason: '2025/2026', currentGameweek: -3),
        DateTime(2025, 8, 15),
      );
    });

    test('isoDate formatea yyyy-MM-dd', () {
      expect(
        GameClock.isoDate(currentSeason: '2024/2025', currentGameweek: 1),
        '2024-08-15',
      );
      // GW10 → +63 días → 17 de octubre de 2024
      expect(
        GameClock.isoDate(currentSeason: '2024/2025', currentGameweek: 10),
        '2024-10-17',
      );
    });

    test('gameweekForDate es inverso de now', () {
      for (final gw in [1, 2, 10, 20, 38]) {
        final d = GameClock.now(currentSeason: '2027/2028', currentGameweek: gw);
        expect(GameClock.gameweekForDate('2027/2028', d), gw);
      }
      // Fechas previas al inicio caen en GW1
      expect(
        GameClock.gameweekForDate('2024/2025', DateTime(2024, 8, 1)),
        1,
      );
    });

    test('año de inicio distinto desplaza el calendario completo', () {
      final a = GameClock.now(currentSeason: '2024/2025', currentGameweek: 5);
      final b = GameClock.now(currentSeason: '2030/2031', currentGameweek: 5);
      expect(b.year - a.year, 6);
    });
  });
}
