import 'dart:math';
import 'package:flutter_test/flutter_test.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Mock con lógica real de YouthAcademyManager para testing exhaustivo
// ─────────────────────────────────────────────────────────────────────────────

class Prospect {
  final String id;
  final String name;
  final String teamId;
  final String position;
  final int age;
  final int potential;
  final int currentRating;
  final int scoutRating;
  final int developmentSpeed;
  bool isPromoted;
  bool isDismissed;

  Prospect({
    required this.id,
    required this.name,
    required this.teamId,
    required this.position,
    required this.age,
    required this.potential,
    required this.currentRating,
    required this.scoutRating,
    required this.developmentSpeed,
    this.isPromoted = false,
    this.isDismissed = false,
  });
}

class MockYouthAcademyEngine {
  final Random _random;
  final List<Prospect> _prospects = [];
  int academyLevel;
  static const maxProspects = 30;

  MockYouthAcademyEngine({this.academyLevel = 3, int? seed})
    : _random = seed != null ? Random(seed) : Random();

  List<Prospect> get prospects => List.unmodifiable(_prospects);
  int get prospectCount => _prospects.length;
  bool get isFull => _prospects.length >= maxProspects;

  // ── Scouting ─────────────────────────────────────────────────────────────

  List<Prospect> scoutNewTalents(String teamId) {
    if (isFull) {
      throw Exception('Cantera llena (máximo $maxProspects prospectos)');
    }
    final count = 1 + _random.nextInt(min(3, academyLevel));
    final created = <Prospect>[];
    for (int i = 0; i < count && !isFull; i++) {
      final p = _generateProspect(teamId);
      _prospects.add(p);
      created.add(p);
    }
    return created;
  }

  Prospect _generateProspect(String teamId) {
    final positions = ['GK', 'DF', 'MF', 'FW'];
    final position = positions[_random.nextInt(positions.length)];
    final age = 16 + _random.nextInt(4); // 16-19

    // Potencial: nivel 1→55-64, nivel 2→60-69, …, nivel 5→75-84
    final potentialBase = 50 + (academyLevel * 5);
    final potential = potentialBase + _random.nextInt(10);

    // Rating actual siempre menor que potencial
    final currentRating = (potential * 0.6).round() + _random.nextInt(5);

    // Precisión del scout aumenta con el nivel (4-20% error)
    final scoutAccuracy = academyLevel * 4;
    final scoutError =
        _random.nextInt(scoutAccuracy + 1) - (scoutAccuracy ~/ 2);
    final scoutRating = (potential + scoutError).clamp(40, 99);

    // Velocidad de desarrollo mayor en mejores canteras
    final developmentSpeed = 3 + academyLevel + _random.nextInt(3);

    return Prospect(
      id: 'prospect_${_prospects.length + 1}',
      name: 'Youth Player ${_prospects.length + 1}',
      teamId: teamId,
      position: position,
      age: age,
      potential: potential,
      currentRating: currentRating,
      scoutRating: scoutRating,
      developmentSpeed: developmentSpeed,
    );
  }

  // ── Promotion ────────────────────────────────────────────────────────────

  bool tryPromoteProspect(String prospectId, {int minRatingForPromotion = 65}) {
    final idx = _prospects.indexWhere((p) => p.id == prospectId);
    if (idx == -1) throw Exception('Prospect not found: $prospectId');
    final p = _prospects[idx];
    if (p.currentRating < minRatingForPromotion) return false;
    _prospects[idx].isPromoted = true;
    return true;
  }

  void dismissProspect(String prospectId) {
    final idx = _prospects.indexWhere((p) => p.id == prospectId);
    if (idx == -1) throw Exception('Prospect not found: $prospectId');
    _prospects[idx].isDismissed = true;
  }

  List<Prospect> getActiveProspects() =>
      _prospects.where((p) => !p.isPromoted && !p.isDismissed).toList();

  List<Prospect> getPromotedProspects() =>
      _prospects.where((p) => p.isPromoted).toList();

  // ── Presupuesto ─────────────────────────────────────────────────────────

  int getYouthBudget() => academyLevel * 5; // 5-25M
}

// ─────────────────────────────────────────────────────────────────────────────

