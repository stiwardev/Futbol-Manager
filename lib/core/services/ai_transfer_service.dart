import 'dart:math';
import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../ai/ai_manager.dart';
import '../logging/app_logger.dart';
import '../market/transfer_bidding_engine.dart';
import '../models/player_personality.dart';
import '../scouting/scouting_service.dart' as scout;
import 'news_generator_service.dart';
import 'interfaces.dart' hide ScoutingService;
import '../../core/concurrency/operation_lock.dart';

/// Service for managing AI team transfers
///
/// Executes autonomous transfer activities for CPU teams:
/// - Evaluates squad composition and identifies needs
/// - Scouts potential signings using scouting service
/// - Executes buy/sell transactions
/// - Maintains squad coherence across the league
///
/// This class implements [TransferService] interface for dependency injection.
///
/// ARCHITECTURE NOTES:
/// - Receives all dependencies via constructor
/// - ScoutingService is injected instead of created internally
/// - NewsGeneratorService provided for transfer announcements
/// - All methods document side effects for testing
///
/// USAGE:
/// ```dart
/// final transferService = AITransferService(
///   dataManager: dataManager,
///   newsGenerator: newsGeneratorService,
///   scoutingService: scoutingService,
/// );
/// await transferService.processAITransfers();
/// ```
class AITransferService implements TransferService {
  final DataManager _dataManager;
  final NewsGeneratorService _newsGenerator;
  final scout.ScoutingService _scoutingService;
  final Random _random = Random();

  /// LOAN-GUARD-FIX: ids de jugadores con préstamo activo, cacheado por
  /// búsqueda en [_findSuitablePlayers] (null = no se pudo leer; el guard se
  /// desactiva para no bloquear el mercado).
  Set<String>? _activeLoanPlayerIds;

  /// PERF-FIX: caché del mercado (pool de jugadores) válida durante UNA
  /// pasada de [processAITransfers]. Antes CADA necesidad de CADA equipo CPU
  /// disparaba un full-scan de la tabla players (limit 10000): con ~60
  /// equipos y hasta 5 necesidades eran cientos de scans por ventana.
  /// Ahora se carga 1 vez por jornada de ventana. Se invalida al inicio de
  /// cada pasada; las compras re-verifican al jugador con lectura fresca en
  /// [_executeBuyTransfer], así que no hay riesgo de datos obsoletos críticos.
  List<db.Player>? _marketPlayerPool;

  /// Creates a new AITransferService with dependency injection
  ///
  /// Parameters:
  /// - [dataManager]: Data manager for repository access
  /// - [newsGenerator]: Service for generating transfer news
  /// - [scoutingService]: Service for player scouting and evaluation
  AITransferService({
    required DataManager dataManager,
    required NewsGeneratorService newsGenerator,
    required scout.ScoutingService scoutingService,
  }) : _dataManager = dataManager,
       _newsGenerator = newsGenerator,
       _scoutingService = scoutingService {
    if (kDebugMode) {
      debugPrint('✓ AITransferService initialized with dependencies');
    }
  }

  /// Legacy constructor for backward compatibility
  ///
  /// DO NOT USE in new code. Use the named constructor above.
  /// This exists only to maintain compatibility.
  ///
  /// DEPRECATED: Will be removed in v2.0
  @Deprecated('Use AITransferService(dataManager: ...) constructor instead')
  factory AITransferService.legacy({
    required DataManager dataManager,
    required NewsGeneratorService newsGenerator,
  }) {
    return AITransferService(
      dataManager: dataManager,
      newsGenerator: newsGenerator,
      scoutingService: scout.ScoutingService(dataManager: dataManager),
    );
  }

  /// CRITICAL FIX P1.2: Parametrizable transfer probability
  /// Default 30%, but can be overridden for special events
  static const double defaultTransferProbability = 0.30;
  double _transferProbability = defaultTransferProbability;

  /// Set transfer probability (0.0 to 1.0 scale)
  /// Used for special transfer windows or events
  /// Example: 0.5 = 50% of teams attempt transfers per gameweek
  void setTransferProbability(double probability) {
    if (probability < 0.0 || probability > 1.0) {
      throw ArgumentError('Transfer probability must be between 0.0 and 1.0');
    }
    _transferProbability = probability;
    debugPrint(
      '🎯 Transfer probability updated: ${(_transferProbability * 100).toStringAsFixed(0)}%',
    );
  }

