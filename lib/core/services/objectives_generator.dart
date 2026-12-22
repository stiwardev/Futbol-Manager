import '../../data/repositories/objectives_repository.dart';
import '../../data/repositories/game_state_repository.dart';

/// Genera objetivos de temporada realistas basados en el prestigio del club
class ObjectivesGenerator {
  final ObjectivesRepository _objectivesRepo;
  // final GameStateRepository _gameStateRepo; // Reserved for future use

  ObjectivesGenerator({
    required ObjectivesRepository objectivesRepo,
    required GameStateRepository gameStateRepo, // ignored for now
  }) : _objectivesRepo = objectivesRepo;

  /// Genera los objetivos de temporada para un club
  Future<void> generateSeasonObjectives(String teamName, String season) async {
    final tier = _getClubTier(teamName);
    final objectives = _getObjectivesForTier(tier, teamName, season);

    for (final obj in objectives) {
      // No guardamos deadline en la BD, se calcula dinámicamente en ObjectivesTracker
      // basado en el tipo de objetivo
      await _objectivesRepo.createObjective(
        objectiveType: obj['type'] as String,
        title: obj['title'] as String,
        description: obj['description'] as String,
        targetValue: obj['target'] as int,
        currentValue: 0,
        progressPct: 0.0,
        priority: obj['priority'] as int,
        status: 'in_progress',
        reward: obj['reward'] as String,
        deadline: null, // No usamos deadline
        season: season,
      );
    }
  }

  /// Determina el nivel de prestigio del club (1-5)
  int _getClubTier(String teamName) {
    final name = teamName.toLowerCase();

    // Tier 1 - Clubes élite mundial
    if (name.contains('barcelona') ||
        name.contains('real madrid') ||
        name.contains('bayern') ||
        name.contains('manchester city') ||
        name.contains('liverpool')) {
      return 1;
    }

    // Tier 2 - Clubes grandes con historia
    if (name.contains('atlético') ||
        name.contains('sevilla') ||
        name.contains('arsenal') ||
        name.contains('chelsea') ||
        name.contains('juventus') ||
        name.contains('inter') ||
        name.contains('milan')) {
      return 2;
    }

    // Tier 3 - Clubes sólidos
    if (name.contains('villarreal') ||
        name.contains('real sociedad') ||
        name.contains('athletic') ||
        name.contains('valencia') ||
        name.contains('betis')) {
      return 3;
    }

    // Tier 4 - Equipos medianos
    if (name.contains('espanyol') ||
        name.contains('celta') ||
        name.contains('getafe') ||
        name.contains('mallorca') ||
        name.contains('osasuna')) {
      return 4;
    }

    // Tier 5 - Equipos pequeños/recién ascendidos
    return 5;
  }

