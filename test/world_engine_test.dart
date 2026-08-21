import 'dart:math';
import 'package:flutter_test/flutter_test.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Motor de mundo con eventos globales, noticias y simulación del mercado
// ─────────────────────────────────────────────────────────────────────────────

enum WorldEventType {
  playerInjury,
  playerRetirement,
  managerFired,
  recordTransfer,
  leagueTitle,
  internationalDuty,
  weatherEvent,
  economyChange,
}

class WorldEvent {
  final String id;
  final WorldEventType type;
  final String headline;
  final String description;
  final DateTime date;
  final Map<String, dynamic> effects;
  bool isRead;

  WorldEvent({
    required this.id,
    required this.type,
    required this.headline,
    required this.description,
    required this.date,
    this.effects = const {},
    this.isRead = false,
  });
}

class WorldNews {
  final String id;
  final String title;
  final String content;
  final DateTime publishedAt;
  final String source;

  const WorldNews({
    required this.id,
    required this.title,
    required this.content,
    required this.publishedAt,
    required this.source,
  });
}

class MockWorldEngine {
  final Random _random;
  final List<WorldEvent> _events = [];
  final List<WorldNews> _news = [];

  static const List<String> _injuryTemplates = [
    'sufre lesión de ligamento cruzado',
    'es baja por fractura de tibia',
    'tiene rotura muscular',
  ];

  static const List<String> _transferTemplates = [
    'cierra traspaso récord de la historia',
    'completa fichaje millonario',
    'bate el récord de transferencias',
  ];

  static const List<String> _players = [
    'Erling Haaland',
    'Kylian Mbappé',
    'Vinicius Jr',
    'Jude Bellingham',
    'Phil Foden',
    'Mohamed Salah',
    'Harry Kane',
    'Roberto Firmino',
  ];

  static const List<String> _clubs = [
    'FC Barcelona',
    'Real Madrid',
    'Manchester City',
    'Liverpool',
    'Paris Saint-Germain',
    'Bayern München',
    'Arsenal',
    'Chelsea',
  ];

  MockWorldEngine({int? seed})
    : _random = seed != null ? Random(seed) : Random();

  List<WorldEvent> get events => List.unmodifiable(_events);
  List<WorldNews> get news => List.unmodifiable(_news);
  List<WorldEvent> get unreadEvents => _events.where((e) => !e.isRead).toList();

  List<WorldEvent> generateGameweekEvents(int gameweek) {
    final generated = <WorldEvent>[];
    final now = DateTime(2025, 8, 1).add(Duration(days: (gameweek - 1) * 7));

    // Siempre 1 lesión por jornada
    final injuredPlayer = _players[_random.nextInt(_players.length)];
    final injuryTpl =
        _injuryTemplates[_random.nextInt(_injuryTemplates.length)];
    generated.add(
      WorldEvent(
        id: 'event_inj_$gameweek',
        type: WorldEventType.playerInjury,
        headline: '$injuredPlayer $injuryTpl',
        description: 'El jugador estará fuera varias semanas.',
        date: now,
        effects: {'playerAvailability': false, 'player': injuredPlayer},
      ),
    );

    // Traspaso aleatorio
    if (_random.nextBool()) {
      final player = _players[_random.nextInt(_players.length)];
      final club = _clubs[_random.nextInt(_clubs.length)];
      final fee = 50 + _random.nextInt(150);
      generated.add(
        WorldEvent(
          id: 'event_xfer_$gameweek',
          type: WorldEventType.recordTransfer,
          headline:
              '$player ${_transferTemplates[_random.nextInt(_transferTemplates.length)]}',
          description: '$player ficha por $club por ${fee}M€.',
          date: now,
          effects: {'transferFee': fee, 'player': player, 'club': club},
        ),
      );
    }

    _events.addAll(generated);
    return generated;
  }

  WorldNews generateLatestNews(int gameweek) {
    final now = DateTime(2025, 8, 1).add(Duration(days: (gameweek - 1) * 7));
    final club = _clubs[_random.nextInt(_clubs.length)];
    final n = WorldNews(
      id: 'news_$gameweek',
      title: '$club lidera la tabla en la jornada $gameweek',
      content: 'El equipo acumula una racha de victorias consecutivas.',
      publishedAt: now,
      source: 'Marca Global',
    );
    _news.add(n);
    return n;
  }

  void markEventAsRead(String eventId) {
    final idx = _events.indexWhere((e) => e.id == eventId);
    if (idx == -1) throw Exception('Evento no encontrado: $eventId');
    _events[idx].isRead = true;
  }

  List<WorldEvent> getEventsByType(WorldEventType type) =>
      _events.where((e) => e.type == type).toList();

  double getMarketInflation(int gameweek) => 1.0 + (gameweek * 0.01);

  int adjustPlayerValueForInflation(int baseValue, int gameweek) =>
      (baseValue * getMarketInflation(gameweek)).round();
}

// ─────────────────────────────────────────────────────────────────────────────