  /// Procesa todas las transferencias AI para una jornada
  @override
  Future<void> processAITransfers() async {
    try {
      // PERF-FIX: recargar el pool del mercado UNA vez por pasada; dentro de
      // la jornada todas las necesidades de todos los equipos reutilizan esta
      // instantánea en memoria.
      _marketPlayerPool = null;

      // Obtener equipos de la liga (excluyendo al usuario)
      final gameState = await _dataManager.gameStateRepository.getGameState();
      final userTeamId = gameState?.teamId;

      final allTeams = await _dataManager.teamRepository.getAllTeamsAsList();
      final cpuTeams = allTeams.where((team) => team.id != userTeamId).toList();

      debugPrint(
        '🤖 Procesando transferencias AI para ${cpuTeams.length} equipos (probabilidad: ${(_transferProbability * 100).toStringAsFixed(0)}%)',
      );

      int totalTransfers = 0;

      for (final team in cpuTeams) {
        try {
          // Solo procesar transferencias ocasionalmente (probabilidad parametrizable P1.2)
          if (_random.nextDouble() > _transferProbability) continue;

          final decisions = await _evaluateTeamTransfersInternal(team.id);

          for (final decision in decisions) {
            if (decision.type == 'buy') {
              final success = await _executeBuyTransfer(decision, team);
              if (success) totalTransfers++;
            }
          }
        } catch (e) {
          debugPrint(
            '   ❌ Error procesando transferencias para ${team.name}: $e',
          );
        }
      }

      debugPrint(
        '✅ Transferencias AI completadas: $totalTransfers contrataciones realizadas',
      );
    } catch (e) {
      debugPrint('❌ Error en processAITransfers: $e');
    }
  }

  /// Genera ofertas de equipos AI para jugadores DEL USUARIO.
  ///
  /// A diferencia de [processAITransfers], aquí el usuario es el VENDEDOR.
  /// Se crea un registro [TransferOffer] con offerType='incoming' y un mensaje
  /// en el buzón para que el usuario pueda aceptar o rechazar.
  Future<void> processAIOffersToUser() async {
    try {
      final gameState = await _dataManager.gameStateRepository.getGameState();
      final userTeamId = gameState?.teamId;
      if (userTeamId == null) return;

      final userTeam = await _dataManager.teamRepository.getTeam(userTeamId);
      if (userTeam == null) return;

      final userPlayers = await _dataManager.playerRepository.getPlayersByTeam(
        userTeamId,
      );
      if (userPlayers.isEmpty) return;

      // Solo seleccionar jugadores transferibles (rating > 60, no lesionados)
      // BAL-FIX: sin ofertas por jugadores de menos de €1M — el fee mínimo de
      // €1M haría que la IA pague hasta 10x su valor real.
      final transferable = userPlayers
          .where(
            (p) =>
                p.rating >= 60 &&
                !p.isInjured &&
                p.marketValue >= 1000000,
          )
          .toList();
      if (transferable.isEmpty) return;

      final allTeams = await _dataManager.teamRepository.getAllTeamsAsList();
      final cpuTeams = allTeams
          .where((t) => t.id != userTeamId && t.budgetMillions >= 10)
          .toList();
      if (cpuTeams.isEmpty) return;

      // 1-2 equipos AI hacen oferta por temporada/jornada
      final numOffers = 1 + (_random.nextDouble() < 0.3 ? 1 : 0);
      int created = 0;

      // Comprobar cuántas ofertas entrantes pendientes ya existen
      final existing = await _dataManager.transferOfferRepository
          .getIncomingOffers(userTeamId);
      final pendingCount = existing.where((o) => o.status == 'pending').length;
      if (pendingCount >= 3) return; // No acumular más de 3 pendientes

      cpuTeams.shuffle(_random);

      for (final buyingTeam in cpuTeams) {
        if (created >= numOffers) break;

        // 25% probabilidad de que este equipo haga oferta esta jornada
        if (_random.nextDouble() > 0.25) continue;

        // Buscar un jugador del usuario que le interese a este equipo
        final candidate = _findTargetPlayerForTeam(buyingTeam, transferable);
        if (candidate == null) continue;

        // Calcular monto de oferta (85-120% del valor de mercado) en MILLONES,
        // coherente con budgetMillions/fundsMillions del juego.
        // (marketValue está en euros, ej. 10.000.000 = €10M)
        final multiplier = 0.85 + _random.nextDouble() * 0.35;
        final offerAmount = ((candidate.marketValue * multiplier) / 1000000)
            .round()
            .clamp(1, 99999);

        // Presupuesto suficiente?
        if (buyingTeam.budgetMillions < offerAmount) continue;

        // Verificar que no haya ya una oferta pendiente de este equipo por este jugador
        final offersForPlayer = await _dataManager.transferOfferRepository
            .getOffersForPlayer(candidate.id);
        final alreadyOffered = offersForPlayer.any(
          (o) =>
              o.fromClubId == buyingTeam.id &&
              o.status == 'pending' &&
              o.offerType == 'incoming',
        );
        if (alreadyOffered) continue;

        // FIX-AUDIT-N1b: no generar ofertas por jugadores CEDIDOS. La oferta
        // podría aceptarse y venderse un jugador que está prestado en otro
        // club (mismo hueco que N1 en la vista, aquí del lado IA).
        try {
          final activeLoans = await _dataManager.playerLoanRepository
              .getActiveLoansForPlayer(candidate.id);
          if (activeLoans.isNotEmpty) continue;
        } catch (e) {
          // Si la consulta falla, mejor no ofrecer por este jugador.
          AppLogger.warning(
            'ai_transfer_service: préstamos de ${candidate.id} '
            'ilegibles, oferta omitida: $e',
          );
          continue;
        }

        // Crear registro de oferta entrante
        final offerId = await _dataManager.transferOfferRepository
            .createTransferOffer(
              playerId: candidate.id,
              fromClubId: buyingTeam.id,
              fromClubName: buyingTeam.name,
              toClubId: userTeamId,
              toClubName: userTeam.name,
              offerType: 'incoming',
              transferFee: offerAmount,
              proposedSalary: (candidate.salary * 1.15).round(),
            );

        // Crear mensaje en el buzón del usuario
        await _dataManager.messagesRepository.createMessage(
          messageType: 'transfer_offer',
          title: '${buyingTeam.name} quiere a ${candidate.name}',
          body:
              '${buyingTeam.name} ha presentado una oferta de €${offerAmount}M '
              'por ${candidate.name}. Tienes 3 jornadas para responder.',
          senderName: buyingTeam.name,
          senderClubId: buyingTeam.id,
          priority: 1,
          requiresResponse: true,
          relatedEntityId: offerId,
          amount: offerAmount,
        );

        debugPrint(
          '📩 Oferta entrante: ${buyingTeam.name} → ${candidate.name} (€${offerAmount}M)',
        );
        created++;
      }
    } catch (e) {
      debugPrint('❌ Error en processAIOffersToUser: $e');
    }
  }

