import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../team/team_morale_service.dart';
import 'match_calculator.dart';
import 'models/match_state.dart';
import 'models/match_result.dart';
import 'models/match_event.dart';
import 'models/team_with_players.dart';
import '../services/interfaces.dart';
import '../utils/lineup_helper.dart';

/// Motor de simulación de partidos
///
/// Simulates football matches minute-by-minute with:
/// - Team tactics and player statistics
/// - Realistic match momentum and events
/// - Morale and fatigue effects
/// - Extra time and injury time
///
/// This class implements [MatchService] interface for dependency injection.
///
/// ARCHITECTURE NOTES:
/// - Receives MatchCalculator via constructor (DI friendly)
/// - Optionally receives TeamMoraleService for morale calculations
/// - No longer creates dependencies internally
/// - All methods document their side effects for testing
///
/// USAGE:
/// ```dart
/// final engine = MatchEngine(
///   calculator: matchCalculator,
///   dataManager: dataManager,
///   moraleService: teamMoraleService,
/// );
/// final result = await engine.simulateMatch(
///   matchId: 'match123',
///   homeTeam: homeTeam,
///   awayTeam: awayTeam,
///   // ... other parameters
/// );
/// ```
class MatchEngine implements MatchService {
  late final MatchCalculator _calculator;
  final Random _random;
  final Uuid _uuid = const Uuid();
  final TeamMoraleService? _moraleService;

  /// Throttle: fire onMinuteUpdate every N minutes to cut UI rebuilds from 90 to ~18 per match.
  /// Set to 1 to restore per-minute updates (e.g., for testing).
  static const int _kMinuteUpdateInterval = 5;

  /// Creates a new MatchEngine with dependency injection
  ///
  /// Parameters:
  /// - [calculator]: The match calculator for computing match outcomes (required for DI)
  /// - [seed]: Random seed for deterministic simulation (optional)
  /// - [dataManager]: Data manager for repository access (optional, maintained for compatibility)
  /// - [moraleService]: Team morale service for morale effects (optional)
  ///
  /// All parameters except [dataManager] are required to be injected.
  /// [dataManager] is optional for backward compatibility with existing code
  /// that creates MatchEngine without a DataManager.
  MatchEngine({
    required MatchCalculator calculator,
    int? seed,
    DataManager? dataManager,
    TeamMoraleService? moraleService,
  }) : _calculator = calculator,
       _random = seed != null ? Random(seed) : Random(),
       _moraleService = moraleService {
    if (kDebugMode) {
      debugPrint('✓ MatchEngine initialized with dependencies');
    }
  }

  /// Legacy constructor for backward compatibility
  ///
  /// DO NOT USE in new code. Use the named constructor above.
  /// This exists only to maintain compatibility with existing views.
  ///
  /// DEPRECATED: Will be removed in v2.0
  @Deprecated('Use MatchEngine(calculator: ...) constructor instead')
  factory MatchEngine.legacy({int? seed, DataManager? dataManager}) {
    // P2.8: Share the same Random instance so engine + calculator produce a
    // fully deterministic sequence when a seed is provided.
    final sharedRandom = seed != null ? Random(seed) : Random();
    return MatchEngine(
      calculator: MatchCalculator(random: sharedRandom),
      seed: seed,
      dataManager: dataManager,
      moraleService: dataManager != null
          ? TeamMoraleService(dataManager: dataManager)
          : null,
    );
  }

