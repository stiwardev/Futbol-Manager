import 'dart:math';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../engine/models/match_state.dart';
import '../engine/models/team_with_players.dart';

/// Inteligencia Artificial para equipos CPU
/// Gestiona decisiones automáticas de equipos controlados por la IA
class AIManager {
  final DataManager _dataManager;
  final Random _random = Random();

  AIManager(this._dataManager);

  /// FIX-AUDIT-AI: normaliza posiciones (español/inglés/códigos FIFA) a los
  /// cuatro grupos canónicos usados por las necesidades y el XI óptimo.
  /// Antes se comparaba el crudo de BD ('GK','CB','ST'…) contra claves
  /// españolas ('portero','defensa'…) → necesidades SIEMPRE sin cubrir y
  /// XI óptimo SIEMPRE vacío.
  static String normalizePosition(String position) {
    switch (position.toLowerCase().trim()) {
      case 'gk':
      case 'goalkeeper':
      case 'portero':
        return 'portero';
      case 'cb':
      case 'lcb':
      case 'rcb':
      case 'lb':
      case 'rb':
      case 'lwb':
      case 'rwb':
      case 'sw':
      case 'defensa':
        return 'defensa';
      case 'cdm':
      case 'cm':
      case 'cam':
      case 'dm':
      case 'lm':
      case 'rm':
      case 'amf':
      case 'dmf':
      case 'medio':
        return 'medio';
      case 'st':
      case 'cf':
      case 'ss':
      case 'lw':
      case 'rw':
      case 'fw':
      case 'delantero':
        return 'delantero';
      default:
        return position.toLowerCase().trim();
    }
  }

  /// Evalúa el mercado de transferencias y toma decisiones
  Future<List<TransferDecision>> evaluateTransferMarket(String teamId) async {
    final decisions = <TransferDecision>[];

    // Obtener datos del equipo
    final team = await _dataManager.teamRepository.getTeamWithPlayers(
      teamId,
      _dataManager.playerRepository,
    );
    if (team == null) return decisions;

    // Obtener el presupuesto del equipo desde la base de datos
    final teamData = await _dataManager.teamRepository.getTeam(teamId);
    final budget = teamData?.budgetMillions ?? 50;

    // Analizar necesidades del equipo
    final needs = _analyzeTeamNeeds(team);

    // Buscar jugadores disponibles que encajen
    for (final need in needs) {
      final candidates = await _findTransferCandidates(need, budget, teamId);

      for (final candidate in candidates) {
        if (_shouldMakeOffer(candidate, need, budget, team)) {
          final offer = _calculateTransferOffer(candidate, team);
          decisions.add(
            TransferDecision(
              type: 'buy',
              playerId: candidate.id.toString(),
              amount: offer,
              teamId: teamId,
            ),
          );
        }
      }
    }

    // Considerar ventas de jugadores excedentes
    final playersToSell = await _identifyPlayersToSell(team, budget);
    for (final player in playersToSell) {
      final salePrice = _calculateSalePrice(player, team);
      decisions.add(
        TransferDecision(
          type: 'sell',
          playerId: player.id.toString(),
          amount: salePrice,
          teamId: teamId,
        ),
      );
    }

    return decisions;
  }

  /// Selecciona la alineación óptima para un partido
  Future<TeamLineup> selectOptimalLineup(
    String teamId,
    String opponentId,
    String tacticId,
  ) async {
    final team = await _dataManager.teamRepository.getTeamWithPlayers(
      teamId,
      _dataManager.playerRepository,
    );
    if (team == null) throw Exception('Team not found');

    // Obtener táctica
    final tactics = await _dataManager.tacticsRepository.getAllTactics();
    final tactic = tactics.firstWhere(
      (t) => t.id == tacticId,
      orElse: () => _createDefaultTactic(teamId),
    );

    // Calcular ratings por posición
    final positionRatings = _calculatePositionRatings(team.players);

    // Seleccionar mejores jugadores por posición
    final lineup = _selectBestPlayers(
      team.players,
      positionRatings,
      tactic.formation,
    );

    // Considerar forma física y moral
    final adjustedLineup = await _adjustForFormAndMorale(lineup, teamId);

    return TeamLineup(
      teamId: teamId,
      players: adjustedLineup,
      formation: tactic.formation,
      tacticId: tacticId,
    );
  }