void main() {
  group('CanteraEngine - Generación de Prospectos', () {
    test('CRÍTICO: Nivel 1 genera prospectos con potencial 55-64', () {
      final engine = MockYouthAcademyEngine(academyLevel: 1, seed: 42);
      final prospects = engine.scoutNewTalents('team_a');
      for (final p in prospects) {
        expect(
          p.potential,
          greaterThanOrEqualTo(55),
          reason: 'Potencial mínimo nivel 1 es 55',
        );
        expect(
          p.potential,
          lessThan(65),
          reason: 'Potencial máximo nivel 1 es 64',
        );
      }
      print(
        '✅ Nivel 1: potencial ${prospects.map((p) => p.potential).toList()}',
      );
    });

    test('CRÍTICO: Nivel 5 genera prospectos con potencial 75-84', () {
      final engine = MockYouthAcademyEngine(academyLevel: 5, seed: 7);
      final prospects = engine.scoutNewTalents('team_b');
      for (final p in prospects) {
        expect(
          p.potential,
          greaterThanOrEqualTo(75),
          reason: 'Potencial mínimo nivel 5 es 75',
        );
        expect(
          p.potential,
          lessThan(85),
          reason: 'Potencial máximo nivel 5 es 84',
        );
      }
      print(
        '✅ Nivel 5: potencial ${prospects.map((p) => p.potential).toList()}',
      );
    });

    test('VALIDACIÓN: Rating actual siempre menor que potencial', () {
      final engine = MockYouthAcademyEngine(academyLevel: 3, seed: 13);
      for (int i = 0; i < 5; i++) {
        engine.scoutNewTalents('team_a');
      }
      for (final p in engine.prospects) {
        expect(
          p.currentRating,
          lessThan(p.potential),
          reason:
              '${p.name}: currentRating(${p.currentRating}) debe ser < potential(${p.potential})',
        );
      }
      print('✅ currentRating < potential en todos los prospectos');
    });

    test('VALIDACIÓN: Edad de prospectos entre 16 y 19 años', () {
      final engine = MockYouthAcademyEngine(academyLevel: 3, seed: 99);
      for (int i = 0; i < 5; i++) {
        engine.scoutNewTalents('team_a');
      }
      for (final p in engine.prospects) {
        expect(p.age, greaterThanOrEqualTo(16));
        expect(p.age, lessThanOrEqualTo(19));
      }
      print('✅ Todos los prospectos tienen entre 16-19 años');
    });

    test('VALIDACIÓN: Posición asignada es una de las 4 válidas', () {
      const validPositions = {'GK', 'DF', 'MF', 'FW'};
      final engine = MockYouthAcademyEngine(academyLevel: 3, seed: 12);
      for (int i = 0; i < 5; i++) {
        engine.scoutNewTalents('team_a');
      }
      for (final p in engine.prospects) {
        expect(
          validPositions,
          contains(p.position),
          reason: 'Posición ${p.position} no es válida',
        );
      }
      print('✅ Todas las posiciones son válidas: GK/DF/MF/FW');
    });

    test('Scout rating dentro del rango válido (40-99)', () {
      final engine = MockYouthAcademyEngine(academyLevel: 3, seed: 55);
      for (int i = 0; i < 5; i++) {
        engine.scoutNewTalents('team_a');
      }
      for (final p in engine.prospects) {
        expect(p.scoutRating, greaterThanOrEqualTo(40));
        expect(p.scoutRating, lessThanOrEqualTo(99));
      }
      print('✅ Scout ratings dentro de rango [40-99]');
    });

    test('Mayor nivel de cantera = mayor velocidad de desarrollo', () {
      // Level 1: developmentSpeed = 3+1+rand(0..2) = 4-6
      // Level 5: developmentSpeed = 3+5+rand(0..2) = 8-10
      final l1 = MockYouthAcademyEngine(academyLevel: 1, seed: 1);
      final l5 = MockYouthAcademyEngine(academyLevel: 5, seed: 1);
      final p1 = l1.scoutNewTalents('t1').first;
      final p5 = l5.scoutNewTalents('t1').first;
      expect(p5.developmentSpeed, greaterThan(p1.developmentSpeed));
      print(
        '✅ Dev speed: nivel1=${p1.developmentSpeed}  nivel5=${p5.developmentSpeed}',
      );
    });

    test('Prospect ID es único en la misma sesión de scouting', () {
      final engine = MockYouthAcademyEngine(academyLevel: 3, seed: 77);
      for (int i = 0; i < 5; i++) {
        engine.scoutNewTalents('team_a');
      }
      final ids = engine.prospects.map((p) => p.id).toSet();
      expect(ids.length, equals(engine.prospectCount));
      print(
        '✅ IDs únicos: ${ids.length} prospectos, ${engine.prospectCount} total',
      );
    });
  });

  group('CanteraEngine - Límites de Capacidad', () {
    test(
      'CRÍTICO: Lanza excepción cuando cantera está llena (30 prospectos)',
      () {
        final engine = MockYouthAcademyEngine(academyLevel: 5, seed: 1);
        int attempts = 0;
        while (!engine.isFull && attempts < 200) {
          engine.scoutNewTalents('team_a');
          attempts++;
        }
        expect(engine.prospectCount, lessThanOrEqualTo(30));
        expect(() => engine.scoutNewTalents('team_a'), throwsException);
        print('✅ Excepción lanzada al intentar sobrepasar 30 prospectos');
      },
    );

    test('Número de prospectos generados por sesión: 1-3', () {
      // Con nivel 1, siempre genera exactamente 1
      final engine = MockYouthAcademyEngine(academyLevel: 1, seed: 42);
      final batch = engine.scoutNewTalents('team_a');
      expect(batch.length, greaterThanOrEqualTo(1));
      expect(batch.length, lessThanOrEqualTo(3));
      print('✅ Sesión de scouting generó ${batch.length} prospecto(s)');
    });

    test('isFull devuelve true exactamente al llegar a 30 prospectos', () {
      final engine = MockYouthAcademyEngine(academyLevel: 5, seed: 2);
      int attempts = 0;
      while (!engine.isFull && attempts < 200) {
        engine.scoutNewTalents('team_a');
        attempts++;
      }
      expect(engine.isFull, isTrue);
      expect(
        engine.prospectCount,
        lessThanOrEqualTo(MockYouthAcademyEngine.maxProspects),
      );
      print('✅ isFull=true con ${engine.prospectCount} prospectos');
    });
  });

  group('CanteraEngine - Gestión de Prospectos', () {
    late MockYouthAcademyEngine engine;

    setUp(() {
      engine = MockYouthAcademyEngine(academyLevel: 3, seed: 42);
      engine.scoutNewTalents('team_a');
    });

    test('dismissProspect elimina prospecto de activos', () {
      final id = engine.prospects.first.id;
      engine.dismissProspect(id);
      expect(engine.getActiveProspects().any((p) => p.id == id), isFalse);
      print('✅ Prospecto $id despedido y eliminado de activos');
    });

    test('getActiveProspects excluye promovidos y despedidos', () {
      if (engine.prospects.isEmpty) engine.scoutNewTalents('team_a');
      engine.dismissProspect(engine.prospects.first.id);
      final active = engine.getActiveProspects();
      expect(active.every((p) => !p.isDismissed && !p.isPromoted), isTrue);
      print('✅ Activos están limpios de promovidos/despedidos');
    });

    test('dismiss de ID inexistente lanza excepción', () {
      expect(() => engine.dismissProspect('id_que_no_existe'), throwsException);
      print('✅ Excepción correcta para prospecto inexistente');
    });

    test('tryPromoteProspect de ID inexistente lanza excepción', () {
      expect(
        () => engine.tryPromoteProspect('id_que_no_existe'),
        throwsException,
      );
      print('✅ Excepción correcta al promover prospecto inexistente');
    });

    test('Prospecto con rating bajo no puede ser promovido', () {
      // Rating actual de un prospecto nivel 3 con seed 42 es ~50-55
      final p = engine.prospects.first;
      // Usar un umbral muy alto para forzar el rechazo
      final result = engine.tryPromoteProspect(p.id, minRatingForPromotion: 99);
      expect(result, isFalse);
      expect(p.isPromoted, isFalse);
      print('✅ Prospecto con rating insuficiente no fue promovido');
    });

    test('Prospecto con rating suficiente SÍ puede ser promovido', () {
      // Umbral 0 para forzar promoción garantizada
      final p = engine.prospects.first;
      final result = engine.tryPromoteProspect(p.id, minRatingForPromotion: 0);
      expect(result, isTrue);
      expect(p.isPromoted, isTrue);
      expect(engine.getPromotedProspects().length, equals(1));
      print('✅ Prospecto con rating ${p.currentRating} promovido');
    });
  });

  group('CanteraEngine - Presupuesto', () {
    test('Presupuesto escala linealmente con el nivel (5M por nivel)', () {
      for (int level = 1; level <= 5; level++) {
        final engine = MockYouthAcademyEngine(academyLevel: level);
        expect(engine.getYouthBudget(), equals(level * 5));
      }
      print(
        '✅ Presupuesto: nivel1=5M  nivel2=10M  nivel3=15M  nivel4=20M  nivel5=25M',
      );
    });

    test('Nivel 1 tiene presupuesto mínimo de 5M', () {
      expect(
        MockYouthAcademyEngine(academyLevel: 1).getYouthBudget(),
        equals(5),
      );
      print('✅ Presupuesto mínimo de cantera: 5M');
    });

    test('Nivel 5 tiene presupuesto máximo de 25M', () {
      expect(
        MockYouthAcademyEngine(academyLevel: 5).getYouthBudget(),
        equals(25),
      );
      print('✅ Presupuesto máximo de cantera: 25M');
    });
  });
}
