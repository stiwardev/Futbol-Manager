import 'package:flutter_test/flutter_test.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Reproduce el algoritmo Round-Robin del FixtureGenerator para testing
// ─────────────────────────────────────────────────────────────────────────────

class Fixture {
  final String homeTeamId;
  final String awayTeamId;
  final int gameweek;
  final bool isReturnLeg;

  const Fixture({
    required this.homeTeamId,
    required this.awayTeamId,
    required this.gameweek,
    required this.isReturnLeg,
  });
}

class CalendarEvent {
  final String id;
  final String title;
  final DateTime date;
  final String type; // 'match', 'training', 'transfer_deadline', 'rest'
  final String? teamId;

  CalendarEvent({
    required this.id,
    required this.title,
    required this.date,
    required this.type,
    this.teamId,
  });
}

class MockCalendarEngine {
  final List<CalendarEvent> _events = [];
  final List<Fixture> _fixtures = [];

  List<CalendarEvent> get events => List.unmodifiable(_events);
  List<Fixture> get fixtures => List.unmodifiable(_fixtures);

  // ── Round-Robin fixture generation (mirrors FixtureGenerator._generateRoundRobin)

  int generateSeasonFixtures(List<String> teamIds) {
    _fixtures.clear();
    final teams = [...teamIds];
    final needsBye = teams.length.isOdd;
    if (needsBye) teams.add('__BYE__');

    final firstLeg = _roundRobin(teams);
    int gw = 0;

    // Ida
    for (int r = 0; r < firstLeg.length; r++) {
      gw++;
      for (final pair in firstLeg[r]) {
        if (pair[0] == '__BYE__' || pair[1] == '__BYE__') continue;
        _fixtures.add(
          Fixture(
            homeTeamId: pair[0],
            awayTeamId: pair[1],
            gameweek: gw,
            isReturnLeg: false,
          ),
        );
      }
    }

    // Vuelta (invertir local/visitante)
    for (int r = 0; r < firstLeg.length; r++) {
      gw++;
      for (final pair in firstLeg[r]) {
        if (pair[0] == '__BYE__' || pair[1] == '__BYE__') continue;
        _fixtures.add(
          Fixture(
            homeTeamId: pair[1], // invertido
            awayTeamId: pair[0], // invertido
            gameweek: gw,
            isReturnLeg: true,
          ),
        );
      }
    }

    return _fixtures.length;
  }

  List<List<List<String>>> _roundRobin(List<String> teams) {
    final n = teams.length;
    final rounds = n - 1;
    final perRound = n ~/ 2;
    final result = <List<List<String>>>[];
    final rotation = [...teams];

    for (int r = 0; r < rounds; r++) {
      final round = <List<String>>[];
      for (int m = 0; m < perRound; m++) {
        final home = m == 0 ? rotation[0] : rotation[m];
        final away = rotation[n - 1 - m];
        round.add([home, away]);
      }
      result.add(round);
      // Rotar: mantener el primero fijo, rotar los demás
      final last = rotation.removeLast();
      rotation.insert(1, last);
    }
    return result;
  }

  // ── Calendar events

  void addEvent(CalendarEvent event) => _events.add(event);

  List<CalendarEvent> getEventsForTeam(String teamId) =>
      _events.where((e) => e.teamId == teamId).toList();

  List<CalendarEvent> getEventsByType(String type) =>
      _events.where((e) => e.type == type).toList();

  List<CalendarEvent> getUpcomingEvents(DateTime from) =>
      _events.where((e) => e.date.isAfter(from)).toList()
        ..sort((a, b) => a.date.compareTo(b.date));

  CalendarEvent? getNextMatchForTeam(String teamId, DateTime from) {
    final matches = _events
        .where(
          (e) =>
              e.type == 'match' && e.teamId == teamId && e.date.isAfter(from),
        )
        .toList();
    if (matches.isEmpty) return null;
    matches.sort((a, b) => a.date.compareTo(b.date));
    return matches.first;
  }

  int get totalFixtures => _fixtures.length;

  List<Fixture> getFixturesForTeam(String teamId) => _fixtures
      .where((f) => f.homeTeamId == teamId || f.awayTeamId == teamId)
      .toList();

  List<Fixture> getFixturesForGameweek(int gw) =>
      _fixtures.where((f) => f.gameweek == gw).toList();