  /// Genera lista de objetivos según el tier del club
  List<Map<String, dynamic>> _getObjectivesForTier(
    int tier,
    String teamName,
    String season,
  ) {
    switch (tier) {
      case 1:
        return _getTier1Objectives(teamName, season);
      case 2:
        return _getTier2Objectives(teamName, season);
      case 3:
        return _getTier3Objectives(teamName, season);
      case 4:
        return _getTier4Objectives(teamName, season);
      case 5:
      default:
        return _getTier5Objectives(teamName, season);
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TIER 1: Clubes élite - Exigencia máxima
  // ═══════════════════════════════════════════════════════════════════════════

  List<Map<String, dynamic>> _getTier1Objectives(String team, String season) {
    return [
      {
        'type': 'league_position',
        'title': '🏆 Ganar La Liga',
        'description': 'El club espera nada menos que el título de liga',
        'target': 1,
        'priority': 5,
        'reward': '+€15M bonus',
      },
      {
        'type': 'league_position',
        'title': '🥇 Terminar en Top 2',
        'description':
            'Como mínimo, debes clasificar a Champions League directamente',
        'target': 2,
        'priority': 4,
        'reward': '+€8M bonus',
      },
      {
        'type': 'youth_development',
        'title': '🌟 Promover 2 canteranos',
        'description':
            'Da oportunidades a 2 jugadores de la cantera en el primer equipo',
        'target': 2,
        'priority': 2,
        'reward': '+€3M bonus',
      },
      {
        'type': 'youth_minutes',
        'title': '⏱️ 500 minutos a canteranos',
        'description': 'Los canteranos deben sumar 500+ minutos en liga',
        'target': 500,
        'priority': 2,
        'reward': '+€2M bonus',
      },
      {
        'type': 'financial',
        'title': '💰 Balance positivo',
        'description':
            'Termina la temporada con balance de transferencias positivo',
        'target': 1,
        'priority': 3,
        'reward': '+€5M bonus',
      },
    ];
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TIER 2: Clubes grandes - Competir por Europa
  // ═══════════════════════════════════════════════════════════════════════════

  List<Map<String, dynamic>> _getTier2Objectives(String team, String season) {
    return [
      {
        'type': 'league_position',
        'title': '🏆 Clasificar a Champions',
        'description':
            'Termina entre los 4 primeros para clasificar a Champions',
        'target': 4,
        'priority': 5,
        'reward': '+€10M bonus',
      },
      {
        'type': 'league_position',
        'title': '🌟 Terminar Top 6',
        'description': 'Asegura clasificación europea (mínimo Europa League)',
        'target': 6,
        'priority': 4,
        'reward': '+€5M bonus',
      },
      {
        'type': 'youth_development',
        'title': '🎓 Promover 3 canteranos',
        'description': 'Integra 3 jugadores de cantera al primer equipo',
        'target': 3,
        'priority': 2,
        'reward': '+€2.5M bonus',
      },
      {
        'type': 'youth_minutes',
        'title': '⏱️ 600 minutos a canteranos',
        'description': 'Da minutos de calidad a los jóvenes talentos',
        'target': 600,
        'priority': 2,
        'reward': '+€1.5M bonus',
      },
      {
        'type': 'financial',
        // OBJ-FIN-FIX: la evaluación real (objectives_tracker) es
        // "balance neto de traspasos >= 0" (ventas >= compras). El texto
        // anterior ("No superes el presupuesto") describía OTRA métrica:
        // quien fichaba respetando su presupuesto FALLABA y quien no
        // hacía nada cobraba el bonus. Texto ahora coherente con la regla.
        'title': '💰 Mercado equilibrado',
        'description':
            'Termina la temporada con balance de traspasos positivo o neutro (no gastes más de lo que ingresas vendiendo)',
        'target': 1,
        'priority': 3,
        'reward': '+€3M bonus',
      },
    ];
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TIER 3: Clubes sólidos - Consolidarse en Europa
  // ═══════════════════════════════════════════════════════════════════════════

  List<Map<String, dynamic>> _getTier3Objectives(String team, String season) {
    return [
      {
        'type': 'league_position',
        'title': '🌍 Clasificar a Europa',
        'description':
            'Termina entre los 7 primeros para jugar competición europea',
        'target': 7,
        'priority': 5,
        'reward': '+€7M bonus',
      },
      {
        'type': 'league_position',
        'title': '📈 Terminar Top 10',
        'description': 'Mantén al club en la zona alta de la tabla',
        'target': 10,
        'priority': 4,
        'reward': '+€3M bonus',
      },
      {
        'type': 'youth_development',
        'title': '🌱 Promover 4 canteranos',
        'description': 'Apuesta fuerte por la cantera con 4 promociones',
        'target': 4,
        'priority': 3,
        'reward': '+€2M bonus',
      },
      {
        'type': 'youth_minutes',
        'title': '⏱️ 800 minutos a canteranos',
        'description': 'Los canteranos son el futuro, dales oportunidades',
        'target': 800,
        'priority': 3,
        'reward': '+€1M bonus',
      },
      {
        'type': 'player_development',
        'title': '📊 Mejorar 3 jugadores +5 OVR',
        'description': 'Desarrolla 3 jugadores incrementando su rating en 5+',
        'target': 3,
        'priority': 2,
        'reward': '+€2M bonus',
      },
    ];
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TIER 4: Equipos medianos - Estabilidad y crecimiento
  // ═══════════════════════════════════════════════════════════════════════════

  List<Map<String, dynamic>> _getTier4Objectives(String team, String season) {
    return [
      {
        'type': 'league_position',
        'title': '✅ Mantener la categoría',
        // TEM-04-FIX: target 17 (no 18): con 20 equipos las posiciones 18-20
        // son descenso. Antes, quedar 18º COMPLETABA el objetivo "evitar el
        // descenso" (tracker: currentPosition <= targetValue) y premiaba.
        'description': 'Evita el descenso quedando fuera de los 3 últimos',
        'target': 17,
        'priority': 5,
        'reward': '+€4M bonus',
      },
      {
        'type': 'league_position',
        'title': '📊 Terminar Top 12',
        'description': 'Apunta a mitad de tabla superior',
        'target': 12,
        'priority': 4,
        'reward': '+€2M bonus',
      },
      {
        'type': 'youth_development',
        'title': '🎯 Promover 5 canteranos',
        'description': 'La cantera es tu mejor recurso económico',
        'target': 5,
        'priority': 3,
        'reward': '+€1.5M bonus',
      },
      {
        'type': 'youth_minutes',
        'title': '⏱️ 1000 minutos a canteranos',
        'description': 'Apuesta por los jóvenes en tu plantilla',
        'target': 1000,
        'priority': 3,
        'reward': '+€800K bonus',
      },
      // TEM-16-FIX: eliminado el objetivo financiero "Vender canterano por
      // >5M" — el tracker de tipo 'financial' solo comprueba balance >= 0,
      // así que se completaba solo (recompensa regalada sin vender nada).
    ];
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TIER 5: Equipos pequeños - Supervivencia
  // ═══════════════════════════════════════════════════════════════════════════

  List<Map<String, dynamic>> _getTier5Objectives(String team, String season) {
    return [
      {
        'type': 'league_position',
        'title': '🛡️ Salvarse del descenso',
        // TEM-04-FIX: target 17 (no 18): con 20 equipos las posiciones 18-20
        // son descenso (la tabla las pinta en rojo). Antes, quedar 18º
        // (descendido) completaba y premiaba el objetivo.
        'description':
            'Objetivo crítico: Termina fuera de los 3 últimos puestos',
        'target': 17,
        'priority': 5,
        'reward': '+€3M bonus',
      },
      {
        'type': 'points',
        'title': '🎯 Conseguir 40 puntos',
        'description': 'La línea de salvación suele estar en 40 puntos',
        'target': 40,
        'priority': 4,
        'reward': '+€2M bonus',
      },
      {
        'type': 'youth_development',
        'title': '🌱 Promover 6 canteranos',
        'description': 'Construye con canteranos para reducir costos',
        'target': 6,
        'priority': 3,
        'reward': '+€1M bonus',
      },
      {
        'type': 'youth_minutes',
        'title': '⏱️ 1200 minutos a canteranos',
        'description': 'Los canteranos deben ser pilares del equipo',
        'target': 1200,
        'priority': 3,
        'reward': '+€500K bonus',
      },
      // TEM-16-FIX: eliminado el objetivo financiero "No gastar en
      // contrataciones" — el tracker de tipo 'financial' solo comprueba
      // balance >= 0, así que se completaba solo.
    ];
  }

  /// Limpia objetivos de temporadas anteriores
  Future<void> clearOldObjectives(String currentSeason) async {
    final allObjectives = await _objectivesRepo.getAllObjectives();

    for (final obj in allObjectives) {
      if (obj.season != currentSeason) {
        await _objectivesRepo.deleteObjective(obj.id);
      }
    }
  }
}
