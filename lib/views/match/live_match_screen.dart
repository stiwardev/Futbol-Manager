import 'dart:math';
import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import '../../core/theme/app_colors.dart';
import '../../core/theme/design_tokens.dart';
import '../../core/utils/responsive.dart';
import '../../core/ai/ai_manager.dart';
import '../../core/ai/team_ai_manager.dart';
import '../../core/engine/financial_engine.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../../core/engine/match_engine.dart';
import '../../core/team/team_morale_service.dart';
import '../../core/engine/models/match_event.dart';
import '../../core/engine/models/match_state.dart';
import '../../core/engine/models/match_result.dart';
import '../../core/engine/models/team_with_players.dart';
import '../../core/engine/player_development_engine.dart';
import '../../core/services/ai_transfer_service.dart';
import '../../core/services/news_generator_service.dart';
import '../../core/services/objectives_tracker.dart';
import '../../core/services/time_manager.dart';
import '../../core/services/transfer_response_service.dart';
import '../../core/services/youth_academy_manager.dart';
import '../season/season_end_screen.dart';

/// Pantalla de simulación de partido - FUNCIONAL
/// Versión beta que integra el MatchEngine con la UI
class LiveMatchScreen extends StatefulWidget {
  final db.Matche match;

  const LiveMatchScreen({super.key, required this.match});

  @override
  State<LiveMatchScreen> createState() => _LiveMatchScreenState();
}

class _LiveMatchScreenState extends State<LiveMatchScreen> {
  // Estado de carga
  bool _isLoading = true;
  String? _errorMessage;

  // Datos del partido
  TeamWithPlayers? _homeTeam;
  TeamWithPlayers? _awayTeam;
  db.Tactic? _homeTactic;
  db.Tactic? _awayTactic;

  // Estado de simulación
  bool _isSimulating = false;
  bool _isFinished = false;
  // True cuando el usuario presionó "Estadísticas" en el diálogo de fin de partido:
  // oculta el botón volver (AppBar) y muestra botón Continuar para forzar
  // que _handleContinueAfterMatch() siempre se ejecute.
  bool _waitingForContinue = false;
  // F3-08-FIX: guard anti doble-tap del botón Continuar a nivel UI (R4 solo
  // protege el doble avance en TimeManager; el doble-tap aquí hacía doble pop
  // que cerraba la pantalla).
  bool _isContinuing = false;
  // SOFTLOCK-FIX: mensaje de error persistente cuando _handleContinueAfterMatch
  // no pudo procesar la jornada (advanceGameweek falló o gameState==null).
  // Antes solo se mostraba un SnackBar efímero y se permitía salir con back:
  // el partido ya estaba 'finished', getNextMatchForTeam no lo devolvía y el
  // guard TEM-09 del FAB bloqueaba "Primero avanza la jornada" PARA SIEMPRE
  // (partida injugable). Ahora el error bloquea la salida hasta que el
  // reintento tenga éxito.
  String? _advanceError;
  MatchState? _liveState;
  MatchResult? _finalResult;
  // Copia de los eventos del partido: saveMatchResult() llama a clearEvents()
  // sobre el mismo objeto, así que sin esta copia la sección EVENTOS del
  // final del partido nunca se mostraba.
  List<MatchEvent> _matchEvents = [];

  // Otros partidos de la jornada
  List<db.Matche> _otherMatches = [];
  final Map<String, MatchResult> _otherMatchResults = {};

  // Simulación en vivo de otros partidos
  final Map<String, _OtherMatchTimeline> _otherMatchTimelines = {};
  final List<_LiveTickerEntry> _liveTickerEntries = [];
  int _lastTickerMinute = -1;

  Responsive get r => Responsive.of(context);

  @override
  void initState() {
    super.initState();

    // Cargar datos después del primer frame para asegurar que el árbol
    // (InheritedWidgets/Provider, etc.) esté completamente montado.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadMatchData();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
  }

  /// Whether the back navigation should be blocked
  ///
  /// FIX-AUDIT-C2: también bloqueamos durante `_isSimulating`. Antes el back
  /// de sistema estaba permitido durante la simulación: el resultado se
  /// guardaba, pero `advanceGameweek()` solo se invoca desde el botón
  /// CONTINUAR → la jornada quedaba sin avanzar para siempre (soft-lock:
  /// el guard TEM-09 del FAB bloqueaba con "Primero avanza la jornada" sin
  /// existir ruta para hacerlo).
  bool get _shouldBlockPop =>
      _waitingForContinue || _isSimulating || _advanceError != null;

