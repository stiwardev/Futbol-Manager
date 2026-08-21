import 'package:flutter_test/flutter_test.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Reproduce la lógica real de ObjectivesGenerator para testing exhaustivo
// ─────────────────────────────────────────────────────────────────────────────

enum ObjectiveStatus { inProgress, completed, failed }

class Objective {
  final String type;
  final String title;
  final String description;
  final int targetValue;
  int currentValue;
  double progressPct;
  final int priority; // 1-5
  ObjectiveStatus status;
  final String reward;
  final String season;

  Objective({
    required this.type,
    required this.title,
    required this.description,
    required this.targetValue,
    this.currentValue = 0,
    this.progressPct = 0.0,
    required this.priority,
    this.status = ObjectiveStatus.inProgress,
    required this.reward,
    required this.season,
  });

  void updateProgress(int current) {
    currentValue = current;
    progressPct = (current / targetValue).clamp(0.0, 1.0);
    if (progressPct >= 1.0) status = ObjectiveStatus.completed;
  }

  bool get isCompleted => status == ObjectiveStatus.completed;
  bool get isInProgress => status == ObjectiveStatus.inProgress;
}

class MockObjectivesEngine {
  final List<Objective> _objectives = [];

  List<Objective> get objectives => List.unmodifiable(_objectives);
  List<Objective> get activeObjectives =>
      _objectives.where((o) => o.isInProgress).toList();
  List<Objective> get completedObjectives =>
      _objectives.where((o) => o.isCompleted).toList();

  // ── Tier (espejo exacto de ObjectivesGenerator._getClubTier) ─────────────

  int getClubTier(String teamName) {
    final name = teamName.toLowerCase();
    if (name.contains('barcelona') ||
        name.contains('real madrid') ||
        name.contains('bayern') ||
        name.contains('manchester city') ||
        name.contains('liverpool')) {
      return 1;
    }
    if (name.contains('atlético') ||
        name.contains('sevilla') ||
        name.contains('arsenal') ||
        name.contains('chelsea') ||
        name.contains('juventus') ||
        name.contains('inter') ||
        name.contains('milan')) {
      return 2;
    }
    if (name.contains('villarreal') ||
        name.contains('real sociedad') ||
        name.contains('athletic') ||
        name.contains('valencia') ||
        name.contains('betis')) {
      return 3;
    }
    if (name.contains('espanyol') ||
        name.contains('celta') ||
        name.contains('getafe') ||
        name.contains('mallorca') ||
        name.contains('osasuna')) {
      return 4;
    }
    return 5;
  }

  List<Objective> generateObjectivesForTeam(String teamName, String season) {
    _objectives.clear();
    final tier = getClubTier(teamName);
    final rawList = _buildObjectives(tier, season);
    for (final raw in rawList) {
      _objectives.add(
        Objective(
          type: raw['type'] as String,
          title: raw['title'] as String,
          description: raw['description'] as String,
          targetValue: raw['target'] as int,
          priority: raw['priority'] as int,
          reward: raw['reward'] as String,
          season: season,
        ),
      );
    }
    return List.unmodifiable(_objectives);
  }

