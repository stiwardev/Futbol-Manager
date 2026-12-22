import 'dart:math';
import '../../data/local/database.dart' as db;
import 'models/team_with_players.dart';

/// Extensión para testing - permite acceder a métodos privados
extension MatchCalculatorTesting on MatchCalculator {
  double getFormationBonus(String formation, String area) {
    return _getFormationBonus(formation, area);
  }

  double getTacticBonusForTest(String formation, String area) {
    // Simular bonus de formación + mentalidad básica
    double bonus = _getFormationBonus(formation, area);

    // Agregar mentalidad equilibrada básica (+5 para midfield si es equilibrada)
    if (area == 'midfield') {
      bonus += 5;
    }

    return bonus;
  }
}

/// Calculadora de probabilidades y estadísticas para partidos
class MatchCalculator {
  final Random _random;

  /// [seed] and [random] are mutually exclusive for determinism.
  /// Pass [random] to share a Random instance with MatchEngine for fully
  /// reproducible simulations; otherwise each component uses its own sequence.
  MatchCalculator({int? seed, Random? random})
    : _random = random ?? (seed != null ? Random(seed) : Random());

  // ── CRITICAL FIX P2.1: Consolidated Position Checking (DRY) ────────────────
  // Previously: 4 separate methods (_isGoalkeeper, _isDefender, etc.) with duplicated logic
  // Now: Single method _getPositionType() with centralized position mapping

  static const Map<String, List<String>> positionAliases = {
    'goalkeeper': ['portero', 'gk', 'goalkeeper'],
    'defender': [
      'defensa',
      'def',
      'cb',
      'lb',
      'rb',
      'lcb',
      'rcb',
      'rwb',
      'lwb',
      'sw',
    ],
    'midfielder': [
      'medio',
      'mid',
      'cm',
      'cdm',
      'cam',
      'dm',
      'lm',
      'rm',
      'amf',
      'dmf',
    ],
    'forward': ['delantero', 'fwd', 'st', 'cf', 'lw', 'rw', 'ss', 'fw'],
  };

  /// Normalizes position to one of: 'goalkeeper', 'defender', 'midfielder', 'forward'
  static String _normalizePosition(String position) {
    final pos = position.toLowerCase();

    for (final entry in positionAliases.entries) {
      if (entry.value.contains(pos)) {
        return entry.key;
      }
    }

    return 'unknown';
  }

  static bool _isGoalkeeper(String pos) =>
      _normalizePosition(pos) == 'goalkeeper';
  static bool _isDefender(String pos) => _normalizePosition(pos) == 'defender';
  static bool _isMidfielder(String pos) =>
      _normalizePosition(pos) == 'midfielder';
  static bool _isForward(String pos) => _normalizePosition(pos) == 'forward';

  /// Calcula la posesión del partido basándose en stats de medio campo
  Map<String, int> calculatePossession({
    required TeamWithPlayers homeTeam,
    required TeamWithPlayers awayTeam,
    required db.Tactic homeTactic,
    required db.Tactic awayTactic,
  }) {
    // Stats relevantes del medio campo
    final homeMiddleStrength = _calculateMiddlefieldStrength(
      homeTeam,
      homeTactic,
    );
    final awayMiddleStrength = _calculateMiddlefieldStrength(
      awayTeam,
      awayTactic,
    );

    // Ventaja local (+5%)
    const homeAdvantage = 1.05;
    final adjustedHome = homeMiddleStrength * homeAdvantage;

    // Calcular porcentajes
    // NaN-FIX: con datos corruptos ambas fuerzas pueden ser <= 0 → división
    // por cero y `.round()` sobre NaN lanza UnsupportedError en pleno partido.
    final total = adjustedHome + awayMiddleStrength;
    final homePossession =
        total > 0 ? ((adjustedHome / total) * 100).round() : 50;
    final awayPossession = 100 - homePossession;

    return {'home': homePossession, 'away': awayPossession};
  }

  /// Calcula la fuerza del medio campo
  double _calculateMiddlefieldStrength(TeamWithPlayers team, db.Tactic tactic) {
    // Promedio de ratings de mediocampistas (acepta nombres español e inglés)
    final midfielders = team.players
        .where((p) => _isMidfielder(p.position))
        .toList();

    if (midfielders.isEmpty) return 50.0;

    final avgRating =
        midfielders.map((p) => p.rating).reduce((a, b) => a + b) /
        midfielders.length;

    // Influencia táctica
    final tacticBonus = _getTacticBonus(tactic, 'midfield');

    return avgRating + tacticBonus;
  }