void main() {
  late MockWorldEngine engine;

  group('WorldEngine - Generación de Eventos Globales', () {
    setUp(() => engine = MockWorldEngine(seed: 42));

    test('CRÍTICO: Generar eventos de jornada produce al menos 1 evento', () {
      final events = engine.generateGameweekEvents(1);
      expect(events, isNotEmpty);
      print('✅ Eventos jornada 1: ${events.length}');
    });

    test('CRÍTICO: Siempre hay al menos 1 lesión por jornada', () {
      engine.generateGameweekEvents(1);
      final injuries = engine.getEventsByType(WorldEventType.playerInjury);
      expect(injuries, isNotEmpty);
      print('✅ Lesiones generadas: ${injuries.length}');
    });

    test('Todos los eventos tienen ID, headline y descripción no vacíos', () {
      engine.generateGameweekEvents(1);
      engine.generateGameweekEvents(2);
      for (final e in engine.events) {
        expect(e.id, isNotEmpty);
        expect(e.headline, isNotEmpty);
        expect(e.description, isNotEmpty);
      }
      print('✅ Todos los eventos tienen campos completos');
    });

    test('Eventos tienen fecha correcta para la jornada', () {
      engine.generateGameweekEvents(5);
      final gw5Events = engine.events.where((e) => e.id.contains('_5'));
      final expected = DateTime(2025, 8, 1).add(const Duration(days: 28));
      for (final e in gw5Events) {
        expect(e.date.day, equals(expected.day));
      }
      print('✅ Eventos jornada 5 con fecha correcta');
    });

    test('IDs de eventos son únicos', () {
      for (int gw = 1; gw <= 5; gw++) {
        engine.generateGameweekEvents(gw);
      }
      final ids = engine.events.map((e) => e.id).toSet();
      expect(ids.length, equals(engine.events.length));
      print('✅ IDs únicos: ${ids.length}');
    });

    test('Eventos de traspaso tienen precio en effects', () {
      for (int i = 0; i < 10; i++) {
        engine.generateGameweekEvents(i + 1);
      }
      final transfers = engine.getEventsByType(WorldEventType.recordTransfer);
      if (transfers.isNotEmpty) {
        for (final t in transfers) {
          expect(t.effects.containsKey('transferFee'), isTrue);
          expect((t.effects['transferFee'] as int), greaterThan(0));
        }
        print('✅ ${transfers.length} traspasos con precio asignado');
      } else {
        print('⚠️ No se generaron traspasos (aleatorio) — OK');
      }
    });
  });

  group('WorldEngine - Noticias', () {
    setUp(() => engine = MockWorldEngine(seed: 7));

    test('CRÍTICO: Generar noticia produce objeto válido', () {
      final n = engine.generateLatestNews(1);
      expect(n.title, isNotEmpty);
      expect(n.content, isNotEmpty);
      expect(n.source, isNotEmpty);
      print('✅ Noticia: ${n.title}');
    });

    test('Múltiples noticias se acumulan correctamente', () {
      for (int gw = 1; gw <= 5; gw++) {
        engine.generateLatestNews(gw);
      }
      expect(engine.news.length, equals(5));
      print('✅ Total noticias: ${engine.news.length}');
    });

    test('Noticias tienen orden cronológico ascendente', () {
      for (int gw = 1; gw <= 3; gw++) {
        engine.generateLatestNews(gw);
      }
      final dates = engine.news.map((n) => n.publishedAt).toList();
      for (int i = 0; i < dates.length - 1; i++) {
        expect(
          dates[i].isBefore(dates[i + 1]) ||
              dates[i].isAtSameMomentAs(dates[i + 1]),
          isTrue,
        );
      }
      print('✅ Noticias en orden cronológico');
    });
  });

  group('WorldEngine - Lectura de Eventos', () {
    setUp(() {
      engine = MockWorldEngine(seed: 1);
      engine.generateGameweekEvents(1);
    });

    test('CRÍTICO: Eventos nuevos son no leídos', () {
      expect(engine.unreadEvents.length, equals(engine.events.length));
      print('✅ Todos no leídos: ${engine.unreadEvents.length}');
    });

    test('markEventAsRead reduce los no leídos', () {
      final event = engine.events.first;
      engine.markEventAsRead(event.id);
      expect(engine.unreadEvents.any((e) => e.id == event.id), isFalse);
      print('✅ Evento ${event.id} marcado como leído');
    });

    test('markEventAsRead con ID inexistente lanza excepción', () {
      expect(() => engine.markEventAsRead('evento_fantasma'), throwsException);
      print('✅ Excepción correcta para evento inexistente');
    });
  });

  group('WorldEngine - Inflación de Mercado', () {
    setUp(() => engine = MockWorldEngine());

    test('Inflación aumenta con las jornadas', () {
      expect(
        engine.getMarketInflation(20),
        greaterThan(engine.getMarketInflation(1)),
      );
      print('✅ Inflación creciente confirmada');
    });

    test('Valor ajustado es mayor al final de temporada', () {
      const base = 50;
      final early = engine.adjustPlayerValueForInflation(base, 1);
      final late = engine.adjustPlayerValueForInflation(base, 30);
      expect(late, greaterThan(early));
      print('✅ Valor GW1=${early}M  GW30=${late}M');
    });

    test('Inflación GW0 es exactamente 1.0 (sin inflación)', () {
      expect(engine.getMarketInflation(0), equals(1.0));
      print('✅ GW0: sin inflación = 1.0');
    });
  });
}