  void _onPopInvokedWithResult(bool didPop, dynamic result) {
    if (didPop) return;
    // El usuario debe pulsar CONTINUAR para que _handleContinueAfterMatch()
    // procese la jornada (avance, finanzas, objetivos). Antes se reseteaba el
    // flag y se permitía salir saltándose ese procesamiento.
    if (!mounted) return;
    if (_advanceError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'La jornada no pudo procesarse; pulsa REINTENTAR para recuperarla',
          ),
          duration: Duration(seconds: 2),
        ),
      );
    } else if (_waitingForContinue) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Presiona CONTINUAR para procesar los resultados de la jornada',
          ),
          duration: Duration(seconds: 2),
        ),
      );
    } else if (_isSimulating) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El partido está en juego; espera a que termine'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  /// Carga los datos del partido: equipos con jugadores y tácticas
  Future<void> _loadMatchData() async {
    try {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _isSimulating = false; // Reset flag
        _isFinished = false; // Reset flag
      });

      // Limpiar resultados de partidos anteriores
      _otherMatchResults.clear();

      final dataManager = DataManagerProvider.of(context);
      // 1. Obtener equipos con jugadores
      debugPrint('📥 Cargando equipo local: ${widget.match.homeTeamId}');
      _homeTeam = await dataManager.teamRepository.getTeamWithPlayers(
        widget.match.homeTeamId,
        dataManager.playerRepository,
      );

      debugPrint('📥 Cargando equipo visitante: ${widget.match.awayTeamId}');
      _awayTeam = await dataManager.teamRepository.getTeamWithPlayers(
        widget.match.awayTeamId,
        dataManager.playerRepository,
      );

      if (_homeTeam == null || _awayTeam == null) {
        throw Exception('No se pudieron cargar los equipos');
      }

      debugPrint('✅ ${_homeTeam!.players.length} jugadores locales');
      debugPrint('✅ ${_awayTeam!.players.length} jugadores visitantes');

      // 2. Tácticas: la del usuario se aplica a SU lado (local o visitante) y
      // el rival CPU usa su táctica real ('cpu_<teamId>') si existe.
      // M1-FIX: antes la táctica del usuario se asignaba SIEMPRE al LOCAL →
      // en los partidos de visitante el usuario jugaba con la 4-3-3 default
      // y la CPU local con la táctica del usuario (invertida).
      final activeTactic = await dataManager.tacticsRepository
          .getActiveTactic();
      final userTactic = activeTactic ?? _createDefaultTactic();

      final gameState = await dataManager.gameStateRepository.getGameState();
      final userTeamId = gameState?.teamId;
      final isUserHome = widget.match.homeTeamId == userTeamId;

      final cpuTeamId = isUserHome
          ? widget.match.awayTeamId
          : widget.match.homeTeamId;
      final cpuTactic =
          await dataManager.tacticsRepository.getTacticByTeamId(cpuTeamId) ??
          _createDefaultTactic();

      _homeTactic = isUserHome ? userTactic : cpuTactic;
      _awayTactic = isUserHome ? cpuTactic : userTactic;

      // 3. Cargar lista de otros partidos de la jornada
      await _loadOtherMatches();

      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });

      debugPrint('✅ Datos del partido cargados correctamente');
    } catch (e, stackTrace) {
      debugPrint('❌ Error cargando datos del partido: $e');
      debugPrint(stackTrace.toString());
      // F2-09-FIX: evitar 'setState() called after dispose()' si el usuario
      // sale de la pantalla durante la carga.
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error: $e';
      });
    }
  }

  /// Carga la lista de otros partidos de la jornada (sin simularlos)
  Future<void> _loadOtherMatches() async {
    try {
      final dataManager = DataManagerProvider.of(context);
      final gameState = await dataManager.gameStateRepository.getGameState();
      if (gameState == null) return;

      final currentGameweek = gameState.currentGameweek;
      final userTeamId = gameState.teamId;
      final leagueId = gameState.leagueId;

      if (userTeamId == null || leagueId == null) return;

      // Obtener todos los partidos de la jornada
      final allMatches = await dataManager.matchRepository.getMatchesByGameweek(
        leagueId,
        currentGameweek,
      );

      // Filtrar TODOS los partidos CPU (incluidos los que ya están terminados)
      // Esto permite ver los resultados de partidos ya jugados
      _otherMatches = allMatches.where((match) {
        return match.homeTeamId != userTeamId && match.awayTeamId != userTeamId;
      }).toList();

      // Cargar resultados de partidos ya terminados de esta jornada
      for (final match in _otherMatches) {
        if (match.status == 'finished' &&
            match.homeScore != null &&
            match.awayScore != null) {
          // Solo cargar si es de la jornada actual
          _otherMatchResults[match.id] = MatchResult(
            matchId: match.id,
            homeTeamId: match.homeTeamId,
            awayTeamId: match.awayTeamId,
            homeTeamName: match.homeTeamName,
            awayTeamName: match.awayTeamName,
            homeScore: match.homeScore!,
            awayScore: match.awayScore!,
            homePossession: 50,
            awayPossession: 50,
            homeShots: 0,
            awayShots: 0,
            homeShotsOnTarget: 0,
            awayShotsOnTarget: 0,
            homePasses: 0,
            awayPasses: 0,
            homeCorners: 0,
            awayCorners: 0,
            homeFouls: 0,
            awayFouls: 0,
            homeYellowCards: 0,
            awayYellowCards: 0,
            homeRedCards: 0,
            awayRedCards: 0,
            events: const [],
            winner: MatchResult.determineWinner(
              match.homeScore!,
              match.awayScore!,
            ),
          );
        }
      }

      debugPrint(
        '📋 ${_otherMatches.length} partidos en la jornada $currentGameweek',
      );
      debugPrint('   ${_otherMatchResults.length} ya terminados');
    } catch (e) {
      debugPrint('⚠️ Error cargando otros partidos: $e');
    }
  }

  /// Simula todos los partidos CPU de la jornada ANTES del partido del usuario
  /// Simula un partido CPU individual
  /// Genera un resultado rápido CPU sin cargar jugadores (mucho más rápido)
  /// Genera goles con distribución realista
  int _randomGoals(Random rng) {
    final r = rng.nextDouble();
    if (r < 0.18) return 0;
    if (r < 0.42) return 1;
    if (r < 0.66) return 2;
    if (r < 0.82) return 3;
    if (r < 0.93) return 4;
    return 5;
  }

  /// Inicia la simulación del partido
  Future<void> _startSimulation() async {
    debugPrint('🔵 _startSimulation() called');
    debugPrint('   _isSimulating: $_isSimulating');
    debugPrint('   _homeTeam: ${_homeTeam?.name ?? "null"}');
    debugPrint('   _awayTeam: ${_awayTeam?.name ?? "null"}');

    if (_isSimulating || _homeTeam == null || _awayTeam == null) {
      debugPrint('❌ Abortando simulación - condiciones no cumplidas');
      return;
    }

    try {
      debugPrint('✅ Iniciando setState para _isSimulating = true');
      setState(() {
        _isSimulating = true;
        _isFinished = false;
      });

      debugPrint('⚽ Iniciando simulación...');
      debugPrint('   ${_homeTeam!.name} vs ${_awayTeam!.name}');

      // Generar timelines de eventos para otros partidos (se mostrarán en vivo)
      _generateOtherMatchTimelines();

      // MEC-P4-04-FIX: capturar DataManager ANTES de la simulación.
      // FIX-AUDIT-C2: el back de sistema ahora está BLOQUEADO durante la
      // simulación (canPop=!_shouldBlockPop con _isSimulating incluido).
      // Permitirlo dejaba la jornada sin avanzar (advanceGameweek solo corre
      // desde CONTINUAR) → soft-lock permanente. DataManager se captura antes
      // igualmente para que saveMatchResult funcione aunque el árbol cambie.
      final dataManager = DataManagerProvider.of(context);

      // Simular el partido del usuario minuto a minuto
      final engine = MatchEngine.legacy();

      // LINEUP-FIX: respetar la alineación guardada de cada equipo (vacío →
      // el motor auto-selecciona por formación).
      final homeXI = await dataManager.tacticsRepository.getStartingPlayerIds(
        _homeTactic!.id,
      );
      final awayXI = await dataManager.tacticsRepository.getStartingPlayerIds(
        _awayTactic!.id,
      );

      _finalResult = await engine.simulateMatch(
        matchId: widget.match.id,
        homeTeam: _homeTeam!,
        awayTeam: _awayTeam!,
        homeTactic: _homeTactic!,
        awayTactic: _awayTactic!,
        homeStartingXI: homeXI.isEmpty ? null : homeXI,
        awayStartingXI: awayXI.isEmpty ? null : awayXI,
        onMinuteUpdate: (state) {
          if (!mounted) return;
          // Revelar eventos de otros partidos hasta este minuto
          _processOtherMatchEventsUpToMinute(state.currentMinute);
          setState(() {
            _liveState = state;
          });
        },
        // Optimización de memoria: persiste eventos incrementalmente
        onEventsBatch: (matchId, events) async {
          // MEC-P4-04-FIX: persistir el batch aunque la pantalla no esté
          // montada (el flush de >100 eventos no debe perderse).
          await dataManager.matchRepository.batchInsertMatchEvents(
            matchId,
            events,
          );
        },
        fastMode: false,
      );

      // Guardar una copia de los eventos antes de persistir: el repositorio
      // vacía la lista del resultado (clearEvents) al guardar.
      final resultEvents = List<MatchEvent>.from(_finalResult!.events);
      if (mounted) {
        setState(() {
          _matchEvents = resultEvents;
        });
      }

      // MEC-P4-15-FIX: las lesiones del partido ahora se aplican de forma
      // centralizada en match_repository.saveMatchResult (_applyInjuriesFromEvents),
      // que cubre también los partidos CPU. Antes este flujo era un no-op
      // permanente (el engine nunca generaba eventos de lesión).

      // Guardar resultado en BD (aunque la pantalla ya no esté montada)
      await dataManager.matchRepository.saveMatchResult(_finalResult!);

      // Guardar resultados de otros partidos en BD
      await _saveOtherMatchResults(dataManager);

      // Actualizar tabla de liga con el resultado del usuario.
      // Usamos el competitionId del fixture (leagueId) para mantener consistencia.
      final freshMatch = await dataManager.matchRepository.getMatch(
        widget.match.id,
      );
      final alreadyApplied = freshMatch?.standingsApplied ?? false;
      if (!alreadyApplied) {
        // Obtener competitionId - si no está en el match, usar el del gameState
        String? competitionId = widget.match.competition;
        if (competitionId == null || competitionId.isEmpty) {
          final gameState = await dataManager.gameStateRepository
              .getGameState();
          competitionId = gameState?.leagueId ?? '';
          debugPrint(
            '⚠️ Match sin competition, usando leagueId: $competitionId',
          );
        }

        if (competitionId.isNotEmpty) {
          debugPrint('🔄 Actualizando clasificación para liga: $competitionId');
          debugPrint('   Equipo local: ${widget.match.homeTeamId}');
          debugPrint('   Equipo visitante: ${widget.match.awayTeamId}');
          debugPrint(
            '   Marcador: ${_finalResult!.homeScore}-${_finalResult!.awayScore}',
          );

          await dataManager.leagueRepository.updateMatchResult(
            competitionId: competitionId,
            homeTeamId: widget.match.homeTeamId,
            awayTeamId: widget.match.awayTeamId,
            homeScore: _finalResult!.homeScore,
            awayScore: _finalResult!.awayScore,
          );

          debugPrint('✅ updateMatchResult completado');

          await dataManager.matchRepository.markStandingsApplied(
            widget.match.id,
          );

          debugPrint('✅ markStandingsApplied completado');

          // Mantener coherencia UI: sincronizar GameState con la tabla real.
          // Algunas pantallas leen leaguePosition/points/wins/draws/losses de GameState.
          final gs = await dataManager.gameStateRepository.getGameState();
          final userTeamId = gs?.teamId ?? '';

          debugPrint('🔄 Sincronizando GameState para equipo: $userTeamId');

          if (userTeamId.isNotEmpty) {
            final entry = await dataManager.leagueRepository.getTeamLeagueEntry(
              competitionId,
              userTeamId,
            );

            if (entry != null) {
              debugPrint(
                '   Posición: ${entry.position}, Puntos: ${entry.points}',
              );
              debugPrint(
                '   V-E-D: ${entry.wins}-${entry.draws}-${entry.losses}',
              );
            }

            if (entry != null && gs != null) {
              await dataManager.gameStateRepository.updateGameState(
                db.GameStatesCompanion(
                  id: drift.Value(gs.id),
                  leaguePosition: drift.Value(entry.position),
                  leaguePoints: drift.Value(entry.points),
                  leagueWins: drift.Value(entry.wins),
                  leagueDraws: drift.Value(entry.draws),
                  leagueLosses: drift.Value(entry.losses),
                  updatedAt: drift.Value(DateTime.now()),
                ),
              );
              debugPrint('✅ GameState sincronizado correctamente');
            }
          }
          debugPrint('✅ Clasificación actualizada correctamente');
        } else {
          debugPrint('❌ ERROR: No se pudo determinar competitionId');
        }
      } else {
        debugPrint('⏭️ Resultado ya aplicado anteriormente');
      }

      debugPrint('✅ Partido simulado: ${_finalResult!.summary}');
      debugPrint('   Resultado guardado en BD');
      debugPrint('✅ Todos los partidos de la jornada completados');

      // F3-04-FIX: tras la larga cadena de awaits, si el usuario salió de la
      // pantalla (back permitido durante la simulación), no tocar el State.
      if (!mounted) return;
      setState(() {
        _isSimulating = false;
        _isFinished = true;
      });

      // Mostrar diálogo de resultado final
      if (mounted) {
        _showResultDialog();
      }
    } catch (e, stackTrace) {
      debugPrint('❌ Error en simulación: $e');
      debugPrint(stackTrace.toString());

      // F3-04-FIX: guard mounted en el catch también.
      if (!mounted) return;
      setState(() {
        _isSimulating = false;
        _errorMessage = 'Error en simulación: $e';
      });
    }
  }

  /// Muestra diálogo con el resultado final
  void _showResultDialog() {
    if (_finalResult == null) return;

    // Mostrar un diálogo centrado con el resultado final
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54, // Fondo semi-transparente para ver detrás
      builder: (dialogContext) => Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Material(
              color: Colors.transparent,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.surface2(context),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 20,
                      offset: const Offset(0, 4),
                    ),
                  ],
                  border: Border.all(
                    color: _finalResult!.winner == 'draw'
                        ? Colors.grey
                        : AppColors.primary,
                    width: r.s(2),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color:
                            (_finalResult!.winner == 'draw'
                                    ? Colors.grey
                                    : AppColors.primary)
                                .withValues(alpha: 0.1),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(14),
                          topRight: Radius.circular(14),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          '⚽ Partido Finalizado',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: r.sp(16),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Text(
                            _finalResult!.summary,
                            style: TextStyle(
                              fontSize: r.sp(22),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: r.s(12)),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (_finalResult!.winner == 'draw'
                                          ? Colors.grey
                                          : AppColors.primary)
                                      .withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              _finalResult!.winner == 'home'
                                  ? '🏆 ¡Victoria local!'
                                  : _finalResult!.winner == 'away'
                                  ? '🏆 ¡Victoria visitante!'
                                  : '🤝 Empate',
                              style: TextStyle(
                                fontSize: r.sp(14),
                                fontWeight: FontWeight.w600,
                                color: _finalResult!.winner == 'draw'
                                    ? Colors.grey[300]
                                    : AppColors.primary,
                              ),
                            ),
                          ),
                          SizedBox(height: r.s(20)),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    // Marcar que estamos viendo estadísticas:
                                    // esto oculta el back button y muestra Continuar
                                    setState(() {
                                      _waitingForContinue = true;
                                    });
                                    Navigator.pop(dialogContext);
                                  },
                                  icon: Icon(
                                    Icons.bar_chart_rounded,
                                    size: 18,
                                    color: AppColors.textP(context),
                                  ),
                                  label: const Text('Estadísticas'),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    side: BorderSide(
                                      color: AppColors.textS(
                                        context,
                                      ).withValues(alpha: 0.3),
                                      width: 1.5,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(width: r.s(12)),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () async {
                                    // F3-08-FIX: guard anti doble-tap.
                                    if (_isContinuing) return;
                                    _isContinuing = true;
                                    try {
                                      // Cerrar diálogo y procesar avance de jornada/temporada.
                                      Navigator.pop(dialogContext);
                                      await Future<void>.delayed(
                                        Duration.zero,
                                      );
                                      if (!mounted) return;
                                      await _handleContinueAfterMatch();
                                    } finally {
                                      _isContinuing = false;
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 20,
                                  ),
                                  label: Text(
                                    'Continuar',
                                    style: TextStyle(
                                      fontSize: r.sp(15),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    elevation: 2,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Crea una táctica por defecto
  db.Tactic _createDefaultTactic() {
    return db.Tactic(
      id: 'default',
      userId: 'default',
      name: 'Táctica por defecto',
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

  Future<void> _handleContinueAfterMatch() async {
    final dataManager = DataManagerProvider.of(context);
    final gameState = await dataManager.gameStateRepository.getGameState();
    if (!mounted) return;

    if (gameState == null) {
      // SOFTLOCK-FIX: antes se hacía popUntil(isFirst) en silencio, sin
      // procesar nada (finanzas/objetivos/avance). Mismo resultado que el
      // fallo de advanceGameweek: partido jugado + jornada congelada + FAB
      // bloqueado para siempre. Ahora se muestra el error persistente con
      // reintento en lugar de abandonar la pantalla sin feedback.
      setState(() {
        _advanceError =
            'No se pudo leer el estado de la partida (gameState nulo). '
            'La jornada NO fue procesada.';
      });
      return;
    }

    final leagueId = gameState.leagueId ?? '';
    final teamId = gameState.teamId ?? '';
    final currentSeason = gameState.currentSeason ?? '';

    // Si es el final de la temporada (GW38), mostrar resumen y no avanzar.
    if (gameState.currentGameweek >= 38 &&
        leagueId.isNotEmpty &&
        teamId.isNotEmpty) {
      // Cerrar sistemas semanales para que el resumen refleje la última jornada.
      // Importante: NO avanzar jornada aquí (el rollover se hace desde SeasonEndScreen).
      final progress = ValueNotifier<String>('Cerrando temporada...');
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => PopScope(
          canPop: false,
          child: Center(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: ValueListenableBuilder<String>(
                  valueListenable: progress,
                  builder: (context, value, _) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        SizedBox(height: r.s(16)),
                        Text(value),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

      try {
        progress.value = 'Procesando ofertas de transferencia...';
        await TransferResponseService(
          transferRepo: dataManager.transferOfferRepository,
          messagesRepo: dataManager.messagesRepository,
          playerRepo: dataManager.playerRepository,
          gameStateRepo: dataManager.gameStateRepository,
          teamRepo: dataManager.teamRepository,
          transactionRepo: dataManager.transactionRepository,
          playerLoanRepo: dataManager.playerLoanRepository,
          // FIN-10-FIX: crear contrato al fichar.
          contractRepo: dataManager.contractRepository,
        ).processOffersAfterMatch();

        progress.value = 'Actualizando finanzas...';
        await FinancialEngine.legacy(dataManager).processWeeklyFinances(teamId);

        progress.value = 'Revisando objetivos...';
        await ObjectivesTracker(
          objectivesRepo: dataManager.objectivesRepository,
          gameStateRepo: dataManager.gameStateRepository,
          leagueRepo: dataManager.leagueRepository,
          playerRepo: dataManager.playerRepository,
          transactionRepo: dataManager.transactionRepository,
        ).updateAllObjectives();
      } catch (e) {
        debugPrint(
          '❌ Error cerrando sistemas semanales en fin de temporada: $e',
        );
      } finally {
        if (mounted) {
          Navigator.of(context, rootNavigator: true).pop();
        }
        progress.dispose();
      }

      final entry = await dataManager.leagueRepository.getTeamLeagueEntry(
        leagueId,
        teamId,
      );
      final objectives = currentSeason.isNotEmpty
          ? await dataManager.objectivesRepository.getObjectivesBySeason(
              currentSeason,
            )
          : <db.Objective>[];

      if (!mounted) return;

      final finalPosition = entry?.position ?? (gameState.leaguePosition ?? 0);
      final points = entry?.points ?? (gameState.leaguePoints ?? 0);
      final wins = entry?.wins ?? (gameState.leagueWins ?? 0);
      final draws = entry?.draws ?? (gameState.leagueDraws ?? 0);
      final losses = entry?.losses ?? (gameState.leagueLosses ?? 0);

      Navigator.of(context).popUntil((route) => route.isFirst);
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SeasonEndScreen(
            gameState: gameState,
            finalPosition: finalPosition,
            points: points,
            wins: wins,
            draws: draws,
            losses: losses,
            objectives: objectives,
          ),
        ),
      );
      return;
    }

    // Avanzar a la siguiente jornada para que el resto de pantallas
    // (calendario, entrenamiento, etc.) reflejen el progreso.
    final progress = ValueNotifier<String>('Procesando jornada...');
    var advanced = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: ValueListenableBuilder<String>(
                valueListenable: progress,
                builder: (context, value, _) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      SizedBox(height: r.s(16)),
                      Text(value),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    try {
      final newsGenerator = NewsGeneratorService(dataManager: dataManager);
      final aiManager = AIManager(dataManager);
      final teamAIManager = TeamAIManager(
        dataManager: dataManager,
        aiManager: aiManager,
        newsGenerator: newsGenerator,
      );

      final timeManager = TimeManager(
        database: dataManager.database,
        gameStateRepo: dataManager.gameStateRepository,
        matchRepo: dataManager.matchRepository,
        leagueRepo: dataManager.leagueRepository,
        teamRepo: dataManager.teamRepository,
        playerRepo: dataManager.playerRepository,
        tacticsRepo: dataManager.tacticsRepository,
        trainingRepo: dataManager.trainingWeekRepository,
        teamAIManager: teamAIManager,
        developmentEngine: PlayerDevelopmentEngine.legacy(dataManager),
        financialEngine: FinancialEngine.legacy(dataManager),
        objectivesTracker: ObjectivesTracker(
          objectivesRepo: dataManager.objectivesRepository,
          gameStateRepo: dataManager.gameStateRepository,
          leagueRepo: dataManager.leagueRepository,
          playerRepo: dataManager.playerRepository,
          transactionRepo: dataManager.transactionRepository,
        ),
        transferResponseService: TransferResponseService(
          transferRepo: dataManager.transferOfferRepository,
          messagesRepo: dataManager.messagesRepository,
          playerRepo: dataManager.playerRepository,
          gameStateRepo: dataManager.gameStateRepository,
          teamRepo: dataManager.teamRepository,
          transactionRepo: dataManager.transactionRepository,
          playerLoanRepo: dataManager.playerLoanRepository,
          // FIN-10-FIX: crear contrato al fichar.
          contractRepo: dataManager.contractRepository,
        ),
        youthAcademyManager: YouthAcademyManager(
          prospectsRepo: dataManager.youthProspectsRepository,
          playerRepo: dataManager.playerRepository,
          facilitiesRepo: dataManager.facilitiesRepository,
          gameStateRepo: dataManager.gameStateRepository,
        ),
        aiTransferService: AITransferService.legacy(
          dataManager: dataManager,
          newsGenerator: newsGenerator,
        ),
        moraleService: TeamMoraleService(dataManager: dataManager),
        newsGenerator: newsGenerator,
      );

      await timeManager.advanceGameweek(
        onProgress: (msg) {
          progress.value = msg;
        },
      );
      advanced = true;
    } catch (e) {
      debugPrint('❌ Error avanzando jornada desde LiveMatchScreen: $e');

      // F3-06-FIX: NO avanzar la jornada a ciegas si el procesamiento semanal
      // falló. Antes, el fallback (gameStateRepository.advanceGameweek) solo
      // incrementaba el contador: la jornada quedaba "saltada" — los partidos
      // CPU seguían 'scheduled' para siempre y finanzas/objetivos/tabla de esa
      // semana nunca se procesaban.
      //
      // SOFTLOCK-FIX: antes solo se mostraba un SnackBar efímero y el back
      // quedaba habilitado (advanced=false → sin popUntil). Al salir, TEM-09
      // bloqueaba el FAB para siempre porque el partido ya estaba 'finished'
      // y la jornada no avanzó (soft-lock total). Ahora el error es un ESTADO
      // persistente que bloquea la salida (_shouldBlockPop) y ofrece
      // REINTENTAR (el guard R4 se libera en el finally de TimeManager y el
      // partido ya está jugado, así que el reintento pasa la validación).
      if (!mounted) return;
      setState(() {
        _advanceError =
            'Error al procesar la jornada. La jornada NO fue avanzada.\n\n'
            'Detalles: $e';
      });
    } finally {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      progress.dispose();
    }

    if (!mounted) return;
    if (advanced) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.background(context);
    final surf = AppColors.surface2(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final primary = AppColors.primary;

    return PopScope(
      canPop: !_shouldBlockPop,
      onPopInvokedWithResult: _onPopInvokedWithResult,
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: surf,
          // Cuando el usuario eligió "Estadísticas", quitamos el botón volver
          // para obligar a usar el botón Continuar que sí llama a _handleContinueAfterMatch()
          // SOFTLOCK-FIX: también en estado de error de jornada (la salida sin
          // procesar deja la partida atascada).
          automaticallyImplyLeading:
              !_waitingForContinue && !_isSimulating && _advanceError == null,
          leading: (_waitingForContinue || _isSimulating || _advanceError != null)
              ? const SizedBox.shrink()
              : null,
          title: Text(
            (widget.match.competition ?? '').toUpperCase(),
            style: TextStyle(fontSize: r.sp(14), color: textP),
          ),
          centerTitle: true,
        ),
        body: _isLoading
            ? _buildLoadingState(primary)
            : _errorMessage != null
            ? _buildErrorState(textP, textS)
            : _advanceError != null
            ? _buildAdvanceErrorState(textP, textS)
            : _buildMatchContent(isDark, bg, surf, textP, textS, primary),
      ),
    );
  }

  /// SOFTLOCK-FIX: estado de error persistente cuando la jornada no pudo
  /// procesarse. Bloquea la salida (ver _shouldBlockPop) y ofrece reintento:
  /// el partido ya está guardado como 'finished', así que salir sin avanzar
  /// dejaba al FAB bloqueado con "Primero avanza la jornada" para siempre.
  Widget _buildAdvanceErrorState(Color textP, Color textS) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: DesignTokens.matchLive),
            SizedBox(height: r.s(16)),
            Text(
              'La jornada no pudo procesarse',
              style: TextStyle(
                fontSize: r.sp(18),
                fontWeight: FontWeight.bold,
                color: textP,
              ),
            ),
            SizedBox(height: r.s(8)),
            Text(
              _advanceError!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: r.sp(13), color: textS),
            ),
            SizedBox(height: r.s(24)),
            ElevatedButton.icon(
              onPressed: _isContinuing
                  ? null
                  : () async {
                      // F3-08-FIX: guard anti doble-tap (mismo patrón que el
                      // botón Continuar del diálogo de fin de partido).
                      if (_isContinuing) return;
                      _isContinuing = true;
                      try {
                        setState(() {
                          _advanceError = null;
                        });
                        await _handleContinueAfterMatch();
                      } finally {
                        _isContinuing = false;
                      }
                    },
              icon: const Icon(Icons.refresh_rounded, size: 20),
              label: const Text('REINTENTAR'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            SizedBox(height: r.s(8)),
            Text(
              'No cierres la app hasta que la jornada se procese correctamente.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: r.sp(12), color: textS),
            ),
          ],
        ),
      ),
    );
  }

  /// Loading state
  Widget _buildLoadingState(Color primary) {    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: primary),
          SizedBox(height: r.s(16)),
          Text('Cargando datos del partido...', style: TextStyle(fontSize: r.sp(14))),
        ],
      ),
    );
  }

  /// Error state
  Widget _buildErrorState(Color textP, Color textS) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: DesignTokens.matchLive),
            SizedBox(height: r.s(16)),
            Text(
              'Error',
              style: TextStyle(
                fontSize: r.sp(18),
                fontWeight: FontWeight.bold,
                color: textP,
              ),
            ),
            SizedBox(height: r.s(8)),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: r.sp(14), color: textS),
            ),
            SizedBox(height: r.s(24)),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('VOLVER'),
            ),
          ],
        ),
      ),
    );
  }

  /// Main match content
  Widget _buildMatchContent(
    bool isDark,
    Color bg,
    Color surf,
    Color textP,
    Color textS,
    Color primary,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Marcador y Estadísticas unificados
          _buildMatchInfo(surf, textP, textS, primary),
          SizedBox(height: r.s(24)),

          // Otros partidos de la jornada
          if (_otherMatches.isNotEmpty) _buildOtherMatches(surf, textP, textS),

          SizedBox(height: r.s(24)),

          // Ticker en vivo de otros partidos
          if (_isSimulating && _liveTickerEntries.isNotEmpty) ...[
            _buildLiveTicker(surf, textP, textS),
            SizedBox(height: r.s(24)),
          ],

          // Botón de simulación
          _buildSimulationButton(primary),

          SizedBox(height: r.s(24)),

          // Eventos del partido
          if (_matchEvents.isNotEmpty) _buildEvents(surf, textP, textS),
        ],
      ),
    );
  }

  /// Marcador y estadísticas unificados en un solo bloque
  Widget _buildMatchInfo(Color surf, Color textP, Color textS, Color primary) {
    final homeScore = _liveState?.homeScore ?? _finalResult?.homeScore ?? 0;
    final awayScore = _liveState?.awayScore ?? _finalResult?.awayScore ?? 0;
    final minute = _liveState?.currentMinute ?? (_isFinished ? 90 : 0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Minuto
          if (_isSimulating || _isFinished)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: _isFinished ? Colors.grey : AppColors.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _isFinished ? 'FT' : "$minute'",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: r.sp(14),
                ),
              ),
            ),
          SizedBox(height: r.s(16)),

          // Equipos y marcador
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // Equipo local
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _homeTeam!.shortName,
                      style: TextStyle(
                        fontSize: r.sp(16),
                        fontWeight: FontWeight.bold,
                        color: textP,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),

              // Marcador
              Text(
                '$homeScore - $awayScore',
                style: TextStyle(
                  fontSize: r.sp(48),
                  fontWeight: FontWeight.w900,
                  color: textP,
                ),
              ),

              // Equipo visitante
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _awayTeam!.shortName,
                      style: TextStyle(
                        fontSize: r.sp(16),
                        fontWeight: FontWeight.bold,
                        color: textP,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Estadísticas (si hay datos en vivo)
          if (_liveState != null) ...[
            SizedBox(height: r.s(24)),
            Divider(color: textS.withValues(alpha: 0.2), thickness: 1),
            SizedBox(height: r.s(16)),
            Text(
              'ESTADÍSTICAS',
              style: TextStyle(
                fontSize: r.sp(12),
                fontWeight: FontWeight.bold,
                color: textS,
                letterSpacing: 1.2,
              ),
            ),
            SizedBox(height: r.s(16)),
            _buildStatRow(
              'Posesión',
              '${_liveState!.homePossession}%',
              '${_liveState!.awayPossession}%',
              textP,
              primary,
            ),
            _buildStatRow(
              'Tiros',
              '${_liveState!.homeShots}',
              '${_liveState!.awayShots}',
              textP,
              primary,
            ),
            _buildStatRow(
              'Tiros a puerta',
              '${_liveState!.homeShotsOnTarget}',
              '${_liveState!.awayShotsOnTarget}',
              textP,
              primary,
            ),
            _buildStatRow(
              'Corners',
              '${_liveState!.homeCorners}',
              '${_liveState!.awayCorners}',
              textP,
              primary,
            ),
            _buildCardRow(
              'Tarjetas',
              _liveState!.homeYellowCards,
              _liveState!.homeRedCards,
              _liveState!.awayYellowCards,
              _liveState!.awayRedCards,
              textP,
            ),
          ],
        ],
      ),
    );
  }

  /// Fila especial para mostrar tarjetas con emojis
  Widget _buildCardRow(
    String label,
    int homeYellow,
    int homeRed,
    int awayYellow,
    int awayRed,
    Color textP,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          SizedBox(
            width: r.s(40),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (homeYellow > 0) ...[
                  Text('🟨', style: TextStyle(fontSize: r.sp(14))),
                  Text(
                    '$homeYellow',
                    style: TextStyle(
                      fontSize: r.sp(12),
                      fontWeight: FontWeight.bold,
                      color: textP,
                    ),
                  ),
                ],
                if (homeRed > 0) ...[
                  SizedBox(width: r.s(2)),
                  Text('🟥', style: TextStyle(fontSize: r.sp(14))),
                  Text(
                    '$homeRed',
                    style: TextStyle(
                      fontSize: r.sp(12),
                      fontWeight: FontWeight.bold,
                      color: textP,
                    ),
                  ),
                ],
                if (homeYellow == 0 && homeRed == 0)
                  Text(
                    '-',
                    style: TextStyle(
                      fontSize: r.sp(16),
                      fontWeight: FontWeight.bold,
                      color: textP,
                    ),
                  ),
              ],
            ),
          ),
          Text(label, style: TextStyle(fontSize: r.sp(14), color: textP)),
          SizedBox(
            width: r.s(40),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (awayYellow > 0) ...[
                  Text('🟨', style: TextStyle(fontSize: r.sp(14))),
                  Text(
                    '$awayYellow',
                    style: TextStyle(
                      fontSize: r.sp(12),
                      fontWeight: FontWeight.bold,
                      color: textP,
                    ),
                  ),
                ],
                if (awayRed > 0) ...[
                  SizedBox(width: r.s(2)),
                  Text('🟥', style: TextStyle(fontSize: r.sp(14))),
                  Text(
                    '$awayRed',
                    style: TextStyle(
                      fontSize: r.sp(12),
                      fontWeight: FontWeight.bold,
                      color: textP,
                    ),
                  ),
                ],
                if (awayYellow == 0 && awayRed == 0)
                  Text(
                    '-',
                    style: TextStyle(
                      fontSize: r.sp(16),
                      fontWeight: FontWeight.bold,
                      color: textP,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatRow(
    String label,
    String homeValue,
    String awayValue,
    Color textP,
    Color primary,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          SizedBox(
            width: r.s(40),
            child: Text(
              homeValue,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: r.sp(16),
                fontWeight: FontWeight.bold,
                color: textP,
              ),
            ),
          ),
          Text(label, style: TextStyle(fontSize: r.sp(14), color: textP)),
          SizedBox(
            width: r.s(40),
            child: Text(
              awayValue,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: r.sp(16),
                fontWeight: FontWeight.bold,
                color: textP,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Widget que muestra los otros partidos de la jornada con marcadores en vivo
  Widget _buildOtherMatches(Color surf, Color textP, Color textS) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.sports_soccer,
                size: 18,
                color: _isSimulating ? DesignTokens.matchLive : AppColors.primary,
              ),
              SizedBox(width: r.s(8)),
              Text(
                _isSimulating
                    ? 'Otros partidos · EN VIVO'
                    : 'Otros partidos de la jornada',
                style: TextStyle(
                  fontSize: r.sp(14),
                  fontWeight: FontWeight.bold,
                  color: textP,
                ),
              ),
              if (_isSimulating) ...[
                SizedBox(width: r.s(6)),
                Container(
                  width: r.s(8),
                  height: r.s(8),
                  decoration: const BoxDecoration(
                    color: DesignTokens.matchLive,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: r.s(12)),
          ...(_otherMatches.map((match) {
            final result = _otherMatchResults[match.id];
            final timeline = _otherMatchTimelines[match.id];
            final isFinished = result != null;
            final isLive = _isSimulating && timeline != null && !isFinished;

            final scoreText = isFinished
                ? '${result.homeScore} - ${result.awayScore}'
                : isLive
                ? '${timeline.homeScore} - ${timeline.awayScore}'
                : '- - -';

            final scoreBg = isFinished
                ? AppColors.primary.withValues(alpha: 0.10)
                : isLive
                ? DesignTokens.matchLive.withValues(alpha: 0.12)
                : Colors.grey.withValues(alpha: 0.10);

            final scoreColor = isFinished
                ? AppColors.primary
                : isLive
                ? DesignTokens.matchLive
                : textS;

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(
                      match.homeTeamName,
                      style: TextStyle(
                        fontSize: r.sp(12),
                        color: textP,
                        fontWeight: (isFinished || isLive)
                            ? FontWeight.normal
                            : FontWeight.w300,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(width: r.s(8)),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scoreBg,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isLive)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Container(
                              width: r.s(5),
                              height: r.s(5),
                              decoration: const BoxDecoration(
                                color: DesignTokens.matchLive,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        Text(
                          scoreText,
                          style: TextStyle(
                            fontSize: r.sp(12),
                            fontWeight: FontWeight.bold,
                            color: scoreColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: r.s(8)),
                  Expanded(
                    flex: 4,
                    child: Text(
                      match.awayTeamName,
                      style: TextStyle(
                        fontSize: r.sp(12),
                        color: textP,
                        fontWeight: (isFinished || isLive)
                            ? FontWeight.normal
                            : FontWeight.w300,
                      ),
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
            );
          }).toList()),
        ],
      ),
    );
  }

  /// Botón de simulación
  Widget _buildSimulationButton(Color primary) {
    // Si el usuario presionó "Estadísticas", mostrar botón Continuar activo
    if (_waitingForContinue) {
      return SizedBox(
        width: double.infinity,
        height: r.s(56),
        child: ElevatedButton.icon(
          onPressed: () async {
            // F3-08-FIX: guard anti doble-tap.
            if (_isContinuing) return;
            _isContinuing = true;
            try {
              await _handleContinueAfterMatch();
            } finally {
              _isContinuing = false;
            }
          },
          icon: const Icon(
            Icons.arrow_forward_rounded,
            size: 20,
            color: Colors.white,
          ),
          label: Text(
            'CONTINUAR',
            style: TextStyle(
              fontSize: r.sp(16),
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: primary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      );
    }

    final bool isEnabled = !_isSimulating && !_isFinished;

    return SizedBox(
      width: double.infinity,
      height: r.s(56),
      child: ElevatedButton(
        onPressed: isEnabled ? _startSimulation : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          disabledBackgroundColor: Colors.grey,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: _isSimulating
            ? SizedBox(
                height: r.s(24),
                width: r.s(24),
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : Text(
                _isFinished ? 'PARTIDO FINALIZADO' : 'INICIAR PARTIDO',
                style: TextStyle(
                  fontSize: r.sp(16),
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }

  /// Eventos del partido
  Widget _buildEvents(Color surf, Color textP, Color textS) {
    // Crear lista de eventos con inicio y final
    final allEvents = <Widget>[];

    // 1. Evento de inicio del partido
    allEvents.add(
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: r.s(40),
              child: Text(
                "1'",
                style: TextStyle(
                  fontSize: r.sp(12),
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ),
            Icon(Icons.play_circle_outline, size: 16, color: Colors.green),
            SizedBox(width: r.s(8)),
            Expanded(
              child: Text(
                '⚽ Inicio del partido',
                style: TextStyle(
                  fontSize: r.sp(12),
                  color: textP,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    // 2. Eventos del partido (ordenados cronológicamente)
    final sortedEvents = List.from(_matchEvents)
      ..sort((a, b) => a.minute.compareTo(b.minute));

    allEvents.addAll(
      sortedEvents.map((event) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              SizedBox(
                width: r.s(40),
                child: Text(
                  "${event.minute}'",
                  style: TextStyle(
                    fontSize: r.sp(12),
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
              Icon(
                _getEventIcon(event.type.toString()),
                size: 16,
                color: textS,
              ),
              SizedBox(width: r.s(8)),
              Expanded(
                child: Text(
                  event.description,
                  style: TextStyle(fontSize: r.sp(12), color: textP),
                ),
              ),
            ],
          ),
        );
      }),
    );

    // 3. Evento de final del partido
    allEvents.add(
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: r.s(40),
              child: Text(
                "FT",
                style: TextStyle(
                  fontSize: r.sp(12),
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                ),
              ),
            ),
            Icon(Icons.flag, size: 16, color: DesignTokens.matchLive),
            SizedBox(width: r.s(8)),
            Expanded(
              child: Text(
                '🏁 Final del partido',
                style: TextStyle(
                  fontSize: r.sp(12),
                  color: textP,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'EVENTOS',
            style: TextStyle(
              fontSize: r.sp(12),
              fontWeight: FontWeight.bold,
              color: textS,
              letterSpacing: 1.2,
            ),
          ),
          SizedBox(height: r.s(12)),
          // Contenedor con scroll para eventos
          ConstrainedBox(
            constraints: const BoxConstraints(
              maxHeight: 300, // Altura máxima para scroll
            ),
            child: SingleChildScrollView(child: Column(children: allEvents)),
          ),
        ],
      ),
    );
  }

  IconData _getEventIcon(String type) {
    final t = type.toLowerCase();
    if (t.contains('goal')) return Icons.sports_soccer;
    if (t.contains('yellow')) return Icons.square;
    if (t.contains('red')) return Icons.square_rounded;
    if (t.contains('penalty')) return Icons.sports_score;
    if (t.contains('substitution')) return Icons.swap_horiz;
    if (t.contains('injury')) return Icons.healing;
    if (t.contains('foul')) return Icons.sports;
    if (t.contains('corner')) return Icons.flag;
    if (t.contains('save')) return Icons.shield;
    if (t.contains('chance') || t.contains('shot')) return Icons.ads_click;
    return Icons.circle;
  }

  // ── Live Other-Match Simulation ────────────────────────────────────────────

  /// Genera timelines de eventos aleatorios para cada partido CPU
  void _generateOtherMatchTimelines() {
    _otherMatchTimelines.clear();
    _liveTickerEntries.clear();
    _lastTickerMinute = -1;

    final rng = Random();

    for (final match in _otherMatches) {
      if (match.status == 'finished') continue;

      final events = <_ScheduledMatchEvent>[];

      // Goles (distribución realista)
      final totalGoals = _randomGoals(rng) + _randomGoals(rng);
      for (int i = 0; i < totalGoals; i++) {
        events.add(
          _ScheduledMatchEvent(
            minute: 3 + rng.nextInt(87),
            type: 'goal',
            isHome: rng.nextBool(),
          ),
        );
      }

      // Tarjetas amarillas (1-5)
      final yellows = 1 + rng.nextInt(4);
      for (int i = 0; i < yellows; i++) {
        events.add(
          _ScheduledMatchEvent(
            minute: 5 + rng.nextInt(85),
            type: 'yellow',
            isHome: rng.nextBool(),
          ),
        );
      }

      // Tarjeta roja (~10% de probabilidad)
      if (rng.nextDouble() < 0.10) {
        events.add(
          _ScheduledMatchEvent(
            minute: 30 + rng.nextInt(60),
            type: 'red',
            isHome: rng.nextBool(),
          ),
        );
      }

      events.sort((a, b) => a.minute.compareTo(b.minute));
      _otherMatchTimelines[match.id] = _OtherMatchTimeline(
        match: match,
        events: events,
      );
    }

    debugPrint(
      '📅 Timelines generados: ${_otherMatchTimelines.length} partidos CPU',
    );
  }

  /// Revela eventos de otros partidos hasta el minuto dado
  void _processOtherMatchEventsUpToMinute(int minute) {
    if (minute <= _lastTickerMinute) return;

    final newEntries = <_LiveTickerEntry>[];

    for (final timeline in _otherMatchTimelines.values) {
      for (final event in timeline.events) {
        if (event.minute > minute) break; // lista ordenada → podemos parar
        if (event.minute <= _lastTickerMinute) continue; // ya procesado

        String text;
        if (event.type == 'goal') {
          if (event.isHome) {
            timeline.homeScore++;
          } else {
            timeline.awayScore++;
          }
          final scorer = event.isHome
              ? timeline.match.homeTeamName
              : timeline.match.awayTeamName;
          text =
              '⚽ GOL! ${_abbr(scorer)} '
              '(${timeline.homeScore}-${timeline.awayScore})';
        } else if (event.type == 'yellow') {
          final team = event.isHome
              ? timeline.match.homeTeamName
              : timeline.match.awayTeamName;
          text = '🟨 Tarjeta amarilla · ${_abbr(team)}';
        } else {
          final team = event.isHome
              ? timeline.match.homeTeamName
              : timeline.match.awayTeamName;
          text = '🟥 ¡Expulsado! · ${_abbr(team)}';
        }

        newEntries.add(
          _LiveTickerEntry(minute: event.minute, text: text, type: event.type),
        );
      }
    }

    if (newEntries.isNotEmpty) {
      newEntries.sort((a, b) => b.minute.compareTo(a.minute));
      _liveTickerEntries.insertAll(0, newEntries);
      if (_liveTickerEntries.length > 15) {
        _liveTickerEntries.removeRange(15, _liveTickerEntries.length);
      }
    }

    _lastTickerMinute = minute;
  }

  /// Abrevia el nombre del equipo para el ticker
  String _abbr(String name) {
    if (name.length <= 12) return name;
    final words = name.split(' ').where((w) => w.length > 2).toList();
    if (words.isEmpty) return name.substring(0, min(10, name.length));
    if (words.length == 1) {
      return words[0].substring(0, min(10, words[0].length));
    }
    return words.map((w) => w.substring(0, min(3, w.length))).join('.');
  }

  /// Finaliza los timelines de otros partidos SOLO a nivel de UI.
  ///
  /// FIX-AUDIT-A11: antes este método PERSISTÍA en BD los marcadores del
  /// timeline aleatorio (updateMatch 'finished' + updateMatchResult +
  /// markStandingsApplied). Al quedar 'finished', TimeManager.advanceGameweek
  /// los SALTABA (solo simula los 'scheduled') → toda la jornada se decidía
  /// con ruido aleatorio de la capa vista, sin MatchEngine, sin stats, sin
  /// eventos y sin lesiones, contaminando la clasificación oficial.
  ///
  /// Ahora la vista únicamente completa su estado local para mostrar
  /// resultados provisionales en pantalla; el resultado OFICIAL lo simula y
  /// persiste TimeManager durante el avance de jornada (fase 3/4), igual que
  /// cuando se juega desde MatchSimulationScreen.
  Future<void> _saveOtherMatchResults(DataManager dataManager) async {
    try {
      // Asegurar que todos los eventos hasta el minuto 90 estén procesados
      // (solo para el ticker/resultados visuales de esta pantalla).
      _processOtherMatchEventsUpToMinute(90);

      int prepared = 0;
      for (final timeline in _otherMatchTimelines.values) {
        if (!mounted) return;
        setState(() {
          _otherMatchResults[timeline.match.id] = MatchResult(
            matchId: timeline.match.id,
            homeTeamId: timeline.match.homeTeamId,
            awayTeamId: timeline.match.awayTeamId,
            homeTeamName: timeline.match.homeTeamName,
            awayTeamName: timeline.match.awayTeamName,
            homeScore: timeline.homeScore,
            awayScore: timeline.awayScore,
            homePossession: 50,
            awayPossession: 50,
            homeShots: 0,
            awayShots: 0,
            homeShotsOnTarget: 0,
            awayShotsOnTarget: 0,
            homePasses: 0,
            awayPasses: 0,
            homeCorners: 0,
            awayCorners: 0,
            homeFouls: 0,
            awayFouls: 0,
            homeYellowCards: 0,
            awayYellowCards: 0,
            homeRedCards: 0,
            awayRedCards: 0,
            events: const [],
            winner: MatchResult.determineWinner(
              timeline.homeScore,
              timeline.awayScore,
            ),
          );
        });
        prepared++;
      }

      debugPrint(
        '📺 $prepared resultados provisionales preparados (persistencia '
        'oficial delegada a TimeManager.advanceGameweek)',
      );
    } catch (e) {
      debugPrint('❌ Error preparando resultados de otros partidos: $e');
    }
  }

  /// Ticker de eventos en vivo de otros partidos
  Widget _buildLiveTicker(Color surf, Color textP, Color textS) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: DesignTokens.matchLive.withValues(alpha: 0.4), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: r.s(8),
                height: r.s(8),
                decoration: const BoxDecoration(
                  color: DesignTokens.matchLive,
                  shape: BoxShape.circle,
                ),
              ),
              SizedBox(width: r.s(6)),
              Text(
                'EN VIVO · Novedades de la jornada',
                style: TextStyle(
                  fontSize: r.sp(12),
                  fontWeight: FontWeight.bold,
                  color: DesignTokens.matchLive,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          SizedBox(height: r.s(10)),
          ..._liveTickerEntries
              .take(8)
              .map(
                (entry) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: r.s(32),
                        child: Text(
                          "${entry.minute}'",
                          style: TextStyle(
                            fontSize: r.sp(11),
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          entry.text,
                          style: TextStyle(fontSize: r.sp(12), color: textP),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

// ── Helper classes for live other-match simulation ─────────────────────────

/// Evento programado dentro del timeline de un partido CPU
class _ScheduledMatchEvent {
  final int minute;
  final String type; // 'goal' | 'yellow' | 'red'
  final bool isHome;

  const _ScheduledMatchEvent({
    required this.minute,
    required this.type,
    required this.isHome,
  });
}

/// Timeline completo de un partido CPU para simulación en vivo
class _OtherMatchTimeline {
  final db.Matche match;
  int homeScore = 0;
  int awayScore = 0;
  final List<_ScheduledMatchEvent> events;

  _OtherMatchTimeline({required this.match, required this.events});
}

/// Entrada del ticker en vivo
class _LiveTickerEntry {
  final int minute;
  final String text;
  final String type;

  const _LiveTickerEntry({
    required this.minute,
    required this.text,
    required this.type,
  });
}

