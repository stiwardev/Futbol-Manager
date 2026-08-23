import 'dart:math';
import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../ai/ai_manager.dart';
import '../concurrency/operation_lock.dart';
import '../logging/app_logger.dart';
import '../services/news_generator_service.dart';
import '../utils/transfer_windows.dart';

/// Gestor de IA para equipos CPU
///
/// Ejecuta decisiones automáticas para todos los equipos controlados por la CPU:
/// - Evaluación de plantilla y puntos débiles
/// - Decisiones de transferencias (compra/venta)
/// - Ajustes tácticos basados en rendimiento
/// - Rotación de jugadores según fatiga
///
/// Se ejecuta una vez por jornada de forma asíncrona para no bloquear la UI
class TeamAIManager {
  final DataManager _dataManager;
  // final AIManager _aiManager; // Reserved for future use
  final NewsGeneratorService _newsGenerator;
  // final Random _random = Random(); // Reserved for future use

  TeamAIManager({
    required DataManager dataManager,
    required AIManager aiManager, // Accepted but not stored
    required NewsGeneratorService newsGenerator,
  }) : _dataManager = dataManager,
       _newsGenerator = newsGenerator;

  /// Procesa todas las decisiones de IA para equipos CPU en esta jornada
  ///
  /// OPTIMIZADO: Precarga datos y usa Future.wait para paralelización
  Future<void> processAllCPUTeams({
    required int currentGameweek,
    required String? userTeamId,
  }) async {
    try {
      final stopwatch = Stopwatch()..start();

      final allTeams = await _dataManager.teamRepository.getAllTeamsAsList();
      final cpuTeams = allTeams.where((t) => t.id != userTeamId).toList();

      debugPrint('🤖 TeamAIManager: Procesando ${cpuTeams.length} equipos CPU');

      // ═════════════════════════════════════════════════════════════════════
      // PRECARGA: Cachear todos los datos necesarios ANTES de procesamiento
      // ═════════════════════════════════════════════════════════════════════

      final allPlayersMap = <String, List<db.Player>>{};

      // Obtener todos los jugadores de todos los equipos de una sola vez
      for (final team in cpuTeams) {
        try {
          final players = await _dataManager.playerRepository.getPlayersByTeam(
            team.id,
          );
          allPlayersMap[team.id] = players;
        } catch (e) {
          debugPrint('   ⚠️ Error cargando jugadores de ${team.name}: $e');
          allPlayersMap[team.id] = [];
        }
      }

      // Calcular fuerza promedio de la liga UNA SOLA VEZ
      double? cachedAverageStrength;
      try {
        cachedAverageStrength = allPlayersMap.values
            .map(
              (players) => players.isEmpty
                  ? 70.0
                  : players.fold<double>(0, (sum, p) => sum + p.rating) /
                        players.length,
            )
            .fold<double>(0, (sum, s) => sum + s);
        cachedAverageStrength = cachedAverageStrength / cpuTeams.length;
      } catch (e) {
        cachedAverageStrength = 70.0;
      }

      // ═════════════════════════════════════════════════════════════════════
      // PROCESAMIENTO PARALELIZADO
      // ═════════════════════════════════════════════════════════════════════

      final processingFutures = <Future<(int, int, int)>>[];

      for (final team in cpuTeams) {
        processingFutures.add(
          _processTeamAIDecisions(
            team,
            currentGameweek,
            allPlayersMap[team.id] ?? [],
            cachedAverageStrength,
          ),
        );
      }

      // Esperar a que TODAS las decisiones se procesen en paralelo
      final results = await Future.wait(processingFutures);

      int transferActions = 0;
      int tacticChanges = 0;
      int rotationActions = 0;

      for (final (transfers, tactics, rotations) in results) {
        transferActions += transfers;
        tacticChanges += tactics;
        rotationActions += rotations;
      }

      stopwatch.stop();
      debugPrint(
        '✅ TeamAIManager completado en ${stopwatch.elapsedMilliseconds}ms:',
      );
      debugPrint('   - Transferencias: $transferActions');
      debugPrint('   - Cambios tácticos: $tacticChanges');
      debugPrint('   - Rotaciones: $rotationActions');
    } catch (e, st) {
      debugPrint('❌ Error en TeamAIManager.processAllCPUTeams: $e');
      debugPrint('Stack: $st');
    }
  }