  /// Decide cambios tácticos durante el partido
  ///
  /// SMART IN-MATCH ADJUSTMENTS:
  /// - Defensive when playing stronger teams (+ more aggressive in 2nd half if losing)
  /// - Attacking when losing (especially after 60 minutes)
  /// - Balanced when equal
  /// - Protect lead when winning (especially in final minutes)
  TacticDecision decideTacticChange(MatchState state, String teamId) {
    final isHomeTeam = teamId == state.homeTeam.team.id;
    final currentTeam = isHomeTeam ? state.homeTeam : state.awayTeam;
    final opponentTeam = isHomeTeam ? state.awayTeam : state.homeTeam;

    final currentScore = isHomeTeam ? state.homeScore : state.awayScore;
    final opponentScore = isHomeTeam ? state.awayScore : state.homeScore;

    final currentMinute = state.currentMinute;

    // ═══ SMART ANALYSIS ═══
    // Calculate team strength difference
    final currentTeamStrength = currentTeam.players.isEmpty
        ? 70.0
        : currentTeam.players.fold<double>(0, (sum, p) => sum + p.rating) /
              currentTeam.players.length;

    final opponentStrength = opponentTeam.players.isEmpty
        ? 70.0
        : opponentTeam.players.fold<double>(0, (sum, p) => sum + p.rating) /
              opponentTeam.players.length;

    final strengthDiff = currentTeamStrength - opponentStrength;
    final isWeaker = strengthDiff < -3; // More than 3 points weaker
    final isStronger = strengthDiff > 3; // More than 3 points stronger

    // ═══ TACTICAL DECISION TREE ═══

    // SCENARIO 1: Losing situation (primary focus)
    if (currentScore < opponentScore) {
      // Critical: Need to score
      if (currentMinute > 60) {
        // In 2nd half and losing - aggressive push
        if (currentMinute > 75) {
          // Very late - all-in attack
          return TacticDecision(
            changeTactic: true,
            newMentality: 'ofensiva',
            reason:
                'Perdiendo tarde en el partido - necesitamos remontar (Minuto $currentMinute)',
          );
        } else {
          // Early 2nd half - transition to attacking
          return TacticDecision(
            changeTactic: true,
            newMentality: 'ofensiva',
            reason:
                'Perdiendo en 2º tiempo - cambio a ataque (Minuto $currentMinute)',
          );
        }
      } else if (currentMinute > 40) {
        // End of 1st half, already losing - prepare for 2nd half attack
        return TacticDecision(
          changeTactic: true,
          newMentality: 'equilibrada',
          reason: 'Perdiendo - equilibrar para preparar remontada en 2º tiempo',
        );
      }
    }
    // SCENARIO 2: Drawing situation
    else if (currentScore == opponentScore) {
      // Balanced needed - depends on context
      if (isWeaker) {
        // Weaker team - defend the draw
        if (currentMinute > 60) {
          return TacticDecision(
            changeTactic: true,
            newMentality: 'defensiva',
            reason:
                'Empatados contra equipo superior - defender resultado (${(strengthDiff).toStringAsFixed(1)} rating)',
          );
        }
      } else if (isStronger && currentMinute > 70) {
        // Stronger team - try to win
        return TacticDecision(
          changeTactic: true,
          newMentality: 'ofensiva',
          reason:
              'Empatados contra equipo inferior - presionar para ganar (${(strengthDiff).toStringAsFixed(1)} rating)',
        );
      }
    }
    // SCENARIO 3: Winning situation
    else if (currentScore > opponentScore) {
      // Protect the lead
      if (currentMinute > 70) {
        // Late in match - consolidate
        return TacticDecision(
          changeTactic: true,
          newMentality: 'defensiva',
          reason:
              'Ganando - consolidar ventaja en tramo final (Minuto $currentMinute)',
        );
      } else if (currentMinute > 60 && isWeaker) {
        // 2nd half + we\'re weaker team = be more conservative
        return TacticDecision(
          changeTactic: true,
          newMentality:
              'equilibrada', // Slightly less aggressive than we might be
          reason:
              'Ganando pero contra equipo superior - mantener ventaja con cuidado',
        );
      }
    }

    // SCENARIO 4: No change needed
    return TacticDecision(changeTactic: false);
  }

  // ── Métodos auxiliares ─────────────────────────────────────────────────────