  /// Encuentra el jugador del usuario más atractivo para el equipo comprador.
  db.Player? _findTargetPlayerForTeam(
    db.Team buyingTeam,
    List<db.Player> userPlayers,
  ) {
    if (userPlayers.isEmpty) return null;

    // Preferir jugadores con buen rating y dentro del presupuesto del comprador
    final affordable = userPlayers.where((p) {
      // marketValue en euros → convertir a millones para comparar con budget
      final estimatedFee = (p.marketValue * 0.9 / 1000000).round();
      return estimatedFee <= buyingTeam.budgetMillions;
    }).toList();

    if (affordable.isEmpty) return null;

    // Ordenar: equipos con mejor reputación buscan mejores jugadores
    affordable.sort((a, b) => b.rating.compareTo(a.rating));

    if (buyingTeam.reputation >= 75) {
      // Equipos grandes van a por los mejores
      return affordable.first;
    } else {
      // Equipos medianos van a por jugadores del tercio inferior de la plantilla
      final midIndex = (affordable.length * 0.5).round();
      final targets = affordable.skip(midIndex).toList();
      if (targets.isEmpty) return affordable.last;
      targets.shuffle(_random);
      return targets.first;
    }
  }

  /// Evalúa las necesidades de transferencia de un equipo
  @override
  Future<List<TransferDecision>> evaluateTeamTransfers(String teamId) async {
    return _evaluateTeamTransfersInternal(teamId);
  }

  /// Internal method for evaluating team transfers
  ///
  /// SMART AI IMPROVEMENTS:
  /// - Evaluates squad average age (prioritize youth if avg age > 30)
  /// - Considers league position (rebuild vs strengthen)
  /// - Analyzes weak positions (defense, midfield, attack)
  /// - Factor team objectives
  /// - Budget-aware decision making
  ///
  /// This is the actual implementation, separated to allow
  /// interface contract while maintaining existing internal logic.
  Future<List<TransferDecision>> _evaluateTeamTransfersInternal(
    String teamId,
  ) async {
    final decisions = <TransferDecision>[];

    // Obtener plantilla del equipo
    final teamPlayers = await _dataManager.playerRepository.getPlayersByTeam(
      teamId,
    );
    final team = await _dataManager.teamRepository.getTeam(teamId);
    if (team == null) return decisions;

    final budget = team.budgetMillions;

    // F3-13-FIX: tope de plantilla. Antes la IA fichaba sin límite (los
    // agentes libres costaban 0 y no había check de tamaño) → las plantillas
    // CPU crecían sin techo temporada tras temporada. El tope de 25 solo
    // existía en el _buyPlayer muerto de TeamAIManager.
    if (teamPlayers.length >= 28) {
      debugPrint(
        '   👥 ${team.name}: plantilla completa (${teamPlayers.length}/28), sin fichajes',
      );
      return decisions;
    }

    // ═══ NEW: Smart analysis of squad composition ═══
    final squadAnalysis = _analyzeSquadComposition(teamPlayers);
    final leaguePosition = await _getTeamLeaguePosition(teamId);

    debugPrint(
      '   📊 ${team.name}: Avg Age=${squadAnalysis.averageAge.toStringAsFixed(1)}, '
      'Defense Rating=${squadAnalysis.defenseRating.toStringAsFixed(1)}, '
      'Position=$leaguePosition',
    );

    // Analizar necesidades por posición con contexto inteligente
    final needs = _analyzePositionNeedsWithContext(
      teamPlayers,
      squadAnalysis,
      leaguePosition,
      budget,
    );

    // ═══ USE INJECTED SCOUTING SERVICE ═══
    final scoutSkill = _calculateTeamScoutSkill(team);

    // Buscar jugadores disponibles para cada necesidad
    for (final need in needs) {
      if (budget < 5) break; // No contratar si presupuesto muy bajo

      final candidates = await _findSuitablePlayers(
        position: need.position,
        maxBudget: (budget * 0.4).round(), // Máximo 40% del presupuesto
        excludeTeamId: teamId,
        minRating: need.minRating,
        preferYoung:
            squadAnalysis.averageAge > 30, // Prioritize youth if squad is old
      );

      // ═══ SCOUT PLAYERS USING INJECTED SERVICE ═══
      for (final candidate in candidates) {
        try {
          // Scout the player using injected service
          final scoutReport = await _scoutingService.scoutPlayer(
            playerId: candidate.id,
            scoutSkill: scoutSkill,
          );

          // Use estimated rating (not actual) for decision
          if (scoutReport.estimatedRating < need.minRating) {
            debugPrint(
              '   🔍 Scout report: ${candidate.name} not good enough (est. ${scoutReport.estimatedRating})',
            );
            continue;
          }

          // Use estimated market value
          final offerAmount = _calculateOfferAmount(candidate, team);

          decisions.add(
            TransferDecision(
              type: 'buy',
              playerId: candidate.id,
              amount: offerAmount,
              teamId: teamId,
            ),
          );

          // Solo una transferencia por equipo por vez
          break;
        } catch (e) {
          debugPrint(
            '   ⚠️ Scouting failed for ${candidate.name} (non-critical): $e',
          );
          // Fall back to direct evaluation
          final offerAmount = _calculateOfferAmount(candidate, team);
          decisions.add(
            TransferDecision(
              type: 'buy',
              playerId: candidate.id,
              amount: offerAmount,
              teamId: teamId,
            ),
          );
          break;
        }
      }

      if (decisions.isNotEmpty) break;
    }

    return decisions;
  }