  /// Procesa decisiones de IA para un equipo específico
  /// Retorna (transferencias, tácticas, rotaciones)
  Future<(int, int, int)> _processTeamAIDecisions(
    db.Team team,
    int currentGameweek,
    List<db.Player> cachedPlayers,
    double leagueAverageStrength,
  ) async {
    try {
      int transfers = 0;
      int tactics = 0;
      int rotations = 0;

      // 1. Transferencias (solo en ventana de fichajes)
      if (_isTransferWindow(currentGameweek)) {
        transfers = await _processTransfers(
          team,
          currentGameweek,
          cachedPlayers,
        );
      }

      // 2. Ajustes tácticos (cada 2 jornadas, pero más rápido)
      if (currentGameweek % 2 == 0) {
        final changed = await _adjustTacticsFast(
          team,
          currentGameweek,
          cachedPlayers,
          leagueAverageStrength,
        );
        if (changed) tactics = 1;
      }

      // 3. Rotación de jugadores (cada jornada)
      rotations = await _rotateSquadFast(cachedPlayers);

      return (transfers, tactics, rotations);
    } catch (e) {
      debugPrint('   ⚠️ Error procesando ${team.name}: $e');
      return (0, 0, 0);
    }
  }

  // ════════════════════════════════════════════════════════════════════════════
  // EVALUACIÓN DE PLANTILLA - VERSIONES OPTIMIZADAS
  // ════════════════════════════════════════════════════════════════════════════

  /// Evalúa la calidad de la plantilla del equipo (versión rápida con datos precargados)
  Future<SquadEvaluation> _evaluateSquadFast(List<db.Player> players) async {
    if (players.isEmpty) {
      return SquadEvaluation(
        averageRating: 0,
        squadSize: 0,
        weakPositions: [],
        excessPlayers: [],
        needsStrengthening: true,
      );
    }

    // Calcular rating promedio
    final avgRating =
        players.map((p) => p.rating).reduce((a, b) => a + b) / players.length;

    // Analizar cobertura por posición
    final weakPositions = _identifyWeakPositions(players);

    // Identificar jugadores excedentes
    final excessPlayers = _identifyExcessPlayers(players);

    return SquadEvaluation(
      averageRating: avgRating,
      squadSize: players.length,
      weakPositions: weakPositions,
      excessPlayers: excessPlayers,
      needsStrengthening: avgRating < 70 || weakPositions.isNotEmpty,
    );
  }

  /// Identifica posiciones débiles que necesitan refuerzo
  List<String> _identifyWeakPositions(List<db.Player> players) {
    final weakPositions = <String>[];

    // Contar jugadores por posición normalizada
    final positionCounts = <String, List<db.Player>>{};
    for (final player in players) {
      final normalizedPos = _normalizePosition(player.position);
      positionCounts.putIfAbsent(normalizedPos, () => []).add(player);
    }

    // Requisitos mínimos por posición
    final requirements = {'GK': 2, 'DF': 6, 'MF': 6, 'FW': 4};

    // Identificar posiciones con pocos jugadores o bajo rating
    for (final entry in requirements.entries) {
      final position = entry.key;
      final minRequired = entry.value;
      final posPlayers = positionCounts[position] ?? [];

      if (posPlayers.length < minRequired) {
        weakPositions.add(position);
      } else {
        // Verificar calidad promedio
        final avgRating =
            posPlayers.map((p) => p.rating).reduce((a, b) => a + b) /
            posPlayers.length;
        if (avgRating < 68) {
          weakPositions.add(position);
        }
      }
    }

    return weakPositions;
  }