  List<PositionNeed> _analyzeTeamNeeds(TeamWithPlayers team) {
    final needs = <PositionNeed>[];
    final positionCount = <String, int>{};

    // Contar jugadores por posición (normalizada — FIX-AUDIT-AI)
    for (final player in team.players) {
      final pos = normalizePosition(player.position);
      positionCount[pos] = (positionCount[pos] ?? 0) + 1;
    }

    // Definir necesidades mínimas
    final minPlayers = {'portero': 2, 'defensa': 4, 'medio': 4, 'delantero': 2};

    for (final entry in minPlayers.entries) {
      final current = positionCount[entry.key] ?? 0;
      if (current < entry.value) {
        needs.add(
          PositionNeed(
            position: entry.key,
            priority: (entry.value - current) * 2,
            maxBudget: 50, // millones
          ),
        );
      }
    }

    // Buscar reemplazos para jugadores lesionados o de baja forma
    for (final player in team.players) {
      if (player.isInjured || (player.rating < 70)) {
        final pos = normalizePosition(player.position);
        needs.add(
          PositionNeed(
            position: pos,
            priority: player.isInjured ? 3 : 1,
            maxBudget: 30,
          ),
        );
      }
    }

    return needs;
  }

  Future<List<db.Player>> _findTransferCandidates(
    PositionNeed need,
    int budget,
    String teamId,
  ) async {
    // Buscar en mercado (jugadores disponibles)
    final availablePlayers = await _dataManager.playerRepository
        .getAvailablePlayers();

    return availablePlayers.where((player) {
      final pos = normalizePosition(player.position);
      // marketValue en euros, maxBudget en millones
      return pos == need.position &&
          player.marketValue <= need.maxBudget * 1000000 &&
          player.teamId != teamId; // No contratar de tu propio equipo
    }).toList();
  }

  bool _shouldMakeOffer(
    db.Player player,
    PositionNeed need,
    int budget,
    TeamWithPlayers team,
  ) {
    // Lógica de decisión de oferta
    if (team.players.isEmpty) return false;
    final teamStrength =
        team.players.map((p) => p.rating).reduce((a, b) => a + b) /
        team.players.length;
    final improvement = player.rating - teamStrength;

    // Hacer oferta si mejora el equipo significativamente
    // (marketValue en euros, budget en millones → máx. 30% del presupuesto)
    return improvement > 5 &&
        player.marketValue <= (budget * 0.3 * 1000000).round();
  }

  int _calculateTransferOffer(db.Player player, TeamWithPlayers team) {
    // Oferta basada en valor de mercado, edad, potencial
    var baseOffer = player.marketValue;

    // Ajustes
    if (player.age < 25) {
      baseOffer = (baseOffer * 1.2).round(); // Jóvenes valen más
    }
    if (player.rating > 80) {
      baseOffer = (baseOffer * 1.1).round(); // Alta calidad
    }

    // No ofrecer más del 80% del valor de mercado inicialmente
    final offerEuros = (baseOffer * 0.8).round();

    // Convertir a millones (unidad del contrato TransferDecision)
    final feeMillions = (offerEuros / 1000000).round();
    return feeMillions < 1 ? 1 : feeMillions;
  }

  Future<List<db.Player>> _identifyPlayersToSell(
    TeamWithPlayers team,
    int budget,
  ) async {
    final toSell = <db.Player>[];

    // Vender jugadores excedentes o de bajo rendimiento
    for (final player in team.players) {
      final isExcedent = _isPlayerExcedent(player, team);
      final isLowPerformance = player.rating < 65;
      final needsMoney = budget < 20; // Si presupuesto bajo, vender

      if ((isExcedent || isLowPerformance) &&
          (needsMoney || _random.nextDouble() < 0.3)) {
        toSell.add(player);
      }
    }

    return toSell;
  }

  bool _isPlayerExcedent(db.Player player, TeamWithPlayers team) {
    final pos = normalizePosition(player.position);
    final positionPlayers = team.players.where(
      (p) => normalizePosition(p.position) == pos,
    );
    final sortedByRating = positionPlayers.toList()
      ..sort((a, b) => b.rating.compareTo(a.rating));

    // Si no está entre los mejores 3 de su posición, podría ser excedente
    return sortedByRating.indexOf(player) > 2;
  }

  int _calculateSalePrice(db.Player player, TeamWithPlayers team) {
    var basePrice = player.marketValue;

    // Ajustes por edad y contrato
    if (player.age > 30) {
      basePrice = (basePrice * 0.7).round();
    }
    if ((player.contractYearsRemaining ?? 0) < 1) {
      basePrice = (basePrice * 0.8).round();
    }

    // Convertir a millones (unidad del contrato TransferDecision)
    final feeMillions = (basePrice / 1000000).round();
    return feeMillions < 1 ? 1 : feeMillions;
  }