  /// Normaliza la posición del jugador a categorías principales
  /// FIX: antes no se hacía toUpperCase() y los jugadores del seed guardan la
  /// posición en español en minúscula ('portero','defensa','medio','delantero'),
  /// así que TODOS se normalizaban como 'MF' (mediocampista): la IA no
  /// detectaba porteros/defensas/delanteros y compraba jugadores equivocados.
  String _normalizePosition(String position) {
    final pos = position.toUpperCase();
    if (pos.contains('GK') || pos.contains('PORTERO')) return 'GK';
    if (pos.contains('DF') ||
        pos.contains('CB') ||
        pos.contains('LB') ||
        pos.contains('RB') ||
        pos.contains('DEFENS')) {
      return 'DF';
    }
    if (pos.contains('MF') ||
        pos.contains('CM') ||
        pos.contains('CDM') ||
        pos.contains('CAM') ||
        pos.contains('MEDIO')) {
      return 'MF';
    }
    if (pos.contains('FW') ||
        pos.contains('ST') ||
        pos.contains('LW') ||
        pos.contains('RW') ||
        pos.contains('DELANTERO')) {
      return 'FW';
    }

    return 'MF'; // Default
  }

  // ═════════════════════════════════════════════════════════════════════════════
  // ═══ SMART AI ENHANCEMENTS ═══
  // ═════════════════════════════════════════════════════════════════════════════

  /// Analiza la composición inteligente de la plantilla
  /// Retorna metrics para tomar decisiones más informadas
  _SquadComposition _analyzeSquadComposition(List<db.Player> players) {
    if (players.isEmpty) {
      return _SquadComposition(
        averageAge: 0,
        defenseRating: 0,
        midfieldRating: 0,
        attackRating: 0,
      );
    }

    // Calcular edad promedio
    final averageAge =
        players.fold<double>(0, (sum, p) => sum + p.age) / players.length;

    // Calcular ratings por línea
    final defenseRatings = <double>[];
    final midfieldRatings = <double>[];
    final attackRatings = <double>[];

    for (final player in players) {
      final pos = _normalizePosition(player.position);
      if (pos == 'DF') {
        defenseRatings.add(player.rating.toDouble());
      } else if (pos == 'MF') {
        midfieldRatings.add(player.rating.toDouble());
      } else if (pos == 'FW') {
        attackRatings.add(player.rating.toDouble());
      }
    }

    final defenseRating = defenseRatings.isEmpty
        ? 0.0
        : defenseRatings.reduce((a, b) => a + b) / defenseRatings.length;
    final midfieldRating = midfieldRatings.isEmpty
        ? 0.0
        : midfieldRatings.reduce((a, b) => a + b) / midfieldRatings.length;
    final attackRating = attackRatings.isEmpty
        ? 0.0
        : attackRatings.reduce((a, b) => a + b) / attackRatings.length;

    return _SquadComposition(
      averageAge: averageAge,
      defenseRating: defenseRating,
      midfieldRating: midfieldRating,
      attackRating: attackRating,
    );
  }