  /// Identifica jugadores excedentes (más de 25 en plantilla o bajo rendimiento)
  List<db.Player> _identifyExcessPlayers(List<db.Player> players) {
    final excess = <db.Player>[];

    // Si hay más de 25 jugadores, identificar candidatos a vender
    if (players.length > 25) {
      // Ordenar por rating y edad (preferir vender jugadores mayores y de bajo rating)
      final candidates = [...players];
      candidates.sort((a, b) {
        final ratingDiff = a.rating.compareTo(b.rating);
        if (ratingDiff != 0) return ratingDiff;
        return b.age.compareTo(a.age); // Más viejos primero
      });

      // Seleccionar los peores para vender
      final toRemove = players.length - 23; // Reducir a 23
      excess.addAll(candidates.take(toRemove));
    } else {
      // Identificar jugadores de muy bajo rendimiento
      for (final player in players) {
        if (player.rating < 60 && player.age > 32) {
          excess.add(player);
        }
      }
    }

    return excess;
  }

  // ════════════════════════════════════════════════════════════════════════════
  // TRANSFERENCIAS
  // ════════════════════════════════════════════════════════════════════════════

  /// Procesa transferencias para el equipo (compra y venta)
  /// OPTIMIZADO: Usa jugadores precargados en lugar de hacer nueva consulta
  Future<int> _processTransfers(
    db.Team team,
    int gameweek,
    List<db.Player> cachedPlayers,
  ) async {
    int actions = 0;

    // Evaluar plantilla con jugadores precargados
    final evaluation = await _evaluateSquadFast(cachedPlayers);
    final budget = team.budgetMillions;

    debugPrint(
      '   💰 ${team.name}: Budget ${budget}M, Rating ${evaluation.averageRating.toStringAsFixed(1)}',
    );

    // 1. Vender jugadores excedentes o de bajo rendimiento
    if (evaluation.excessPlayers.isNotEmpty) {
      for (final player in evaluation.excessPlayers.take(2)) {
        // Max 2 ventas por jornada
        final sold = await _sellPlayer(team, player);
        if (sold) actions++;
      }
    }

    // 2. Comprar jugadores si la plantilla necesita refuerzo
    if (evaluation.needsStrengthening && budget >= 10) {
      // Prioridad: posiciones débiles
      for (final position in evaluation.weakPositions.take(1)) {
        // Max 1 compra por jornada
        final bought = await _buyPlayer(
          team,
          position,
          budget,
          evaluation.averageRating,
        );
        if (bought) {
          actions++;
          break; // Solo una compra por jornada
        }
      }
    }

    return actions;
  }