  /// Simula un partido completo con dos tiempos
  ///
  /// [onMinuteUpdate] callback opcional para actualizar UI en tiempo real
  /// [onHalfTime] callback cuando llega el descanso entre tiempos (puede ser async para esperar usuario)
  /// [onMatchEnd] callback cuando termina el partido
  /// [onEventsBatch] callback para persistir eventos cuando la lista crece (optimización de memoria)
  ///                 Recibe matchId y lista de eventos antiguos a persistir
  /// [fastMode] si es true, simula instantáneamente sin delays
  /// [shouldPause] FIX-AUDIT-A7(sim): gate de PAUSA REAL. Se consulta al
  ///               inicio de cada minuto simulado; mientras devuelva true el
  ///               motor queda detenido (antes la "pausa" solo congelaba la
  ///               UI y al reanudar el partido aparecía saltado varios
  ///               minutos).
  /// [useFastMode] velocidad DINÁMICA: se consulta en cada minuto para elegir
  ///               el delay (30ms vs 100ms). Antes la velocidad x2/x3 elegida
  ///               durante el partido no aplicaba hasta el siguiente.
  @override
  Future<MatchResult> simulateMatch({
    String? matchId,
    required TeamWithPlayers homeTeam,
    required TeamWithPlayers awayTeam,
    required db.Tactic homeTactic,
    required db.Tactic awayTactic,
    Function(MatchState)? onMinuteUpdate,
    Future<void> Function(MatchState)? onHalfTime,
    Function(MatchResult)? onMatchEnd,
    Future<void> Function(String matchId, List<MatchEvent>)? onEventsBatch,
    bool fastMode = false,
    Future<bool> Function()? shouldPause,
    bool Function()? useFastMode,
    Set<String>? homeStartingXI,
    Set<String>? awayStartingXI,
  }) async {
    // 1. Inicialización
    final matchState = MatchState(
      matchId: matchId ?? _uuid.v4(),
      homeTeam: homeTeam,
      awayTeam: awayTeam,
      homeTactic: homeTactic,
      awayTactic: awayTactic,
      onEventsBatch: onEventsBatch,
    );

    // LINEUP-FIX: resolver el XI de cada equipo. Si el llamador pasó la
    // alineación guardada (PlayerPositions) se respeta; si no, se auto-
    // selecciona por formación+rating. Sin esto los suplentes participaban
    // en las jugadas.
    matchState.homeStartingXIIds = LineupHelper.pickStartingEleven(
      homeTeam.players,
      formation: homeTactic.formation,
      preferredIds: homeStartingXI,
    ).map((p) => p.id).toSet();
    matchState.awayStartingXIIds = LineupHelper.pickStartingEleven(
      awayTeam.players,
      formation: awayTactic.formation,
      preferredIds: awayStartingXI,
    ).map((p) => p.id).toSet();

    // ═══ NEW: Apply morale modifiers before match ═══
    if (_moraleService != null) {
      try {
        final homeAvgMorale = await _moraleService.calculateAverageTeamMorale(
          homeTeam.team.id,
        );
        final awayAvgMorale = await _moraleService.calculateAverageTeamMorale(
          awayTeam.team.id,
        );

        matchState.homeMoraleModifier = _getMoraleModifier(homeAvgMorale);
        matchState.awayMoraleModifier = _getMoraleModifier(awayAvgMorale);

        if (kDebugMode) {
          debugPrint(
            '   🎭 Morale: Home ${homeAvgMorale.toInt()} (${matchState.homeMoraleModifier.toStringAsFixed(2)}x), '
            'Away ${awayAvgMorale.toInt()} (${matchState.awayMoraleModifier.toStringAsFixed(2)}x)',
          );
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('   ⚠️ Morale calculation failed (non-critical): $e');
        }
      }
    }

    // 2. Simular primer tiempo
    await _simulateHalf(
      matchState: matchState,
      halfNumber: 1,
      onMinuteUpdate: onMinuteUpdate,
      fastMode: fastMode,
      shouldPause: shouldPause,
      useFastMode: useFastMode,
    );

    // 3. Calcular tiempo extra del primer tiempo
    matchState.extraTimeFirstHalf = _calculateExtraTime(matchState);

    // 4. Simular tiempo extra del primer tiempo
    if (matchState.extraTimeFirstHalf > 0) {
      await _simulateExtraTime(
        matchState: matchState,
        halfNumber: 1,
        extraMinutes: matchState.extraTimeFirstHalf,
        onMinuteUpdate: onMinuteUpdate,
        fastMode: fastMode,
        shouldPause: shouldPause,
        useFastMode: useFastMode,
      );
    }

    // 5. Medio tiempo - callback para permitir cambios de formación
    matchState.isHalfTime = true;
    await onHalfTime?.call(matchState);

    // 6. Simular segundo tiempo
    await _simulateHalf(
      matchState: matchState,
      halfNumber: 2,
      onMinuteUpdate: onMinuteUpdate,
      fastMode: fastMode,
      shouldPause: shouldPause,
      useFastMode: useFastMode,
    );

    // 7. Calcular tiempo extra del segundo tiempo
    matchState.extraTimeSecondHalf = _calculateExtraTime(matchState);

    // 8. Simular tiempo extra del segundo tiempo
    if (matchState.extraTimeSecondHalf > 0) {
      await _simulateExtraTime(
        matchState: matchState,
        halfNumber: 2,
        extraMinutes: matchState.extraTimeSecondHalf,
        onMinuteUpdate: onMinuteUpdate,
        fastMode: fastMode,
        shouldPause: shouldPause,
        useFastMode: useFastMode,
      );
    }

    // 9. Finalizar partido
    final result = MatchResult.fromMatchState(matchState);
    onMatchEnd?.call(result);

    // ═══ NEW: Update morale after match ═══
    if (_moraleService != null) {
      try {
        await _moraleService.processMatchMorale(
          matchId: matchState.matchId,
          homeTeamId: homeTeam.team.id,
          awayTeamId: awayTeam.team.id,
          homeScore: result.homeScore,
          awayScore: result.awayScore,
          homeBenchedPlayerIds: _getBenchedPlayers(
            homeTeam,
            matchState.homeStartingXIIds,
          ),
          awayBenchedPlayerIds: _getBenchedPlayers(
            awayTeam,
            matchState.awayStartingXIIds,
          ),
        );
      } catch (e) {
        if (kDebugMode) {
          debugPrint('   ⚠️ Morale update failed (non-critical): $e');
        }
      }
    }

    return result;
  }