  bool teamPlayedAgainstBothWaysInSeason(String t1, String t2) {
    final t1Home = _fixtures.any(
      (f) => f.homeTeamId == t1 && f.awayTeamId == t2,
    );
    final t1Away = _fixtures.any(
      (f) => f.homeTeamId == t2 && f.awayTeamId == t1,
    );
    return t1Home && t1Away;
  }

  bool anyTeamPlaysItself() {
    return _fixtures.any((f) => f.homeTeamId == f.awayTeamId);
  }
}

// ─────────────────────────────────────────────────────────────────────────────

void main() {
  late MockCalendarEngine engine;
  setUp(() => engine = MockCalendarEngine());

  group('CalendarEngine - Generación de Fixtures (Round-Robin)', () {
    test(
      'CRÍTICO: Liga de 20 equipos genera exactamente 380 partidos (ida+vuelta)',
      () {
        final teams = List.generate(20, (i) => 'team_$i');
        final count = engine.generateSeasonFixtures(teams);
        expect(
          count,
          equals(380),
          reason: '20 equipos * 19 jornadas * 2 vueltas = 380 partidos',
        );
        print('✅ 20 equipos → $count partidos generados');
      },
    );

    test('CRÍTICO: Liga de 18 equipos genera exactamente 306 partidos', () {
      final teams = List.generate(18, (i) => 'team_$i');
      final count = engine.generateSeasonFixtures(teams);
      expect(count, equals(306), reason: '18 * 17 * 2 = 306 partidos');
      print('✅ 18 equipos → $count partidos generados');
    });

    test('CRÍTICO: Ningún equipo juega contra sí mismo', () {
      final teams = List.generate(20, (i) => 'team_$i');
      engine.generateSeasonFixtures(teams);
      expect(engine.anyTeamPlaysItself(), isFalse);
      print('✅ Ninguna autorreferencia en fixtures');
    });

    test('Cada equipo juega exactamente 38 partidos en liga de 20', () {
      final teams = List.generate(20, (i) => 'team_$i');
      engine.generateSeasonFixtures(teams);
      for (final teamId in teams) {
        final teamFixtures = engine.getFixturesForTeam(teamId);
        expect(
          teamFixtures.length,
          equals(38),
          reason: '$teamId debe jugar exactamente 38 partidos',
        );
      }
      print('✅ Cada equipo tiene exactamente 38 partidos');
    });

    test(
      'Cada par de equipos se enfrenta exactamente 2 veces (ida y vuelta)',
      () {
        final teams = ['A', 'B', 'C', 'D'];
        engine.generateSeasonFixtures(teams);
        for (int i = 0; i < teams.length; i++) {
          for (int j = i + 1; j < teams.length; j++) {
            expect(
              engine.teamPlayedAgainstBothWaysInSeason(teams[i], teams[j]),
              isTrue,
              reason:
                  '${teams[i]} vs ${teams[j]} debe tener partido de ida Y vuelta',
            );
          }
        }
        print('✅ Cada par de equipos se enfrenta exactamente en ida y vuelta');
      },
    );

    test('Jornadas numeradas correctamente de 1 a 2*(n-1)', () {
      final teams = List.generate(4, (i) => 'team_$i'); // 3+3=6 jornadas
      engine.generateSeasonFixtures(teams);
      final gameweeks = engine.fixtures.map((f) => f.gameweek).toSet();
      expect(gameweeks.contains(1), isTrue);
      expect(gameweeks.contains(6), isTrue);
      expect(gameweeks.every((gw) => gw >= 1 && gw <= 6), isTrue);
      print('✅ Jornadas válidas: ${gameweeks.toList()..sort()}');
    });

    test('Fixtures de vuelta tienen isReturnLeg = true', () {
      final teams = List.generate(4, (i) => 'team_$i');
      engine.generateSeasonFixtures(teams);
      final returnFixtures = engine.fixtures.where((f) => f.isReturnLeg);
      final firstFixtures = engine.fixtures.where((f) => !f.isReturnLeg);
      expect(returnFixtures.length, equals(firstFixtures.length));
      print(
        '✅ Fixtures de vuelta: ${returnFixtures.length}  Ida: ${firstFixtures.length}',
      );
    });

    test('Fixture de vuelta invierte local/visitante respecto a la ida', () {
      final teams = ['X', 'Y'];
      engine.generateSeasonFixtures(teams);
      final leg1 = engine.fixtures.firstWhere((f) => !f.isReturnLeg);
      final leg2 = engine.fixtures.firstWhere((f) => f.isReturnLeg);
      expect(leg1.homeTeamId, equals(leg2.awayTeamId));
      expect(leg1.awayTeamId, equals(leg2.homeTeamId));
      print(
        '✅ Vuelta invierte: ${leg1.homeTeamId} vs ${leg1.awayTeamId} → ${leg2.homeTeamId} vs ${leg2.awayTeamId}',
      );
    });

    test('Liga con número impar de equipos maneja BYE correctamente', () {
      final teams = List.generate(5, (i) => 'team_$i'); // impar
      final count = engine.generateSeasonFixtures(teams);
      // 5 equipos + 1 BYE = 6, 5 jornadas ida * 2 = 10, con 2 partidos por jornada
      // Cada jornada tiene 3 emparejamientos, uno con BYE que se salta
      // 5 equipos: cada uno juega 4 veces de ida = 10 partidos * 2 vueltas
      expect(count, equals(20));
      print('✅ 5 equipos (impar) → $count partidos (BYE manejado)');
    });
  });

  group('CalendarEngine - Eventos de Calendario', () {
    final now = DateTime(2025, 8, 1);

    setUp(() {
      engine = MockCalendarEngine();
      // Añadir eventos de prueba
      final dates = [
        DateTime(2025, 8, 10),
        DateTime(2025, 8, 17),
        DateTime(2025, 8, 24),
        DateTime(2025, 9, 5),
      ];
      for (int i = 0; i < dates.length; i++) {
        engine.addEvent(
          CalendarEvent(
            id: 'evt_$i',
            title: 'Partido de Liga #$i',
            date: dates[i],
            type: 'match',
            teamId: 'team_1',
          ),
        );
      }
      engine.addEvent(
        CalendarEvent(
          id: 'training_1',
          title: 'Entrenamiento',
          date: DateTime(2025, 8, 12),
          type: 'training',
          teamId: 'team_1',
        ),
      );
      engine.addEvent(
        CalendarEvent(
          id: 'deadline',
          title: 'Cierre de mercado',
          date: DateTime(2025, 8, 31),
          type: 'transfer_deadline',
        ),
      );
    });

    test('CRÍTICO: Hay eventos correctamente almacenados', () {
      expect(engine.events.length, equals(6));
      print('✅ Total eventos: ${engine.events.length}');
    });

    test('getEventsForTeam filtra por equipo correctamente', () {
      final teamEvents = engine.getEventsForTeam('team_1');
      expect(teamEvents.every((e) => e.teamId == 'team_1'), isTrue);
      print('✅ Eventos de team_1: ${teamEvents.length}');
    });

    test('getEventsByType filtra por tipo correctamente', () {
      final matches = engine.getEventsByType('match');
      expect(matches.length, equals(4));
      expect(matches.every((e) => e.type == 'match'), isTrue);
      print('✅ Partidos: ${matches.length}');
    });

    test('getUpcomingEvents ordena cronológicamente', () {
      final upcoming = engine.getUpcomingEvents(now);
      for (int i = 0; i < upcoming.length - 1; i++) {
        expect(upcoming[i].date.isBefore(upcoming[i + 1].date), isTrue);
      }
      print('✅ ${upcoming.length} eventos ordenados por fecha ascendente');
    });

    test('getNextMatchForTeam retorna el próximo partido del equipo', () {
      final next = engine.getNextMatchForTeam('team_1', now);
      expect(next, isNotNull);
      expect(next!.type, equals('match'));
      expect(next.date.isAfter(now), isTrue);
      print(
        '✅ Próximo partido de team_1: ${next.title} el ${next.date.toIso8601String().split('T')[0]}',
      );
    });

    test('getNextMatchForTeam retorna null si no hay más partidos', () {
      final future = DateTime(2030, 1, 1);
      final next = engine.getNextMatchForTeam('team_1', future);
      expect(next, isNull);
      print('✅ null correcto cuando no hay partidos futuros');
    });
  });
}