  /// Intenta vender un jugador.
  ///
  /// F3-12-FIX: antes se acreditaba `salePrice` al presupuesto del vendedor
  /// aunque el jugador se fuese a agentes libres SIN comprador → cada venta IA
  /// imprimía dinero en la economía CPU (mínimo €1M por `_calculateSalePrice`).
  /// Ahora:
  /// 1. Se busca un club CPU real con presupuesto que quiera al jugador →
  ///    transferencia directa: el comprador paga y el vendedor cobra.
  /// 2. Si no hay comprador, el jugador se libera como agente libre y NO se
  ///    acredita importe alguno (el club solo ahorra su nómina).
  Future<bool> _sellPlayer(db.Team team, db.Player player) async {
    try {
      // LOAN-GUARD-FIX: no vender jugadores CEIDOS. Antes no se consultaban
      // préstamos activos: el club cedente vendía a un jugador que estaba
      // jugando en otro equipo, y la devolución de fin de temporada pisaba
      // la ficha del tercer club.
      try {
        final loans = await _dataManager.playerLoanRepository
            .getActiveLoansForPlayer(player.id);
        if (loans.isNotEmpty) {
          debugPrint(
            '   ⏭️ ${player.name} está cedido; venta cancelada',
          );
          return false;
        }
      } catch (e) {
        // Si la lectura falla, continuamos (comportamiento previo al fix).
        debugPrint('   ⚠️ Loan check failed (non-critical): $e');
      }

      final salePrice = _calculateSalePrice(player);
      final allTeams = await _dataManager.teamRepository.getAllTeamsAsList();

      String? userTeamId;
      try {
        userTeamId =
            (await _dataManager.gameStateRepository.getGameState())?.teamId;
      } catch (e) {
        // FIX-LOG: sin GameState la IA no puede excluir al equipo del usuario;
        // se continúa con el fallback (posible venta cruzada al usuario).
        AppLogger.warning(
          'team_ai_manager: no se pudo leer GameState para excluir al '
          'equipo del usuario de la venta: $e',
        );
      }

      db.Team? buyer;
      for (final candidate in allTeams) {
        if (candidate.id == team.id) continue;
        if (candidate.id == 'free_agent') continue;
        if (userTeamId != null && candidate.id == userTeamId) continue;

        final squad = await _dataManager.playerRepository.getPlayersByTeam(
          candidate.id,
        );
        if (squad.length >= 25) continue;
        if (candidate.budgetMillions < salePrice) continue;

        buyer = candidate;
        break;
      }

      if (buyer == null) {
        // Liberar sin ingreso: nadie paga por el jugador ahora mismo.
        debugPrint(
          '   📤 ${team.name} libera a ${player.name} (sin comprador, €0)',
        );
        // CONTRACT-FIX: terminar contrato activo (antes quedaba huérfano y
        // _restoreSalaries podía reutilizarlo).
        try {
          final contract = await _dataManager.contractRepository
              .getContractByPlayer(player.id);
          if (contract != null) {
            await _dataManager.contractRepository.terminateContract(
              contract.id,
            );
          }
        } catch (e) {
          debugPrint('   ⚠️ No se pudo terminar contrato: $e');
        }
        await _dataManager.playerRepository.updatePlayer(
          player.id,
          teamId: null,
          clearTeamId: true,
          transferStatus: 'available',
        );
        await _newsGenerator.generateFreeAgentNews(
          playerName: player.name,
          position: player.position,
          rating: player.rating,
          age: player.age,
        );
        return true;
      }

      debugPrint(
        '   📤 ${team.name} vende a ${player.name} a ${buyer.name} por ${salePrice}M',
      );

      // FIX-AUDIT-C1: `buyer` es nullable y Dart no lo promueve dentro del
      // closure (variable mutable capturada tras un await) → error de
      // compilación en las líneas que accedían a buyer.id / pasaban buyer.
      // Capturamos el valor ya verificado no-nulo en finales locales ANTES
      // del closure; los finales sí retienen la promoción de tipo.
      final db.Team buyerTeam = buyer;
      final buyerId = buyerTeam.id;

      // Transferencia real: deltas de presupuesto bajo lock + movimiento.
      await operationLock.acquire(
        'transfer_${buyerId}_${player.id}',
        () async {
          // BUDGET-RACE-FIX: re-validar presupuesto DENTRO del lock con
          // lectura fresca. El check de candidatos corre fuera y le siguen
          // varios awaits: dos ventas simultáneas al mismo comprador pasaban
          // ambos checks y debitaban concurrentemente → presupuestos
          // negativos. Si ya no alcanza, la venta se aborta.
          final freshBuyer = await _dataManager.teamRepository.getTeam(
            buyerId,
          );
          if (freshBuyer == null || freshBuyer.budgetMillions < salePrice) {
            debugPrint(
              '   ❌ ${buyerTeam.name} sin presupuesto para ${player.name} '
              '(venta concurrente); abortando',
            );
            throw StateError('budget_insufficient');
          }
          await _dataManager.teamRepository.adjustTeamBudget(buyerId, -salePrice);
          await _dataManager.teamRepository.adjustTeamBudget(team.id, salePrice);
          await _dataManager.playerRepository.updatePlayer(
            player.id,
            teamId: buyerId,
            transferStatus: 'completed',
          );

          final fromTeam = team;
          await _newsGenerator.generateTransferNews(
            player: player,
            fromTeam: fromTeam,
            toTeam: buyerTeam,
            transferFee: salePrice,
          );
        },
      );

      return true;
    } catch (e) {
      debugPrint('   ❌ Error vendiendo ${player.name}: $e');
      return false;
    }
  }