  /// Simula un tiempo completo (45 minutos)
  Future<void> _simulateHalf({
    required MatchState matchState,
    required int halfNumber,
    required Function(MatchState)? onMinuteUpdate,
    required bool fastMode,
    Future<bool> Function()? shouldPause,
    bool Function()? useFastMode,
  }) async {
    matchState.currentHalf = halfNumber;
    matchState.isHalfTime = false;

    // Calcular posesión usando tácticas actuales
    final possession = _calculator.calculatePossession(
      homeTeam: matchState.homeTeam,
      awayTeam: matchState.awayTeam,
      homeTactic: matchState.currentHomeTactic,
      awayTactic: matchState.currentAwayTactic,
    );
    matchState.updatePossession(possession['home']!, possession['away']!);

    // Generar momentos clave del tiempo
    final attackCounts = _calculator.generateAttackCount(
      homePossession: matchState.homePossession,
      awayPossession: matchState.awayPossession,
    );

    final homeAttackMinutes = _calculator.generateAttackMinutes(
      attackCounts['home']!,
      45, // Solo 45 minutos por tiempo
    );
    final awayAttackMinutes = _calculator.generateAttackMinutes(
      attackCounts['away']!,
      45, // Solo 45 minutos por tiempo
    );

    // Simular minuto a minuto (45 minutos)
    final startMinute = halfNumber == 1 ? 1 : 46;
    final endMinute = halfNumber == 1 ? 45 : 90;
    // Para el segundo tiempo, los attack minutes vienen en rango 1-45,
    // así que restamos el offset para que coincidan con el loop 46-90.
    final minuteOffset = halfNumber == 1 ? 0 : 45;
    for (int minute = startMinute; minute <= endMinute; minute++) {
      // FIX-AUDIT-A7(sim): pausa REAL — el motor se detiene aquí mientras la
      // pantalla indique pausa; el reloj no avanza ni se pierden minutos.
      if (shouldPause != null) {
        while (await shouldPause()) {
          await Future.delayed(const Duration(milliseconds: 120));
        }
      }

      matchState.currentMinute = minute;

      // Verificar si hay ataque local (comparar con minuto relativo dentro del tiempo)
      if (homeAttackMinutes.contains(minute - minuteOffset)) {
        await _processAttack(
          matchState: matchState,
          attackingSide: 'home',
          isHome: true,
        );
      }

      // Verificar si hay ataque visitante
      if (awayAttackMinutes.contains(minute - minuteOffset)) {
        await _processAttack(
          matchState: matchState,
          attackingSide: 'away',
          isHome: false,
        );
      }

      // Calcular número de pases estimados este minuto
      // PASS-TIE-FIX: con empate EXACTO de posesión el reparto alto caía
      // SIEMPRE al visitante (el else absorbía el 50/50). Ahora el empate
      // reparte simétricamente.
      if (matchState.homePossession > matchState.awayPossession) {
        matchState.homePasses += 3 + _random.nextInt(5);
        matchState.awayPasses += 1 + _random.nextInt(3);
      } else if (matchState.homePossession < matchState.awayPossession) {
        matchState.awayPasses += 3 + _random.nextInt(5);
        matchState.homePasses += 1 + _random.nextInt(3);
      } else {
        matchState.homePasses += 2 + _random.nextInt(4);
        matchState.awayPasses += 2 + _random.nextInt(4);
      }

      // Callback para actualizar UI
      // Throttle: only call every _kMinuteUpdateInterval minutes to reduce Flutter rebuilds.
      // En fastMode (2x/3x) también se notifica a la UI: antes se saltaban
      // TODOS los updates y la pantalla quedaba congelada en 0-0 sin feedback.
      if (onMinuteUpdate != null) {
        if (minute % _kMinuteUpdateInterval == 0 || minute == endMinute) {
          onMinuteUpdate(matchState);
        }
        // FIX-AUDIT-A7(sim): velocidad DINÁMICA por minuto (antes el flag
        // fastMode se capturaba UNA vez al inicio y cambiar x1↔x2/x3 durante
        // el partido no tenía efecto hasta el siguiente encuentro).
        final effectiveFast = useFastMode?.call() ?? fastMode;
        if (effectiveFast) {
          // Rápido pero con frames intermedios para ver goles y estadísticas
          await Future.delayed(const Duration(milliseconds: 30));
        } else {
          await Future.delayed(
            const Duration(milliseconds: 100),
          ); // Delay para simulación realista
        }
      }
    }
  }