  /// Obtiene la posición actual del equipo en la liga
  Future<int> _getTeamLeaguePosition(String teamId) async {
    try {
      final gameState = await _dataManager.gameStateRepository.getGameState();
      if (gameState?.leagueId == null) return 10; // Default to middle

      final leagueEntry = await _dataManager.leagueRepository
          .getTeamLeagueEntry(gameState!.leagueId!, teamId);

      return leagueEntry?.position ?? 10;
    } catch (e) {
      debugPrint('⚠️ Could not get league position: $e');
      return 10; // Default to middle
    }
  }

  /// Analiza necesidades de posición con contexto inteligente
  /// Considera: edad del equipo, posición en liga, ratings por línea
  List<PositionNeed> _analyzePositionNeedsWithContext(
    List<db.Player> players,
    _SquadComposition analysis,
    int leaguePosition,
    int budget,
  ) {
    final needs = <PositionNeed>[];

    // Contar jugadores por posición
    final positionCount = <String, List<db.Player>>{};
    for (final player in players) {
      final pos = _normalizePosition(player.position);
      positionCount.putIfAbsent(pos, () => []).add(player);
    }

    // Necesidades mínimas y ratings promedio por posición
    final requirements = {
      'GK': {'min': 2, 'desiredRating': 75},
      'DF': {'min': 6, 'desiredRating': 72},
      'MF': {'min': 6, 'desiredRating': 73},
      'FW': {'min': 4, 'desiredRating': 74},
    };

    // ═══ ADJUST REQUIREMENTS BASED ON LEAGUE POSITION ═══
    // Teams fighting relegation need immediate improvements
    if (leaguePosition > 16) {
      requirements['DF']!['desiredRating'] = 70; // Lower standard
      requirements['MF']!['desiredRating'] = 71;
      requirements['FW']!['desiredRating'] = 72;
    }
    // Teams competing for title want elite players
    else if (leaguePosition <= 4) {
      requirements['DF']!['desiredRating'] = 75;
      requirements['MF']!['desiredRating'] = 76;
      requirements['FW']!['desiredRating'] = 77;
    }

    for (final entry in requirements.entries) {
      final position = entry.key;
      final currentPlayers = positionCount[position] ?? [];
      final minRequired = entry.value['min'] as int;
      var desiredRating = entry.value['desiredRating'] as int;

      // ═══ SMART PRIORITY LOGIC ═══
      // Priority 1: Faltan jugadores en la posición (critical)
      if (currentPlayers.length < minRequired) {
        // Extra priority if squad is very young
        final priority = analysis.averageAge < 24 ? 4 : 5;
        needs.add(
          PositionNeed(
            position: position,
            priority: priority,
            minRating: desiredRating - 5,
          ),
        );
        continue;
      }

      // Priority 2: Posición débil necesita refuerzo
      final avgRating = currentPlayers.isNotEmpty
          ? currentPlayers.map((p) => p.rating).reduce((a, b) => a + b) /
                currentPlayers.length
          : 0.0;

      // ═══ WEAK POSITION DETECTION ═══
      // High priority for weak defense (especially bottom half teams)
      if (position == 'DF' && avgRating < desiredRating - 2) {
        if (leaguePosition > 10) {
          // Bottom half teams struggle most with weak defense
          needs.add(
            PositionNeed(
              position: position,
              priority: 5,
              minRating: desiredRating,
            ),
          );
          continue;
        }
      }

      // Standard improvement for sub-par positions
      if (avgRating < desiredRating) {
        needs.add(
          PositionNeed(
            position: position,
            priority: 3,
            minRating: desiredRating,
          ),
        );
      }

      // Priority 3: Age-based priorities
      // If squad is very old (>30), prioritize young replacements even in okay positions
      if (analysis.averageAge > 30 && avgRating >= desiredRating - 2) {
        // Only do this if we have budget and squad is older than 30
        if (budget > 20) {
          needs.add(
            PositionNeed(
              position: position,
              priority: 2,
              minRating:
                  desiredRating - 3, // Okay with slightly lower rating if young
            ),
          );
        }
      }
    }

    // Ordenar por prioridad
    needs.sort((a, b) => b.priority.compareTo(a.priority));

    return needs;
  }