  Map<String, List<db.Player>> _calculatePositionRatings(
    List<db.Player> players,
  ) {
    final ratings = <String, List<db.Player>>{};

    for (final player in players) {
      final pos = normalizePosition(player.position);
      ratings.putIfAbsent(pos, () => []).add(player);
    }

    // Ordenar por rating dentro de cada posición
    for (final pos in ratings.keys) {
      ratings[pos]!.sort((a, b) => b.rating.compareTo(a.rating));
    }

    return ratings;
  }

  List<db.Player> _selectBestPlayers(
    List<db.Player> players,
    Map<String, List<db.Player>> positionRatings,
    String formation,
  ) {
    final lineup = <db.Player>[];

    // Formaciones comunes: 4-3-3, 4-4-2, 3-5-2, etc.
    final formationSlots = _getFormationSlots(formation);

    // FIX-AUDIT-AI: expandir slot.count (antes se añadía UN solo jugador por
    // slot → el "XI óptimo" devolvía 4 jugadores). Relleno final con los
    // mejores restantes si alguna posición no tiene candidatos.
    for (final slot in formationSlots) {
      final candidates = positionRatings[slot.position] ?? [];
      var taken = 0;
      for (final candidate in candidates) {
        if (taken >= slot.count) break;
        if (!lineup.contains(candidate)) {
          lineup.add(candidate);
          taken++;
        }
      }
    }

    // Relleno: mejores jugadores aún no alineados hasta completar 11.
    if (lineup.length < 11) {
      final remaining = players
          .where((p) => !lineup.contains(p))
          .toList()
        ..sort((a, b) => b.rating.compareTo(a.rating));
      for (final p in remaining) {
        if (lineup.length >= 11) break;
        lineup.add(p);
      }
    }

    return lineup.take(11).toList(); // Máximo 11 titulares
  }

  Future<List<db.Player>> _adjustForFormAndMorale(
    List<db.Player> lineup,
    String teamId,
  ) async {
    // Obtener moral del equipo
    final morale = await _dataManager.moraleRepository.getTeamMorale(teamId);

    // Ajustar lineup basado en forma y moral
    if (morale != null && morale.overallMorale < 60) {
      // Si moral baja, preferir jugadores con buena forma individual
      lineup.sort((a, b) {
        final aForm = a.currentForm;
        final bForm = b.currentForm;
        return bForm.compareTo(aForm);
      });
    }

    return lineup;
  }

  List<FormationSlot> _getFormationSlots(String formation) {
    switch (formation) {
      case '4-3-3':
        return [
          FormationSlot('portero', 1),
          FormationSlot('defensa', 4),
          FormationSlot('medio', 3),
          FormationSlot('delantero', 3),
        ];
      case '4-4-2':
        return [
          FormationSlot('portero', 1),
          FormationSlot('defensa', 4),
          FormationSlot('medio', 4),
          FormationSlot('delantero', 2),
        ];
      case '3-5-2':
        return [
          FormationSlot('portero', 1),
          FormationSlot('defensa', 3),
          FormationSlot('medio', 5),
          FormationSlot('delantero', 2),
        ];
      default:
        return [
          FormationSlot('portero', 1),
          FormationSlot('defensa', 4),
          FormationSlot('medio', 4),
          FormationSlot('delantero', 2),
        ];
    }
  }

  db.Tactic _createDefaultTactic(String teamId) {
    return db.Tactic(
      id: 'cpu_default_$teamId',
      userId: 'cpu',
      name: 'Táctica CPU',
      formation: '4-3-3',
      mentalidad: 'equilibrada',
      presion: 0.5,
      amplitud: 0.5,
      ritmo: 0.5,
      isActive: true,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      isSynced: false,
    );
  }
}

// ── Modelos auxiliares ─────────────────────────────────────────────────────

class PositionNeed {
  final String position;
  final int priority; // 1-5, donde 5 es más urgente
  final int maxBudget; // en millones

  PositionNeed({
    required this.position,
    required this.priority,
    required this.maxBudget,
  });
}

class TransferDecision {
  final String type; // 'buy' or 'sell'
  final String playerId;
  final int amount; // en millones
  final String teamId;

  TransferDecision({
    required this.type,
    required this.playerId,
    required this.amount,
    required this.teamId,
  });
}

class TeamLineup {
  final String teamId;
  final List<db.Player> players;
  final String formation;
  final String tacticId;

  TeamLineup({
    required this.teamId,
    required this.players,
    required this.formation,
    required this.tacticId,
  });
}

class TacticDecision {
  final bool changeTactic;
  final String? newMentality;
  final String? reason;

  TacticDecision({required this.changeTactic, this.newMentality, this.reason});
}

class FormationSlot {
  final String position;
  final int count;

  FormationSlot(this.position, this.count);
}