  /// Simula tiempo extra de un tiempo
  Future<void> _simulateExtraTime({
    required MatchState matchState,
    required int halfNumber,
    required int extraMinutes,
    required Function(MatchState)? onMinuteUpdate,
    required bool fastMode,
    Future<bool> Function()? shouldPause,
    bool Function()? useFastMode,
  }) async {
    for (int extraMinute = 1; extraMinute <= extraMinutes; extraMinute++) {
      // FIX-AUDIT-A7(sim): pausa real también en el descuento.
      if (shouldPause != null) {
        while (await shouldPause()) {
          await Future.delayed(const Duration(milliseconds: 120));
        }
      }

      // FIX-MINUTOS-DUPLICADOS + STOPPAGE-SYMMETRY-FIX: el descuento se
      // registra en el minuto de cierre de CADA parte (45 en la 1ª, 90 en la
      // 2ª), convención '45+X'/'90+X' de las bases de datos futbolísticas.
      // Antes la 1ª parte colapsaba en 45 pero la 2ª usaba minutos literales
      // 91-95: eventos "fuera de partido" para cualquier consumidor que
      // trate el 90 como fin del encuentro.
      matchState.currentMinute = halfNumber == 1 ? 45 : 90;

      // Probabilidad reducida de eventos en tiempo extra
      if (_calculator.rollEvent(0.3)) {
        // STOPPAGE-FIX: el ataque del descuento se pondera por posesión
        // (antes moneda al 50%: un equipo dominado atacaba igual que el
        // dominante). Sin datos de posesión exactos por minuto, el reparto
        // home/away de goles esperados es un buen proxy.
        final total = matchState.homePossession + matchState.awayPossession;
        final homeShare = total > 0
            ? matchState.homePossession / total
            : 0.5;
        final isHomeAttack = _random.nextDouble() < homeShare;
        await _processAttack(
          matchState: matchState,
          attackingSide: isHomeAttack ? 'home' : 'away',
          isHome: isHomeAttack,
        );
      }

      // Callback para actualizar UI (también en fastMode para no congelar la UI)
      if (onMinuteUpdate != null) {
        onMinuteUpdate(matchState);
        final effectiveFast = useFastMode?.call() ?? fastMode;
        await Future.delayed(
          effectiveFast
              ? const Duration(milliseconds: 30)
              : const Duration(milliseconds: 100),
        );
      }
    }
  }