  /// Calcula probabilidad de gol en un ataque
  double calculateGoalProbability({
    required TeamWithPlayers attackingTeam,
    required TeamWithPlayers defendingTeam,
    required db.Tactic attackingTactic,
    required db.Tactic defendingTactic,
    required double momentum,
    required bool isHome,
  }) {
    // Stats ofensivas
    final attackStrength = _calculateAttackStrength(
      attackingTeam,
      attackingTactic,
    );

    // Stats defensivas
    final defenseStrength = _calculateDefenseStrength(
      defendingTeam,
      defendingTactic,
    );

    // Balance básico
    // NaN-FIX: denominador <= 0 con datos corruptos → NaN y la probabilidad
    // contaminaba toda la simulación. Neutro 0.5 como fallback.
    final strengthSum = attackStrength + defenseStrength;
    double baseProbability = strengthSum > 0
        ? (attackStrength / strengthSum)
        : 0.5;

    // Amplificar la diferencia: equipos superiores dominan más claramente.
    // Se normaliza la diferencia absoluta por 60 (diferencia considerada muy grande)
    // y se aplica un factor de amplificación del 90% para reflejar mejor la superioridad real.
    final strengthDiff = attackStrength - defenseStrength;
    final normalizedDiff = (strengthDiff / 60.0).clamp(-1.0, 1.0);
    baseProbability *= (1.0 + normalizedDiff * 0.90);

    // Factor adicional por calidad global del plantel (captura profundidad de plantilla).
    // Cada punto de diferencia en rating promedio vale un 1.5% de probabilidad extra.
    // Rango ampliado a ±25 para que equipos de élite dominen con claridad.
    final attackerOverall = calculateTeamAverageRating(attackingTeam);
    final defenderOverall = calculateTeamAverageRating(defendingTeam);
    final overallDiff = (attackerOverall - defenderOverall).clamp(-25.0, 25.0);
    baseProbability *= (1.0 + overallDiff * 0.015);

    // Ajustes
    baseProbability *=
        0.09; // 9% base por ataque (~2.5 goles/partido en partidos igualados)

    // Ventaja local
    if (isHome) baseProbability *= 1.18;

    // Momentum
    if (momentum > 0 && isHome) {
      baseProbability *= (1 + momentum / 120);
    } else if (momentum < 0 && !isHome) {
      baseProbability *= (1 + (-momentum) / 120);
    }

    return baseProbability.clamp(0.0, 0.25); // Max 25% por ataque
  }

  /// Calcula stats de ataque
  /// Los delanteros tienen el 65% del peso; los mediocampistas el 35% restante,
  /// lo que refleja que un equipo con buen medio campo genera más ocasiones.
  double _calculateAttackStrength(TeamWithPlayers team, db.Tactic tactic) {
    final attackers = team.players
        .where((p) => _isForward(p.position))
        .toList();
    final midfielders = team.players
        .where((p) => _isMidfielder(p.position))
        .toList();

    final double attackerAvg = attackers.isNotEmpty
        ? attackers.map((p) => p.rating.toDouble()).reduce((a, b) => a + b) /
              attackers.length
        : 50.0;

    final double midAvg = midfielders.isNotEmpty
        ? midfielders.map((p) => p.rating.toDouble()).reduce((a, b) => a + b) /
              midfielders.length
        : attackerAvg;

    // Si hay delanteros: 65% delanteros + 35% mediocampistas.
    // Si no hay delanteros: 80% mediocampistas (penalización por falta de atacantes específicos).
    final double avgRating = attackers.isNotEmpty
        ? attackerAvg * 0.65 + midAvg * 0.35
        : midAvg * 0.80;

    final tacticBonus = _getTacticBonus(tactic, 'attack');
    return avgRating + tacticBonus;
  }