  /// Intenta comprar un jugador para una posición específica.
  ///
  /// F3-12b-FIX: este método terminaba en un `return false` incondicional
  /// ("simplificación") tras los guards — el flujo de compras de ESTE manager
  /// estaba amputado y solo confundía. Las compras CPU están centralizadas en
  /// `AITransferService.processAITransfers()` (cada 3 jornadas); aquí se
  /// documenta y se sale sin hacer nada.
  Future<bool> _buyPlayer(
    db.Team team,
    String position,
    int budget,
    double currentAvgRating,
  ) async {
    // Las compras IA viven en AITransferService (incluye scouting, puja y
    // personalidad). Este manager solo VENDE (exceso de plantilla).
    return false;
  }

  // ════════════════════════════════════════════════════════════════════════════
  // TÁCTICAS - VERSIÓN OPTIMIZADA
  // ════════════════════════════════════════════════════════════════════════════

  /// Ajusta tácticas de forma RÁPIDA sin consultas costosas a BD
  /// OPTIMIZADO: Usa datos precargados para evitar múltiples consultas
  Future<bool> _adjustTacticsFast(
    db.Team team,
    int gameweek,
    List<db.Player> cachedPlayers,
    double leagueAverageStrength,
  ) async {
    try {
      final gameState = await _dataManager.gameStateRepository.getGameState();
      if (gameState?.leagueId == null) return false;

      // Obtener rendimiento del equipo en la liga
      final leagueEntry = await _dataManager.leagueRepository
          .getTeamLeagueEntry(gameState!.leagueId!, team.id);

      if (leagueEntry == null) return false;

      // Calcular forma reciente (últimos 5 partidos)
      final recentForm = _calculateRecentForm(leagueEntry);

      // ═══ OPTIMIZACIÓN: Calcular fuerza del equipo desde datos cacheados
      final teamStrength = cachedPlayers.isEmpty
          ? 70.0
          : cachedPlayers.fold<double>(0, (sum, p) => sum + p.rating) /
                cachedPlayers.length;

      // Obtener táctica actual del equipo
      // R6-FIX: consulta directa por 'cpu_<teamId>'. Antes se filtraba sobre
      // getAllTactics() (que solo devuelve las tácticas del USUARIO) → nunca
      // encontraba la táctica CPU y creaba una nueva cada 2 jornadas (bloat).
      final teamTactic = await _dataManager.tacticsRepository
          .getTacticByTeamId(team.id);

      // ═══ DECISIÓN TÁCTICA SIMPLIFICADA (más rápida) ═══
      String newMentality;
      String newFormation;

      final relativeStrength = teamStrength / leagueAverageStrength;
      final position = leagueEntry.position;
      final formQuality = recentForm;

      // Lógica simplificada pero efectiva
      if (position <= 4) {
        newMentality = formQuality > 0.6 ? 'ofensiva' : 'equilibrada';
        newFormation = '4-3-3';
      } else if (position <= 10) {
        newMentality = formQuality > 0.5 ? 'equilibrada' : 'defensiva';
        newFormation = '4-4-2';
      } else {
        newMentality = relativeStrength < 0.9 ? 'defensiva' : 'equilibrada';
        newFormation = formQuality < 0.4 ? '4-5-1' : '4-4-2';
      }

      // Ajustes por forma extrema
      if (formQuality < 0.25) {
        newMentality = 'defensiva';
      } else if (formQuality > 0.75 && position <= 6) {
        newMentality = 'ofensiva';
      }

      // Actualizar si cambió
      if (teamTactic == null) {
        await _dataManager.tacticsRepository.createTactic(
          name: 'CPU ${team.name}',
          formation: newFormation,
          mentalidad: newMentality,
          presion: 0.5,
          amplitud: 0.5,
          ritmo: 0.5,
          isActive: true,
          // R6-FIX: la táctica CPU debe vivir bajo 'cpu_<teamId>', no bajo el
          // userId del usuario (antes: bloat de filas + CPU sin táctica real).
          ownerUserId: 'cpu_${team.id}',
        );
        debugPrint(
          '   ⚽ ${team.name}: Nueva táctica $newFormation - $newMentality',
        );
        return true;
      } else if (teamTactic.mentalidad != newMentality ||
          teamTactic.formation != newFormation) {
        await _dataManager.tacticsRepository.updateTactic(
          teamTactic.id,
          formation: newFormation,
          mentalidad: newMentality,
        );
        debugPrint(
          '   ⚽ ${team.name}: Táctica ajustada a $newFormation - $newMentality',
        );
        return true;
      }

      return false;
    } catch (e) {
      debugPrint('   ⚠️ Error ajustando tácticas de ${team.name}: $e');
      return false;
    }
  }