  /// Calcula minutos de tiempo extra basado en eventos del partido
  int _calculateExtraTime(MatchState matchState) {
    int extraTime = 0;

    // FIX-EVENTOS-PODADOS: contar sobre allEvents (archivados + memoria);
    // antes una lesión/cambio de la primera parte podada no sumaba descuento.
    // Tiempo extra por lesiones (1-2 minutos por lesión grave)
    final totalInjuries = matchState.allEvents
        .where((e) => e.type == EventType.injuryMatch)
        .length;
    extraTime += totalInjuries * (1 + _random.nextInt(2));

    // Tiempo extra por saques de banda largos (0-1 minuto)
    if (_random.nextBool()) extraTime += 1;

    // Tiempo extra por cambios (1 minuto por cambio)
    final totalSubs = matchState.allEvents
        .where((e) => e.type == EventType.substitution)
        .length;
    extraTime += totalSubs;

    // Máximo 5 minutos de extra time por tiempo
    return extraTime.clamp(0, 5);
  }

  /// Procesa un ataque y determina si resulta en gol u otro evento
  Future<void> _processAttack({
    required MatchState matchState,
    required String attackingSide,
    required bool isHome,
  }) async {
    final defendingSide = attackingSide == 'home' ? 'away' : 'home';
    final attackingTeam = isHome ? matchState.homeTeam : matchState.awayTeam;
    final defendingTeam = isHome ? matchState.awayTeam : matchState.homeTeam;
    final attackingAvailable = _availablePlayers(matchState, attackingTeam);
    final defendingAvailable = _availablePlayers(matchState, defendingTeam);
    final attackingTactic = isHome
        ? matchState.currentHomeTactic
        : matchState.currentAwayTactic;
    final defendingTactic = isHome
        ? matchState.currentAwayTactic
        : matchState.currentHomeTactic;

    // Incrementar tiros
    if (isHome) {
      matchState.homeShots++;
    } else {
      matchState.awayShots++;
    }

    // Calcular probabilidad de gol
    final goalProb = _calculator.calculateGoalProbability(
      attackingTeam: attackingTeam,
      defendingTeam: defendingTeam,
      attackingTactic: attackingTactic,
      defendingTactic: defendingTactic,
      momentum: matchState.momentum,
      isHome: isHome,
    );

    // ⚠️ Las expulsiones debilitan al equipo: el atacante con rojas ataca
    // peor y el defensor con rojas concede más. Antes la roja era puramente
    // decorativa (el expulsado seguía contando en la fuerza del equipo).
    final attackingReds = isHome
        ? matchState.homeRedCards
        : matchState.awayRedCards;
    final defendingReds = isHome
        ? matchState.awayRedCards
        : matchState.homeRedCards;
    // MEC-P4-03-FIX: aplicar la moral del equipo ATACANTE. Los modifiers se
    // calculaban y logueaban en simulateMatch pero NUNCA se aplicaban a
    // ninguna probabilidad → la moral no influía en el resultado.
    final attackingMorale = isHome
        ? matchState.homeMoraleModifier
        : matchState.awayMoraleModifier;
    final adjustedGoalProb = goalProb *
        (1.0 - attackingReds * 0.10) *
        (1.0 + defendingReds * 0.12) *
        attackingMorale;

    // ¿Tiro a puerta?
    if (_calculator.rollEvent(0.4)) {
      // 40% de tiros van a puerta
      if (isHome) {
        matchState.homeShotsOnTarget++;
      } else {
        matchState.awayShotsOnTarget++;
      }

      // ¿Es gol?
      // MEC-FIX: la probabilidad final nunca debe alcanzar/ >1.0 (rollEvent
      // devuelve true si prob >= 1). Con varias rojas defensivas el producto
      // `adjustedGoalProb * 2.5` podía dar >1 → TODO tiro a puerta era gol.
      final goalProbability =
          (adjustedGoalProb * 2.5).clamp(0.0, 0.9).toDouble();
      if (_calculator.rollEvent(goalProbability)) {
        // Ajuste para realismo
        _createGoalEvent(matchState, attackingSide, isHome);
      } else {
        // Gran ocasión o parada del portero
        if (_calculator.rollEvent(0.3)) {
          // 30% de tiros a puerta son grandes ocasiones
          if (attackingAvailable.isEmpty) return;
          final player = _calculator.selectRandomPlayer(
            attackingAvailable,
            'delantero',
          );
          // EVENT-ID-FIX: usar el id REAL del jugador. Antes el id de evento
          // era 'teamId_Nombre_Apellido': dos homónimos en un plantel
          // compartían estado (goles al equivocado, doble amarilla cruzada).
          final playerId = player.id;

          final event = MatchEvent(
            minute: matchState.currentMinute,
            type: EventType.bigChance,
            teamSide: attackingSide,
            playerId: playerId,
            description: '🎯 ¡Gran ocasión! ${player.name} dispara pero falla',
          );

          matchState.addEvent(event);
        } else {
          // Parada del portero
          final gkList = defendingAvailable
              .where(
                (p) =>
                    p.position == 'portero' ||
                    p.position == 'GK' ||
                    p.position.toLowerCase() == 'gk' ||
                    p.position.toLowerCase() == 'goalkeeper',
              )
              .toList();
          if (gkList.isNotEmpty) {
            final gk = gkList.first;
            final gkId = gk.id; // EVENT-ID-FIX: id real, no nombre.

            final event = MatchEvent(
              minute: matchState.currentMinute,
              type: EventType.saveGoalkeeper,
              teamSide: defendingSide,
              playerId: gkId,
              description: '🧤 ¡Buena parada de ${gk.name}!',
            );

            matchState.addEvent(event);
          }
        }
      }
    }

    // ¿Es córner? (10% de probabilidad)
    if (_calculator.rollEvent(0.1)) {
      if (attackingAvailable.isEmpty) return;
      final player = _calculator.selectRandomPlayer(
        attackingAvailable,
        'delantero',
      );
      final playerId = player.id; // EVENT-ID-FIX: id real, no nombre.

      // Crear evento de corner
      final event = MatchEvent(
        minute: matchState.currentMinute,
        type: EventType.corner,
        teamSide: attackingSide,
        playerId: playerId,
        description: '📐 Córner para ${attackingTeam.name}',
      );

      matchState.addEvent(event);

      if (isHome) {
        matchState.homeCorners++;
      } else {
        matchState.awayCorners++;
      }
    }

    // Eventos adicionales (tarjetas, lesiones)
    _checkAdditionalEvents(matchState, attackingSide);
  }