  /// Calcula stats de defensa
  /// Defensores+Portero tienen el 70% del peso; mediocampistas el 30%,
  /// reflejando que un buen centro del campo ayuda a defender.
  double _calculateDefenseStrength(TeamWithPlayers team, db.Tactic tactic) {
    final defenders = team.players
        .where((p) => _isDefender(p.position) || _isGoalkeeper(p.position))
        .toList();
    final midfielders = team.players
        .where((p) => _isMidfielder(p.position))
        .toList();

    final double defenderAvg = defenders.isNotEmpty
        ? defenders.map((p) => p.rating.toDouble()).reduce((a, b) => a + b) /
              defenders.length
        : 50.0;

    final double midAvg = midfielders.isNotEmpty
        ? midfielders.map((p) => p.rating.toDouble()).reduce((a, b) => a + b) /
              midfielders.length
        : defenderAvg;

    // 70% defensores+portero + 30% mediocampistas.
    final double avgRating = defenders.isNotEmpty
        ? defenderAvg * 0.70 + midAvg * 0.30
        : midAvg * 0.65;

    final tacticBonus = _getTacticBonus(tactic, 'defense');
    return avgRating + tacticBonus;
  }

  /// Bonus según táctica y formación
  double _getTacticBonus(db.Tactic tactic, String area) {
    double bonus = 0.0;

    // FIX (fase 2): la pantalla de Tácticas guarda la mentalidad capitalizada
    // ('Ofensiva'/'Equilibrada'/'Defensiva') y la CPU la guarda en minúscula.
    // Sin normalizar, la mentalidad del USUARIO nunca matcheaba y sus +10/+5
    // de bonus no se aplicaban (ventaja oculta para la CPU).
    final mentalidad = tactic.mentalidad.toLowerCase();

    // Bonus por mentalidad
    switch (area) {
      case 'attack':
        if (mentalidad == 'ofensiva') bonus += 10;
        if (tactic.ritmo > 0.7) bonus += 5;
        break;
      case 'defense':
        if (mentalidad == 'defensiva') bonus += 10;
        if (tactic.presion > 0.7) bonus += 5;
        break;
      case 'midfield':
        if (mentalidad == 'equilibrada') bonus += 5;
        if (tactic.amplitud > 0.5) bonus += 3;
        break;
    }

    // Bonus por formación específica
    bonus += _getFormationBonus(tactic.formation, area);

    return bonus;
  }

  /// Bonus específico por formación
  double _getFormationBonus(String formation, String area) {
    double bonus = 0.0;

    // Formaciones ofensivas (bonus al ataque)
    final offensiveFormations = [
      '4-3-3',
      '4-3-3 Ofensivo',
      '3-4-3',
      '3-4-3 Ofensivo',
      '4-2-3-1 Ofensivo',
      '4-4-2 Ofensivo',
      '3-5-2 Ofensivo',
    ];

    // Formaciones defensivas (bonus a la defensa)
    final defensiveFormations = [
      '5-4-1',
      '4-3-3 Defensivo',
      '4-2-3-1 Defensivo',
      '4-4-2 Defensivo',
      '3-5-2 Defensivo',
      '3-4-3 Defensivo',
    ];

    // Formaciones equilibradas (bonus al medio campo)
    final balancedFormations = [
      '4-4-2',
      '4-2-3-1',
      '3-5-2',
      '3-2-4-1',
      '4-1-4-1',
    ];

    switch (area) {
      case 'attack':
        if (offensiveFormations.contains(formation)) {
          bonus += 8; // Bonus significativo para formaciones ofensivas
        } else if (defensiveFormations.contains(formation)) {
          bonus -= 3; // Penalty para formaciones defensivas en ataque
        }
        break;

      case 'defense':
        if (defensiveFormations.contains(formation)) {
          bonus += 8; // Bonus significativo para formaciones defensivas
        } else if (offensiveFormations.contains(formation)) {
          bonus -= 3; // Penalty para formaciones ofensivas en defensa
        }
        break;

      case 'midfield':
        if (balancedFormations.contains(formation)) {
          bonus += 6; // Bonus para formaciones equilibradas en medio campo
        } else if (offensiveFormations.contains(formation)) {
          bonus -= 2; // Penalty menor para ofensivas en medio campo
        } else if (defensiveFormations.contains(formation)) {
          bonus -= 2; // Penalty menor para defensivas en medio campo
        }
        break;
    }

    return bonus;
  }