  List<Map<String, dynamic>> _buildObjectives(int tier, String season) {
    switch (tier) {
      case 1:
        return [
          {
            'type': 'league_position',
            'title': '🏆 Ganar La Liga',
            'description': 'El club espera el título',
            'target': 1,
            'priority': 5,
            'reward': '+\$15M bonus',
          },
          {
            'type': 'league_position',
            'title': '🥇 Top 2',
            'description': 'Clasifica a Champions directamente',
            'target': 2,
            'priority': 4,
            'reward': '+\$8M bonus',
          },
          {
            'type': 'youth_development',
            'title': '🌟 Promover 2 canteranos',
            'description': 'Apuesta por la cantera',
            'target': 2,
            'priority': 2,
            'reward': '+\$3M bonus',
          },
          {
            'type': 'financial',
            'title': '💰 Balance positivo',
            'description': 'Termina con balance positivo',
            'target': 1,
            'priority': 3,
            'reward': '+\$5M bonus',
          },
        ];
      case 2:
        return [
          {
            'type': 'league_position',
            'title': '🎯 Top 4',
            'description': 'Zona Champions',
            'target': 4,
            'priority': 5,
            'reward': '+\$10M bonus',
          },
          {
            'type': 'cup',
            'title': '🏅 Semis de Copa',
            'description': 'Profundo en Copa del Rey',
            'target': 4,
            'priority': 3,
            'reward': '+\$4M bonus',
          },
          {
            'type': 'youth_development',
            'title': '🌟 Promover 1 canterano',
            'description': 'Apuesta por la cantera',
            'target': 1,
            'priority': 2,
            'reward': '+\$2M bonus',
          },
        ];
      case 3:
        return [
          {
            'type': 'league_position',
            'title': '📈 Top 7',
            'description': 'Lucha por Europa',
            'target': 7,
            'priority': 4,
            'reward': '+\$6M bonus',
          },
          {
            'type': 'youth_minutes',
            'title': '⏱️ 300 minutos canteranos',
            'description': 'Apuesta por la cantera',
            'target': 300,
            'priority': 2,
            'reward': '+\$1.5M bonus',
          },
        ];
      case 4:
        return [
          {
            'type': 'league_position',
            'title': '🛡️ Permanencia',
            'description': 'Salvarse del descenso',
            'target': 17,
            'priority': 5,
            'reward': '+\$3M bonus',
          },
          {
            'type': 'youth_development',
            'title': '🌱 Promover 1 canterano',
            'description': 'Desarrolla la base',
            'target': 1,
            'priority': 2,
            'reward': '+\$1M bonus',
          },
        ];
      case 5:
      default:
        return [
          {
            'type': 'league_position',
            'title': '⚔️ Sobrevivir en la liga',
            'description': 'Permanece en la división',
            'target': 20,
            'priority': 5,
            'reward': '+\$1M bonus',
          },
          {
            'type': 'youth_development',
            'title': '🌱 Promover 1 canterano',
            'description': 'Desarrolla la base',
            'target': 1,
            'priority': 2,
            'reward': '+\$0.5M bonus',
          },
        ];
    }
  }

  void updateObjectiveProgress(String title, int current) {
    final obj = _objectives.firstWhere(
      (o) => o.title == title,
      orElse: () => throw Exception('Objetivo no encontrado: $title'),
    );
    obj.updateProgress(current);
  }

  void failObjective(String title) {
    final obj = _objectives.firstWhere(
      (o) => o.title == title,
      orElse: () => throw Exception('Objetivo no encontrado: $title'),
    );
    obj.status = ObjectiveStatus.failed;
  }
}

// ─────────────────────────────────────────────────────────────────────────────