  /// Crea un evento de gol
  ///
  /// DECISIÓN DE DISEÑO (BUG-G01): este motor NO genera
  /// autogoles. El antiguo BUG-G01 (doble conteo en autogoles) se resolvió
  /// eliminando la generación de autogoles del engine; `MatchEventGenerator`
  /// conserva la ruta `isOwnGoal` solo para tests. Si algún día se quieren
  /// autogoles reales, hay que asignar aquí el gol al bando contrario y al
  /// jugador del equipo defensor (sin contarle como gol a favor).
  void _createGoalEvent(
    MatchState matchState,
    String scoringSide,
    bool isHome,
  ) {
    final team = isHome ? matchState.homeTeam : matchState.awayTeam;
    final available = _availablePlayers(matchState, team);
    if (available.isEmpty) return;
    final scorer = _calculator.selectRandomPlayer(available, 'delantero');

    // EVENT-ID-FIX: id real del jugador (homónimos ya no colisionan).
    final scorerId = scorer.id;

    // Asistencia (70% de los goles tienen asistencia)
    String? assisterId;
    if (_calculator.rollEvent(0.7)) {
      final otherPlayers = available
          .where((p) => p.id != scorer.id)
          .toList();
      if (otherPlayers.isNotEmpty) {
        final assister = _calculator.selectRandomPlayer(otherPlayers, 'medio');
        assisterId = assister.id; // EVENT-ID-FIX.
      }
    }

    // Crear evento
    final event = MatchEvent(
      minute: matchState.currentMinute,
      type: EventType.goal,
      teamSide: scoringSide,
      playerId: scorerId,
      secondaryPlayerId: assisterId,
      description: '⚽ ¡Gol de ${scorer.name}!',
    );

    matchState.addEvent(event);

    // Actualizar stats del jugador
    final playerState = matchState.getPlayerState(scorerId);
    matchState.updatePlayerState(
      scorerId,
      playerState.copyWith(goals: playerState.goals + 1),
    );

    if (assisterId != null) {
      final assisterState = matchState.getPlayerState(assisterId);
      matchState.updatePlayerState(
        assisterId,
        assisterState.copyWith(assists: assisterState.assists + 1),
      );
    }

    // Actualizar momentum
    matchState.momentum = _calculator.updateMomentum(
      currentMomentum: matchState.momentum,
      event: 'goal',
      scoringSide: scoringSide,
    );
  }