  /// Encuentra jugadores adecuados para contratar
  Future<List<db.Player>> _findSuitablePlayers({
    required String position,
    required int maxBudget,
    required String excludeTeamId,
    required int minRating,
    bool preferYoung = false,
  }) async {
    // LOAN-GUARD-FIX: cachear los préstamos activos UNA vez por búsqueda
    // (una sola query en lugar de una por candidato).
    try {
      _activeLoanPlayerIds = {
        for (final l
            in await _dataManager.playerLoanRepository.getActiveLoans())
          l.playerId,
      };
    } catch (e) {
      // Sin préstamos legibles, no bloqueamos el mercado: solo perdemos el
      // guard (mismo comportamiento que antes del fix).
      _activeLoanPlayerIds = null;
    }

    // Obtener todos los jugadores de otros equipos
    // H1-FIX: sin el límite alto, la IA solo veía el top-100 por rating y los
    // equipos modestos no encontraban refuerzos asequibles.
    // PERF-FIX: reutilizar el pool cacheado de la pasada actual en vez de
    // repetir el full-scan por cada necesidad/equipo.
    final allPlayers = _marketPlayerPool ??=
        await _dataManager.playerRepository.getAllPlayers(
      limit: 10000,
    );

    // C5-FIX: la IA nunca debe comprar jugadores del equipo del usuario por
    // esta vía automática (antes podía "robar" a sus mejores jugadores sin
    // oferta y el dinero se acreditaba en budgetMillions, no en los fondos
    // que el usuario puede gastar). Las ventas del usuario solo deben
    // ocurrir vía ofertas entrantes (processAIOffersToUser).
    String? userTeamId;
    try {
      userTeamId =
          (await _dataManager.gameStateRepository.getGameState())?.teamId;
    } catch (e) {
      // FIX-LOG: sin GameState no se puede excluir al equipo del usuario de
      // las ventas automáticas IA; se continúa con el fallback.
      AppLogger.warning(
        'ai_transfer_service: no se pudo leer GameState (ventas IA): $e',
      );
    }

    final suitable = allPlayers.where((player) {
      // Excluir jugadores del mismo equipo
      if (player.teamId == excludeTeamId) return false;

      // Excluir jugadores del equipo del usuario
      if (userTeamId != null && player.teamId == userTeamId) return false;

      // F3-FIX: no perder slots de scouting con jugadores retirados (tras
      // B10 tienen teamId='free_agent' + transferStatus='retired' y la IA no
      // puede ficharlos de todos modos).
      if (player.transferStatus == 'retired') return false;

      // LOAN-GUARD-FIX: la IA no puede fichar a un jugador CEIDO. Antes no se
      // consultaban préstamos activos: el club cedente perdía al jugador en
      // la BD mientras la cesión seguía viva, y returnLoansEndingInSeason lo
      // devolvía luego "pisando" la ficha del tercer club.
      if (_activeLoanPlayerIds?.contains(player.id) ?? false) {
        return false;
      }

      // Filtrar por posición
      final playerPos = _normalizePosition(player.position);
      if (playerPos != position) return false;

      // Filtrar por rating
      if (player.rating < minRating) return false;

      // Filtrar por precio (maxBudget está en millones, marketValue en euros)
      if (player.marketValue > maxBudget * 1000000) return false;

      // BAL-FIX: sin compras por debajo de €1M de valor — el fee mínimo de
      // €1M convertiría cualquier jugador más barato en una sobrepuja.
      if (player.marketValue < 1000000) return false;

      // No contratar jugadores lesionados
      if (player.isInjured) return false;

      return true;
    }).toList();

    // Ordenar por rating y age según preferencia
    suitable.sort((a, b) {
      // Primary: rating descendente
      if (a.rating != b.rating) {
        return b.rating.compareTo(a.rating);
      }

      // Secondary: prefer youth if squad is old
      if (preferYoung) {
        return a.age.compareTo(b.age); // Younger first
      }

      return 0;
    });

    // Retornar top 5 candidatos
    return suitable.take(5).toList();
  }

  /// Calcula el monto de la oferta
  int _calculateOfferAmount(db.Player player, db.Team buyingTeam) {
    var offer = player.marketValue;

    // Ajustes por edad
    if (player.age < 25) {
      offer = (offer * 1.15).round(); // Jóvenes valen más
    } else if (player.age > 30) {
      offer = (offer * 0.85).round(); // Veteranos valen menos
    }

    // Ajustes por potencial
    final playerPotential = player.potential ?? player.rating;
    if (playerPotential > player.rating + 10) {
      offer = (offer * 1.2).round(); // Alto potencial
    }

    // Ajustes por reputación del equipo comprador
    if (buyingTeam.reputation > 80) {
      offer = (offer * 1.1).round(); // Equipos grandes pagan más
    }

    // Convertir de euros a millones (unidad usada por presupuestos y UI)
    final feeMillions = (offer / 1000000).round();
    return feeMillions < 1 ? 1 : feeMillions;
  }