  // ════════════════════════════════════════════════════════════════════════════
  // ROTACIÓN DE PLANTILLA - VERSIÓN OPTIMIZADA
  // ════════════════════════════════════════════════════════════════════════════

  /// Rota jugadores basándose en fatiga (versión rápida con datos precargados)
  Future<int> _rotateSquadFast(List<db.Player> cachedPlayers) async {
    try {
      if (cachedPlayers.isEmpty) return 0;

      int rotations = 0;

      // Identificar jugadores con fatiga alta (fitness < 70)
      final fatigued = cachedPlayers
          .where((p) => (p.fitnessLevel ?? 100) < 70 && !p.isInjured)
          .toList();

      // Actualizar fitness de jugadores fatigados en paralelo
      final updateFutures = <Future>[];

      for (final player in fatigued) {
        final newFitness = min(100, (player.fitnessLevel ?? 70) + 15);
        updateFutures.add(
          _dataManager.playerRepository.updatePlayer(
            player.id,
            fitnessLevel: newFitness,
          ),
        );
        rotations++;
      }

      // Esperar a que todos los updates se completen en paralelo
      if (updateFutures.isNotEmpty) {
        await Future.wait(updateFutures);
      }

      return rotations;
    } catch (e) {
      debugPrint('   ⚠️ Error rotando plantilla: $e');
      return 0;
    }
  }

  // ════════════════════════════════════════════════════════════════════════════
  // UTILIDADES
  // ════════════════════════════════════════════════════════════════════════════

  /// Calcula la forma reciente del equipo (últimos partidos)
  double _calculateRecentForm(db.League entry) {
    // Form es un string tipo "WDLWW" (Win, Draw, Loss)
    final form = entry.form ?? '';
    if (form.isEmpty) return 0.5; // Neutral

    int points = 0;
    int matches = 0;

    for (final char in form.split('')) {
      matches++;
      if (char == 'W') {
        points += 3;
      } else if (char == 'D') {
        points += 1;
      }
    }

    if (matches == 0) return 0.5;

    // Normalizar a 0-1 (máximo 3 puntos por partido)
    return points / (matches * 3);
  }

  /// Determina si estamos en ventana de fichajes
  ///
  /// WINDOW-FIX: delega en el helper compartido [TransferWindows] (única
  /// fuente de verdad). Antes tenía SU PROPIA regla (verano 1-4, invierno
  /// 19-22) distinta de la del usuario y del resto del mercado: las ventas IA
  /// ocurrían en jornadas en que el mercado del usuario seguía cerrado.
  bool _isTransferWindow(int gameweek) => TransferWindows.isOpen(gameweek);

  /// Normaliza la posición del jugador a categorías principales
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

  /// Calcula el precio de venta de un jugador
  int _calculateSalePrice(db.Player player) {
    var basePrice = (player.marketValue / 1000000).round();

    // Ajustes por edad
    if (player.age > 30) {
      basePrice = (basePrice * 0.7).round();
    } else if (player.age < 24) {
      basePrice = (basePrice * 1.1).round();
    }

    // Ajustes por contrato
    if ((player.contractYearsRemaining ?? 3) < 1) {
      basePrice = (basePrice * 0.6).round();
    }

    // Ajustes por rendimiento
    if (player.rating < 65) {
      basePrice = (basePrice * 0.8).round();
    }

    return max(1, basePrice); // Mínimo 1M
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// MODELOS DE DATOS
// ══════════════════════════════════════════════════════════════════════════════

/// Evaluación de calidad de plantilla
class SquadEvaluation {
  final double averageRating;
  final int squadSize;
  final List<String> weakPositions;
  final List<db.Player> excessPlayers;
  final bool needsStrengthening;

  SquadEvaluation({
    required this.averageRating,
    required this.squadSize,
    required this.weakPositions,
    required this.excessPlayers,
    required this.needsStrengthening,
  });
}