  /// Verifica eventos adicionales (tarjetas, lesiones)
  void _checkAdditionalEvents(MatchState matchState, String side) {
    final team = side == 'home' ? matchState.homeTeam : matchState.awayTeam;
    // Los jugadores expulsados no participan en el resto del partido
    final available = _availablePlayers(matchState, team);
    if (available.isEmpty) return;

    // Falta (20% de probabilidad por ataque)
    if (_calculator.rollEvent(0.2)) {
      final player = _calculator.selectRandomPlayer(available, 'defensa');
      final playerId = player.id; // EVENT-ID-FIX: id real, no nombre.

      // Crear evento de falta
      final event = MatchEvent(
        minute: matchState.currentMinute,
        type:
            EventType.foul, // Asumiendo que hay EventType.foul, si no, agregar
        teamSide: side,
        playerId: playerId,
        description: '🚫 Falta de ${player.name}',
      );

      matchState.addEvent(event);

      // El equipo que comete la falta es el del jugador mostrado (side)
      if (side == 'home') {
        matchState.homeFouls++;
      } else {
        matchState.awayFouls++;
      }
    }

    // Tarjeta amarilla (5% de probabilidad)
    if (_calculator.rollEvent(0.05)) {
      final player = _calculator.selectRandomPlayer(available, 'defensa');
      final playerId = player.id; // EVENT-ID-FIX: id real, no nombre.

      final playerState = matchState.getPlayerState(playerId);
      // MEC-P4-05-FIX: la 2ª amarilla expulsa (antes solo re-escribía
      // yellowCard=true → el jugador podía acumular amarillas ilimitadas).
      final isSecondYellow = playerState.yellowCard;

      final event = MatchEvent(
        minute: matchState.currentMinute,
        type: isSecondYellow ? EventType.redCard : EventType.yellowCard,
        teamSide: side,
        playerId: playerId,
        description: isSecondYellow
            ? '🟥 Doble amarilla: ${player.name} es expulsado'
            : '🟨 Tarjeta amarilla para ${player.name}',
      );

      matchState.addEvent(event);

      matchState.updatePlayerState(
        playerId,
        playerState.copyWith(
          yellowCard: isSecondYellow ? false : true,
          redCard: isSecondYellow ? true : playerState.redCard,
        ),
      );
    }

    // Tarjeta roja (0.5% de probabilidad)
    if (_calculator.rollEvent(0.005)) {
      final player = _calculator.selectRandomPlayer(available, 'defensa');
      final playerId = player.id; // EVENT-ID-FIX: id real, no nombre.

      final event = MatchEvent(
        minute: matchState.currentMinute,
        type: EventType.redCard,
        teamSide: side,
        playerId: playerId,
        description: '🟥 ¡Expulsión! ${player.name} ve la roja',
      );

      matchState.addEvent(event);

      final playerState = matchState.getPlayerState(playerId);
      matchState.updatePlayerState(
        playerId,
        playerState.copyWith(redCard: true),
      );

      // Actualizar momentum
      matchState.momentum = _calculator.updateMomentum(
        currentMomentum: matchState.momentum,
        event: 'redCard',
        scoringSide: side,
      );
    }

    // MEC-P4-15-FIX: lesiones DURANTE el partido (2% por ataque). Antes el
    // único generador de EventType.injuryMatch era MatchEventGenerator, que
    // NUNCA se instanciaba → las lesiones en partido no existían,
    // _processInjuries de live_match_screen era un no-op permanente y el
    // tiempo extra por lesiones de _calculateExtraTime nunca aplicaba.
    if (_calculator.rollEvent(0.02)) {
      final player = available[_random.nextInt(available.length)];
      final playerId = player.id; // EVENT-ID-FIX: id real, no nombre.

      // No lesionar a quien ya está expulsado/lesionado.
      final state = matchState.getPlayerState(playerId);
      if (!state.redCard && !state.injuredInMatch) {
        final event = MatchEvent(
          minute: matchState.currentMinute,
          type: EventType.injuryMatch,
          teamSide: side,
          playerId: playerId,
          description: '🚑 ${player.name} se lesiona y no puede continuar',
        );

        matchState.addEvent(event);
        matchState.updatePlayerState(
          playerId,
          state.copyWith(injuredInMatch: true),
        );
      }
    }
  }