  /// Ejecuta la transferencia de compra
  Future<bool> _executeBuyTransfer(
    TransferDecision decision,
    db.Team buyingTeam,
  ) async {
    try {
      final player = await _dataManager.playerRepository.getPlayer(
        decision.playerId,
      );
      if (player == null) return false;

      // F3-FIX: fichaje de agente libre. Antes se hacía
      // `getTeam(player.teamId)` y para los libres teamId='free_agent'
      // (sentinel; NO existe fila en la tabla teams) → getTeam devolvía null
      // → `return false` SILENCIOSO: la IA veía a los libres como candidatos
      // pero jamás completaba el fichaje (mercado congelado).
      final isFreeAgent = player.teamId == 'free_agent';

      db.Team? sellingTeam;
      if (!isFreeAgent) {
        sellingTeam = await _dataManager.teamRepository.getTeam(player.teamId);
        if (sellingTeam == null) return false;
      }

      // Los agentes libres no pagan fee de traspaso (no hay club vendedor).
      int transferFee = isFreeAgent ? 0 : decision.amount;

      // ═══ NEW: Check for bidding wars ═══
      // (solo entre clubes; un libre no genera puja por fee)
      if (!isFreeAgent) {
        try {
          final otherInterested = await _findOtherInterestedTeams(
            player.id,
            buyingTeam.id,
          );

          if (otherInterested.isNotEmpty) {
            // Start bidding war
            debugPrint('   🔥 BIDDING WAR for ${player.name}!');

            final biddingEngine = TransferBiddingEngine(
              dataManager: _dataManager,
            );
            final result = await biddingEngine.startBiddingWar(
              playerId: player.id,
              interestedTeamIds: [buyingTeam.id, ...otherInterested],
              // El engine trabaja en millones (igual que los presupuestos)
              basePrice: (player.marketValue / 1000000).round().clamp(1, 99999),
            );

            if (result != null && result.winningTeamId != buyingTeam.id) {
              debugPrint(
                '   ❌ ${buyingTeam.name} lost bidding for ${player.name}',
              );
              return false; // Lost the bid
            }

            // BID-FALLBACK-FIX: una puja SIN ganador (todos retiraron o
            // ningún club pasó el tope de entrada) ya NO aborta el fichaje
            // viable: continúa con el precio estándar evaluado antes de la
            // guerra. Antes `result == null` mataba la compra aquí.
            if (result != null) {
              transferFee = result.finalPrice;
              debugPrint('   ✅ ${buyingTeam.name} won with €${transferFee}M');
            } else {
              debugPrint(
                '   ⚠️ Puja sin ganador para ${player.name}; se continúa con precio estándar (€${transferFee}M)',
              );
            }
          }
        } catch (e) {
          debugPrint(
            '   ⚠️ Bidding engine failed (non-critical), using standard price: $e',
          );
          // Continue with original price
        }
      }

      // Verificar presupuesto
      if (buyingTeam.budgetMillions < transferFee) {
        debugPrint(
          '   ⚠️  ${buyingTeam.name} no tiene suficiente presupuesto para ${player.name}',
        );
        return false;
      }

      final sellerName = sellingTeam?.name ?? 'Agente Libre';
      debugPrint('   💰 Transferencia: ${player.name} ($transferFee M)');
      debugPrint('      $sellerName → ${buyingTeam.name}');

      // ═══ NEW: Check player personality for transfer acceptance ═══
      try {
        final personality = await _getPlayerPersonality(player.id);
        if (personality != null) {
          final acceptanceModifier = personality.getTransferAcceptanceModifier(
            offeringSalary: (player.salary * 1.2).round(),
            currentSalary: player.salary,
            offeringTeamReputation: buyingTeam.reputation,
            currentTeamReputation: sellingTeam?.reputation ?? 0,
          );

          // Loyal players may refuse
          if (acceptanceModifier < -15 && _random.nextDouble() < 0.4) {
            debugPrint(
              '   ❌ ${player.name} refuses transfer (loyal to $sellerName)',
            );
            return false;
          }

          // Ambitious players more likely to accept
          if (acceptanceModifier > 10) {
            debugPrint('   ✅ ${player.name} eager for move (ambitious)');
          }
        }
      } catch (e) {
        debugPrint('   ⚠️ Personality check failed (non-critical): $e');
      }

      // ⚠️ CRÍTICO: Envueltas en OperationLock para evitar race conditions
      await operationLock.acquire(
        'transfer_${buyingTeam.id}_${decision.playerId}',
        () async {
          // BUDGET-RACE-FIX: re-validar presupuesto DENTRO del lock con
          // lectura fresca. Antes el check (línea ~841) corría fuera, seguido
          // de varios awaits (personalidad/puja): dos compras simultáneas del
          // mismo comprador pasaban ambos checks y debitaban concurrentemente
          // → presupuestos negativos.
          final freshBuyer = await _dataManager.teamRepository.getTeam(
            buyingTeam.id,
          );
          if (freshBuyer == null ||
              freshBuyer.budgetMillions < transferFee) {
            debugPrint(
              '   ❌ ${buyingTeam.name} ya no tiene presupuesto para '
              '${player.name} (compra concurrente); abortando',
            );
            throw StateError('budget_insufficient');
          }

          // LOAN-GUARD-FIX (defensa en profundidad): por si el jugador fue
          // cedido entre scouting y ejecución.
          try {
            final loans = await _dataManager.playerLoanRepository
                .getActiveLoansForPlayer(player.id);
            if (loans.isNotEmpty) {
              debugPrint(
                '   ❌ ${player.name} está cedido; compra cancelada',
              );
              throw StateError('player_on_loan');
            }
          } on StateError {
            rethrow;
          } catch (e) {
            // Si la lectura de préstamos falla, continuamos (comportamiento
            // previo al fix).
            debugPrint('   ⚠️ Loan check failed (non-critical): $e');
          }

          // 1. Actualizar presupuestos.
          // F3-07-FIX: deltas dentro del lock de presupuesto (antes valores
          // absolutos con snapshots posiblemente obsoletos tras los awaits
          // del chequeo de personalidad → pisaban cambios concurrentes).
          await _dataManager.teamRepository.adjustTeamBudget(
            buyingTeam.id,
            -transferFee,
          );
          // El club vendedor solo cobra si existe (no en fichajes libres).
          if (!isFreeAgent) {
            await _dataManager.teamRepository.adjustTeamBudget(
              sellingTeam!.id,
              transferFee,
            );
          }

          // 2. Transferir jugador al nuevo equipo
          await _dataManager.playerRepository.updatePlayer(
            player.id,
            teamId: buyingTeam.id,
            transferStatus: 'completed',
          );

          // 3. Generar noticia de transferencia.
          // Para libres se usa un Team sintético 'Agente Libre' (igual que en
          // team_ai_manager) porque generateTransferNews exige un fromTeam.
          final fromTeam =
              sellingTeam ??
              db.Team(
                id: 'free_agent',
                name: 'Agente Libre',
                shortName: 'Libre',
                leagueId: null,
                stadiumName: null,
                city: null,
                country: null,
                reputation: 0,
                budgetMillions: 0,
                version: 1, // ✅ Versión inicial
                createdAt: DateTime.now(),
                isActive: true, // ✅ Soft Delete flag
              );
          await _newsGenerator.generateTransferNews(
            player: player,
            fromTeam: fromTeam,
            toTeam: buyingTeam,
            transferFee: transferFee,
          );
        },
      );

      return true;
    } catch (e) {
      debugPrint('   ❌ Error ejecutando transferencia: $e');
      return false;
    }
  }