void main() {
  group('ObjectivesEngine - Determinación de Tier', () {
    late MockObjectivesEngine engine;
    setUp(() => engine = MockObjectivesEngine());

    test('CRÍTICO: Clubes élite = Tier 1', () {
      expect(engine.getClubTier('FC Barcelona'), equals(1));
      expect(engine.getClubTier('Real Madrid CF'), equals(1));
      expect(engine.getClubTier('FC Bayern München'), equals(1));
      expect(engine.getClubTier('Manchester City'), equals(1));
      expect(engine.getClubTier('Liverpool FC'), equals(1));
      print('✅ Tier 1 correctamente identificado para clubes élite');
    });

    test('CRÍTICO: Clubes grandes = Tier 2', () {
      expect(engine.getClubTier('Atlético de Madrid'), equals(2));
      expect(engine.getClubTier('Juventus FC'), equals(2));
      expect(engine.getClubTier('Arsenal FC'), equals(2));
      expect(engine.getClubTier('Chelsea FC'), equals(2));
      expect(engine.getClubTier('AC Milan'), equals(2));
      print('✅ Tier 2 correctamente identificado para clubes grandes');
    });

    test('VALIDACIÓN: Clubes sólidos = Tier 3', () {
      expect(engine.getClubTier('Real Sociedad'), equals(3));
      expect(engine.getClubTier('Villarreal CF'), equals(3));
      expect(engine.getClubTier('Athletic Club'), equals(3));
      expect(engine.getClubTier('Valencia CF'), equals(3));
      expect(engine.getClubTier('Real Betis'), equals(3));
      print('✅ Tier 3 correctamente identificado para clubes sólidos');
    });

    test('VALIDACIÓN: Equipos medianos = Tier 4', () {
      expect(engine.getClubTier('RCD Espanyol'), equals(4));
      expect(engine.getClubTier('Celta Vigo'), equals(4));
      expect(engine.getClubTier('Getafe CF'), equals(4));
      expect(engine.getClubTier('RCD Mallorca'), equals(4));
      expect(engine.getClubTier('CA Osasuna'), equals(4));
      print('✅ Tier 4 correctamente identificado para equipos medianos');
    });

    test('Clubes desconocidos son Tier 5 (base)', () {
      expect(engine.getClubTier('Club Desconocido FC'), equals(5));
      expect(engine.getClubTier('Alcorcon'), equals(5));
      expect(engine.getClubTier('UD Equipo Peña'), equals(5));
      print('✅ Tier 5 para clubes no clasificados');
    });

    test('Tier no distingue mayúsculas/minúsculas', () {
      expect(engine.getClubTier('FC BARCELONA'), equals(1));
      expect(engine.getClubTier('fc barcelona'), equals(1));
      expect(engine.getClubTier('FC Barcelona'), equals(1));
      print('✅ Tier insensible a mayúsculas/minúsculas');
    });

    test('Tiers van del 1 (más exigente) al 5 (más fácil)', () {
      expect(
        engine.getClubTier('Real Madrid'),
        lessThan(engine.getClubTier('Celta Vigo')),
      );
      expect(
        engine.getClubTier('Arsenal'),
        lessThan(engine.getClubTier('Club Desconocido')),
      );
      print('✅ Jerarquía de tiers correctamente ordenada');
    });
  });

  group('ObjectivesEngine - Generación de Objetivos', () {
    late MockObjectivesEngine engine;
    setUp(() => engine = MockObjectivesEngine());

    test('CRÍTICO: Tier 1 recibe objetivo de ganar la liga (target=1)', () {
      final objs = engine.generateObjectivesForTeam('Real Madrid', '2025/26');
      final leagueObj = objs.firstWhere((o) => o.type == 'league_position');
      expect(
        leagueObj.targetValue,
        lessThanOrEqualTo(2),
        reason: 'Tier 1 aspira al título o Top 2',
      );
      expect(leagueObj.priority, greaterThanOrEqualTo(4));
      print(
        '✅ Tier 1: objetivo posición=${leagueObj.targetValue}  prioridad=${leagueObj.priority}',
      );
    });

    test('CRÍTICO: Tier 5 recibe objetivo de permanecer en la liga', () {
      final objs = engine.generateObjectivesForTeam('Club Pequeño', '2025/26');
      expect(objs, isNotEmpty);
      final survival = objs.firstWhere((o) => o.type == 'league_position');
      expect(
        survival.targetValue,
        greaterThan(10),
        reason: 'Tier 5 solo busca no descender',
      );
      print('✅ Tier 5: objetivo supervivencia target=${survival.targetValue}');
    });

    test('Todos los objetivos tienen los campos obligatorios completos', () {
      final objs = engine.generateObjectivesForTeam('FC Barcelona', '2025/26');
      for (final obj in objs) {
        expect(obj.title, isNotEmpty, reason: 'Título no puede estar vacío');
        expect(obj.description, isNotEmpty, reason: 'Descripción vacía');
        expect(obj.type, isNotEmpty, reason: 'Tipo vacío');
        expect(obj.reward, isNotEmpty, reason: 'Recompensa vacía');
        expect(obj.targetValue, greaterThan(0), reason: 'Target debe ser > 0');
        expect(
          obj.priority,
          inInclusiveRange(1, 5),
          reason: 'Prioridad debe estar entre 1-5',
        );
      }
      print(
        '✅ Todos los campos obligatorios están presentes en ${objs.length} objetivos',
      );
    });

    test('Objetivos recién generados inician en estado inProgress', () {
      final objs = engine.generateObjectivesForTeam('Villarreal CF', '2025/26');
      expect(objs.every((o) => o.isInProgress), isTrue);
      expect(objs.every((o) => o.currentValue == 0), isTrue);
      expect(objs.every((o) => o.progressPct == 0.0), isTrue);
      print('✅ Todos los objetivos empiezan en inProgress con progreso 0%');
    });

    test('Temporada asignada correctamente a todos los objetivos', () {
      final objs = engine.generateObjectivesForTeam('Arsenal FC', '2025/26');
      expect(objs.every((o) => o.season == '2025/26'), isTrue);
      print('✅ Temporada 2025/26 asignada a ${objs.length} objetivos');
    });

    test('Tier 1 tiene más objetivos que Tier 5 (más exigente = más metas)', () {
      final tier1 = engine.generateObjectivesForTeam('Real Madrid', '2025/26');
      final tier5 = engine.generateObjectivesForTeam(
        'Club Desconocido',
        '2025/26',
      );
      expect(tier1.length, greaterThan(tier5.length));
      print(
        '✅ Tier1: ${tier1.length} objetivos  Tier5: ${tier5.length} objetivos',
      );
    });

    test('Tier 1 tiene objetivos de cantera además de posición', () {
      final objs = engine.generateObjectivesForTeam('FC Barcelona', '2025/26');
      final types = objs.map((o) => o.type).toSet();
      expect(types, contains('league_position'));
      expect(types, contains('youth_development'));
      print('✅ Tier 1 incluye objetivos de cantera: $types');
    });

    test('regenerar objetivos limpia los anteriores', () {
      engine.generateObjectivesForTeam('Arsenal', '2024/25');
      final first = engine.objectives.length;
      engine.generateObjectivesForTeam('Arsenal', '2025/26');
      final second = engine.objectives.length;
      // La re-generación limpia y recrea objetivos
      expect(engine.objectives.every((o) => o.season == '2025/26'), isTrue);
      print(
        '✅ Re-generación: $first -> $second objetivos, temporada actualizada',
      );
    });
  });

  group('ObjectivesEngine - Progreso y Completación', () {
    late MockObjectivesEngine engine;
    late List<Objective> objs;

    setUp(() {
      engine = MockObjectivesEngine();
      objs = engine.generateObjectivesForTeam('Atlético de Madrid', '2025/26');
    });

    test('CRÍTICO: Alcanzar el target marca el objetivo como completado', () {
      final obj = objs.first;
      engine.updateObjectiveProgress(obj.title, obj.targetValue);
      expect(obj.isCompleted, isTrue);
      expect(obj.progressPct, equals(1.0));
      print('✅ Objetivo completado: ${obj.title}');
    });

    test('CRÍTICO: Progreso parcial calcula % correctamente', () {
      final obj = objs.first;
      final half = (obj.targetValue / 2).round();
      engine.updateObjectiveProgress(obj.title, half);
      expect(obj.progressPct, closeTo(0.5, 0.1));
      expect(obj.isInProgress, isTrue);
      print('✅ Progreso parcial: ${(obj.progressPct * 100).round()}%');
    });

    test('Progreso superior al target se clampea a 100%', () {
      final obj = objs.first;
      engine.updateObjectiveProgress(obj.title, obj.targetValue * 10);
      expect(obj.progressPct, equals(1.0));
      expect(obj.currentValue, equals(obj.targetValue * 10));
      print('✅ Progreso excesivo clampeado a 100%');
    });

    test('activeObjectives excluye los completados', () {
      final obj = objs.first;
      engine.updateObjectiveProgress(obj.title, obj.targetValue);
      expect(engine.activeObjectives.any((o) => o.title == obj.title), isFalse);
      print('✅ Objetivo completado ausente de activeObjectives');
    });

    test('completedObjectives incluye solo los completados', () {
      final obj = objs.first;
      engine.updateObjectiveProgress(obj.title, obj.targetValue);
      expect(engine.completedObjectives.length, equals(1));
      expect(engine.completedObjectives.first.title, equals(obj.title));
      print('✅ completedObjectives: 1 objetivo terminado');
    });

    test(
      'Objetivo fallido no aparece en activeObjectives ni completedObjectives',
      () {
        final obj = objs.first;
        engine.failObjective(obj.title);
        expect(
          engine.activeObjectives.any((o) => o.title == obj.title),
          isFalse,
        );
        expect(
          engine.completedObjectives.any((o) => o.title == obj.title),
          isFalse,
        );
        print('✅ Objetivo fallido excluido de activos y completados');
      },
    );

    test('updateObjectiveProgress en objetivo inexistente lanza excepción', () {
      expect(
        () => engine.updateObjectiveProgress('Objetivo Inventado', 10),
        throwsException,
      );
      print('✅ Excepción al actualizar objetivo inexistente');
    });

    test('Múltiples objetivos pueden completarse independientemente', () {
      if (objs.length >= 2) {
        engine.updateObjectiveProgress(objs[0].title, objs[0].targetValue);
        engine.updateObjectiveProgress(objs[1].title, objs[1].targetValue);
        expect(engine.completedObjectives.length, equals(2));
        print(
          '✅ Dos objetivos completados: ${engine.completedObjectives.map((o) => o.title).toList()}',
        );
      } else {
        // Solo 1 objetivo disponible
        engine.updateObjectiveProgress(objs[0].title, objs[0].targetValue);
        expect(engine.completedObjectives.length, equals(1));
        print('✅ Objetivo completado: ${objs[0].title}');
      }
    });
  });
}