  /// Genera número de ataques por equipo según posesión.
  /// Rango ampliado (5-17) y mayor sensibilidad a la diferencia de posesión
  /// para que los equipos dominantes tengan bastante más llegada.
  Map<String, int> generateAttackCount({
    required int homePossession,
    required int awayPossession,
  }) {
    // Base 5 + hasta 12 ataques adicionales según posesión → rango 5-17
    final homeAttacks = (5 + ((homePossession / 100) * 12)).round().clamp(
      5,
      17,
    );
    final awayAttacks = (5 + ((awayPossession / 100) * 12)).round().clamp(
      5,
      17,
    );

    return {'home': homeAttacks, 'away': awayAttacks};
  }

  /// Decide si ocurre un evento basado en probabilidad
  bool rollEvent(double probability) {
    return _random.nextDouble() < probability;
  }

  /// Selecciona jugador al azar de una posición
  db.Player selectRandomPlayer(List<db.Player> players, String positionStr) {
    // Manejo de lista vacía: retornar jugador genérico
    if (players.isEmpty) {
      return db.Player(
        id: 'default_player',
        teamId: '',
        name: 'Jugador Genérico',
        position: positionStr,
        rating: 50,
        age: 25,
        nationality: 'Unknown',
        salary: 1000,
        marketValue: 100000,
        currentForm: 5.0,
        potential: 60,
        fitnessLevel: 100,
        morale: 75,
        isHot: false,
        isFavourite: false,
        isYoungPlayer: false,
        isInjured: false,
        isSynced: false,
        isGrayscale: false,
        goals: 0,
        assists: 0,
        seasonGoals: 0, // SEASON-STATS-FIX (v11)
        seasonAssists: 0,
        appearances: 0,
        version: 1, // ✅ Versión inicial
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        isActive: true, // ✅ Soft Delete flag
      );
    }

    // Filtrar usando helpers que aceptan tanto español como inglés
    List<db.Player> filtered;
    switch (positionStr.toLowerCase()) {
      case 'delantero':
      case 'fwd':
      case 'forward':
        filtered = players.where((p) => _isForward(p.position)).toList();
        break;
      case 'medio':
      case 'mid':
      case 'midfielder':
        filtered = players.where((p) => _isMidfielder(p.position)).toList();
        break;
      case 'defensa':
      case 'def':
      case 'defender':
        filtered = players.where((p) => _isDefender(p.position)).toList();
        break;
      case 'portero':
      case 'gk':
      case 'goalkeeper':
        filtered = players.where((p) => _isGoalkeeper(p.position)).toList();
        break;
      default:
        filtered = [];
    }

    if (filtered.isNotEmpty) {
      return filtered[_random.nextInt(filtered.length)];
    }

    // Fallback: cualquier jugador de la lista
    return players[_random.nextInt(players.length)];
  }

  /// Actualiza momentum después de un evento
  double updateMomentum({
    required double currentMomentum,
    required String event,
    required String scoringSide,
  }) {
    double change = 0.0;

    switch (event) {
      case 'goal':
        change = scoringSide == 'home' ? 20.0 : -20.0;
        break;
      case 'yellowCard':
        change = scoringSide == 'home' ? -5.0 : 5.0;
        break;
      case 'redCard':
        change = scoringSide == 'home' ? -30.0 : 30.0;
        break;
      default:
        change = 0.0;
    }

    final newMomentum = currentMomentum + change;
    return newMomentum.clamp(-100.0, 100.0);
  }

  /// Genera minutos aleatorios para ataques (distribuidos en el partido)
  List<int> generateAttackMinutes(int count, int maxMinute) {
    // LOOP-FIX: los minutos son ÚNICOS (Set) dentro de [1, maxMinute]; pedir
    // count > maxMinute era un bucle infinito garantizado (el Set nunca
    // alcanzaría count elementos). Hoy generateAttackCount clampa a 17
    // ataques vs 45 minutos, pero la API queda blindada.
    final safeCount = count.clamp(0, maxMinute);
    final minutes = <int>{};
    while (minutes.length < safeCount) {
      minutes.add(1 + _random.nextInt(maxMinute));
    }
    return minutes.toList()..sort();
  }

  /// Calcula el rating promedio de un equipo
  double calculateTeamAverageRating(TeamWithPlayers team) {
    if (team.players.isEmpty) return 70.0;
    return team.players.map((p) => p.rating).reduce((a, b) => a + b) /
        team.players.length;
  }
}