  // ═════ HELPER: Get Player Personality ═════
  Future<PlayerPersonality?> _getPlayerPersonality(String playerId) async {
    try {
      final db = _dataManager.database;
      final result = await (db.select(
        db.playerPersonalities,
      )..where((tbl) => tbl.playerId.equals(playerId))).getSingleOrNull();

      if (result == null) return null;

      return PlayerPersonality.fromJson(result.traitsJson);
    } catch (e) {
      debugPrint('⚠️ Failed to get personality: $e');
      return null;
    }
  }

  // ═════ HELPER: Find other teams interested in same player ═════
  Future<List<String>> _findOtherInterestedTeams(
    String playerId,
    String excludeTeamId,
  ) async {
    // Simple implementation: random chance another team is interested
    final interested = <String>[];
    final allTeams = await _dataManager.teamRepository.getAllTeamsAsList();

    // F9-FIX: excluir también al equipo del usuario de la guerra de pujas.
    // Antes, el equipo del usuario podía "ganar" una puja por un jugador que
    // nunca pujó: el engine le debitaba budgetMillions (no fundsMillions) y
    // movía al jugador sin consentimiento.
    String? userTeamId;
    try {
      userTeamId =
          (await _dataManager.gameStateRepository.getGameState())?.teamId;
    } catch (e) {
      // FIX-LOG: sin GameState no se puede excluir al usuario de la guerra
      // de pujas (riesgo F9); se continúa con el resto de equipos.
      AppLogger.warning(
        'ai_transfer_service: no se pudo leer GameState (guerra pujas): $e',
      );
    }

    for (final team in allTeams) {
      if (team.id == excludeTeamId) continue;
      if (userTeamId != null && team.id == userTeamId) continue;

      // 20% chance another team is interested
      if (_random.nextDouble() < 0.2) {
        interested.add(team.id);
        if (interested.length >= 3) {
          break; // Max 4 teams total (including buyer)
        }
      }
    }

    return interested;
  }

  // ═════ HELPER: Calculate team's scout skill level ═════
  int _calculateTeamScoutSkill(db.Team? team) {
    if (team == null) return 50;

    // Better reputation = better scouts
    final reputation = team.reputation;
    if (reputation >= 80) return 85; // Elite scouts
    if (reputation >= 60) return 70; // Good scouts
    if (reputation >= 40) return 55; // Average scouts
    return 40; // Poor scouts
  }
}

/// Necesidad de posición para un equipo
class PositionNeed {
  final String position;
  final int priority; // 1-5, siendo 5 la más urgente
  final int minRating;

  PositionNeed({
    required this.position,
    required this.priority,
    required this.minRating,
  });
}

// ════════════════════════════════════════════════════════════════════════════════
// SMART AI DATA MODELS
// ════════════════════════════════════════════════════════════════════════════════

/// Representa composición inteligente de la plantilla
class _SquadComposition {
  final double averageAge;
  final double defenseRating;
  final double midfieldRating;
  final double attackRating;

  _SquadComposition({
    required this.averageAge,
    required this.defenseRating,
    required this.midfieldRating,
    required this.attackRating,
  });

  double get avgLineRating =>
      (defenseRating + midfieldRating + attackRating) / 3;
}