  // ═════ HELPER: Get morale modifier ═════
  double _getMoraleModifier(double avgMorale) {
    if (avgMorale > 80) return 1.03; // +3% performance boost
    if (avgMorale < 40) return 0.95; // -5% performance penalty
    return 1.0; // Neutral
  }

  /// Jugadores disponibles para el resto del partido: solo el XI inicial
  /// (LINEUP-FIX: antes participaba toda la plantilla, incluidos suplentes),
  /// excluyendo expulsados y lesionados durante el encuentro (una roja o una
  /// lesión tienen efecto real: el equipo juega con menos).
  List<db.Player> _availablePlayers(
    MatchState matchState,
    TeamWithPlayers team,
  ) {
    final isHome = team.team.id == matchState.homeTeam.team.id;
    final xi = isHome
        ? matchState.homeStartingXIIds
        : matchState.awayStartingXIIds;

    var pool = team.players;
    if (xi != null && xi.isNotEmpty) {
      final inXI = pool.where((p) => xi.contains(p.id)).toList();
      // Si todo el XI quedó fuera (rojas/lesiones múltiples), los suplentes
      // entran como fallback de seguridad.
      if (inXI.isNotEmpty) pool = inXI;
    }

    final available = pool.where((p) {
      // FIX-AUDIT-C3: los lesionados ANTES del partido no participan. Antes
      // solo se excluían expulsados/lesionados en el propio encuentro, así
      // que un jugador con isInjured=true podía salir en las jugadas y marcar.
      if (p.isInjured) return false;
      final id = p.id; // EVENT-ID-FIX: id real, no nombre.
      final state = matchState.playerStates[id];
      if (state == null) return true;
      return !state.redCard && !state.injuredInMatch;
    }).toList();
    // Nunca vaciar del todo el equipo (fallback de seguridad)
    return available.isEmpty ? pool : available;
  }

  // ═════ HELPER: Get benched players ═════
  List<String> _getBenchedPlayers(TeamWithPlayers team, Set<String>? xiIds) {
    final startingIds = (xiIds != null && xiIds.isNotEmpty)
        ? xiIds
        : team.players.take(11).map((p) => p.id).toSet();
    return team.players
        .where((p) => !startingIds.contains(p.id))
        .map((p) => p.id)
        .toList();
  }
}
