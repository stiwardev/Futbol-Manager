import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/design_tokens.dart';
import '../../core/utils/responsive.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../../core/engine/match_engine.dart';
import '../../core/engine/models/match_state.dart';
import '../../core/engine/models/match_result.dart';
import '../../core/engine/models/team_with_players.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MatchSimulationScreen extends StatefulWidget {
  const MatchSimulationScreen({super.key});

  @override
  State<MatchSimulationScreen> createState() => _MatchSimulationScreenState();
}

class _MatchSimulationScreenState extends State<MatchSimulationScreen> {
  // Estado de simulación
  bool _isSimulating = false;
  bool _isPaused = false;
  double _simulationSpeed = 1.0; // 0.5x, 1x, 2x, 3x
  bool _showDetailedStats = true;
  bool _autoScroll = false;

  // Datos de simulación actual
  MatchState? _currentMatchState;
  final MatchEngine _matchEngine = MatchEngine.legacy();

  // Scroll controller para auto-scroll
  final ScrollController _scrollController = ScrollController();

  // Efecto de gol
  bool _showGoalEffect = false;
  String _goalTeamSide = 'home'; // 'home' o 'away'
  int _lastHomeScore = 0;
  int _lastAwayScore = 0;
  Timer? _goalEffectTimer;

  // Cache de stats para evitar recrear Future en cada build
  String? _cachedStatsMatchId;
  Future<List<db.MatchStat>>? _cachedStatsFuture;

  Responsive get r => Responsive.of(context);

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _goalEffectTimer?.cancel();
    super.dispose();
  }

  void _triggerGoalEffect() {
    if (!mounted) return;

    setState(() {
      _showGoalEffect = true;
    });

    // Ocultar el efecto después de 1.5 segundos
    _goalEffectTimer?.cancel();
    _goalEffectTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() {
          _showGoalEffect = false;
        });
      }
    });
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    // FIX-AUDIT-M(C4): setState tras await sin chequear mounted → excepción
    // "setState() called after dispose()" si el usuario abre y cierra la
    // pantalla rápidamente (el await de SharedPreferences cede el event loop).
    if (!mounted) return;
    setState(() {
      _simulationSpeed = prefs.getDouble('match_sim_speed') ?? 1.0;
      _showDetailedStats = prefs.getBool('match_show_stats') ?? true;
      _autoScroll = prefs.getBool('match_auto_scroll') ?? false;
    });
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('match_sim_speed', _simulationSpeed);
    await prefs.setBool('match_show_stats', _showDetailedStats);
    await prefs.setBool('match_auto_scroll', _autoScroll);
  }

  Future<void> _startSimulation(
    BuildContext context,
    db.Matche match,
    void Function(String message) showError,
  ) async {
    if (_isSimulating) return;

    setState(() {
      _isSimulating = true;
      _isPaused = false;
      _lastHomeScore = 0;
      _lastAwayScore = 0;
    });

    // FIX-AUDIT-C4: capturado fuera del try para que el catch pueda
    // restaurar el partido a 'scheduled' si la simulación falla.
    final dataManager = DataManagerProvider.of(context);

    try {
      // P0.1: Validaciones pre-partido
      final gameState = await dataManager.gameStateRepository.getGameState();
      if (gameState == null) {
        throw Exception(
          'No hay estado de juego inicializado. Selecciona un equipo primero.',
        );
      }

      // Validar táctica activa
      final activeTactic = await dataManager.tacticsRepository
          .getActiveTactic();
      if (activeTactic == null) {
        throw Exception(
          'No hay táctica activa configurada. Crea y activa una táctica primero.',
        );
      }

      // Validar que la táctica tenga exactamente 11 jugadores asignados
      final playerPositions = await dataManager.tacticsRepository
          .getPlayerPositions(activeTactic.id);
      if (playerPositions.length != 11) {
        throw Exception(
          'La táctica activa no tiene 11 jugadores asignados. Completa la formación.',
        );
      }

      // Validar que todos los IDs de jugadores existan
      for (final position in playerPositions) {
        final player = await dataManager.playerRepository.getPlayer(
          position.playerId,
        );
        if (player == null) {
          throw Exception(
            'Jugador asignado en táctica no encontrado: ${position.playerId}',
          );
        }
      }

      // Cargar equipos con jugadores
      final homeTeamWithPlayers = await dataManager.teamRepository
          .getTeamWithPlayers(match.homeTeamId, dataManager.playerRepository);
      final awayTeamWithPlayers = await dataManager.teamRepository
          .getTeamWithPlayers(match.awayTeamId, dataManager.playerRepository);

      if (homeTeamWithPlayers == null || awayTeamWithPlayers == null) {
        throw Exception('No se pudieron cargar los equipos');
      }

      // Cargar tácticas (usar táctica activa del usuario o defecto)
      // M1-FIX: la táctica del usuario debe ir al EQUIPO DEL USUARIO, no
      // siempre al local. Antes se asignaba SIEMPRE al local → de visitante el
      // usuario jugaba con la táctica CPU por defecto y el rival local usaba la
      // táctica personalizada del usuario (ventaja táctica invertida).
      final isUserHome =
          gameState.teamId != null && match.homeTeamId == gameState.teamId;
      final homeTactic = isUserHome ? activeTactic : _getDefaultTactic();
      final awayTactic = isUserHome ? _getDefaultTactic() : activeTactic;

      // Todas las validaciones y carga de datos pasaron: marcar como 'live'
      await dataManager.matchRepository.updateMatch(match.id, status: 'live');

      // LINEUP-FIX: pasar el XI guardado del usuario; el rival CPU usa el XI
      // auto-seleccionado del motor.
      final userXI = playerPositions.map((p) => p.playerId).toSet();

      // Simular partido
      final result = await _matchEngine.simulateMatch(
        matchId: match.id,
        homeTeam: homeTeamWithPlayers,
        awayTeam: awayTeamWithPlayers,
        homeTactic: homeTactic,
        awayTactic: awayTactic,
        homeStartingXI: isUserHome ? userXI : null,
        awayStartingXI: isUserHome ? null : userXI,
        onMinuteUpdate: (matchState) {
          if (!_isPaused && mounted) {
            // Detectar si hay un gol nuevo
            final hasNewGoal =
                matchState.homeScore != _lastHomeScore ||
                matchState.awayScore != _lastAwayScore;

            if (hasNewGoal) {
              // Determinar qué equipo anotó
              if (matchState.homeScore > _lastHomeScore) {
                _goalTeamSide = 'home';
              } else {
                _goalTeamSide = 'away';
              }
              _lastHomeScore = matchState.homeScore;
              _lastAwayScore = matchState.awayScore;

              // Activar efecto de gol
              _triggerGoalEffect();
            }

            setState(() {
              _currentMatchState = matchState;
            });

            // Auto-scroll si está activado
            if (_autoScroll && _scrollController.hasClients) {
              _scrollController.animateTo(
                _scrollController.position.maxScrollExtent,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
              );
            }
          }
        },
        // Optimización de memoria: persiste eventos incrementalmente
        onEventsBatch: (matchId, events) async {
          if (mounted) {
            await dataManager.matchRepository.batchInsertMatchEvents(
              matchId,
              events,
            );
          }
        },
        onHalfTime: (matchState) async {
          await _showHalfTimeDialog(context, matchState, dataManager);
        },
        fastMode: _simulationSpeed >= 2.0,
        // FIX-AUDIT-A7(sim): pausa y velocidad REALES delegadas al motor.
        // Antes _togglePause solo congelaba la UI (el motor seguía y al
        // reanudar el partido aparecía saltado) y cambiar la velocidad x1↔x3
        // durante el partido no tenía efecto.
        shouldPause: () async => _isPaused,
        useFastMode: () => _simulationSpeed >= 2.0,
      );

      // Guardar resultado en BD
      await _saveMatchResult(
        dataManager,
        match.id,
        result,
        homeTeamWithPlayers,
        awayTeamWithPlayers,
      );

      // Actualizar standings para el partido del usuario
      final freshMatch = await dataManager.matchRepository.getMatch(match.id);
      final alreadyApplied = freshMatch?.standingsApplied ?? false;
      if (!alreadyApplied) {
        await dataManager.leagueRepository.updateMatchResult(
          competitionId: match.competition ?? '',
          homeTeamId: match.homeTeamId,
          awayTeamId: match.awayTeamId,
          homeScore: result.homeScore,
          awayScore: result.awayScore,
        );
        await dataManager.matchRepository.markStandingsApplied(match.id);
      }

      if (!mounted) return;

      setState(() {
        _isSimulating = false;
        // Invalidar caché de stats: ahora sí hay datos en BD que mostrar
        _cachedStatsMatchId = null;
      });
    } catch (e) {
      if (!mounted) return;

      // FIX-AUDIT-C4: si la simulación falló después de marcar el partido
      // como 'live' (línea de updateMatch previa a simulateMatch), restaurar
      // 'scheduled'. Antes el partido quedaba 'live' en BD para siempre y al
      // reabrir la pantalla el botón del pie solo alternaba una pausa
      // cosmética (_togglePause sin motor activo) → imposible volver a jugar.
      try {
        await dataManager.matchRepository.updateMatch(
          match.id,
          status: 'scheduled',
        );
      } catch (restoreError) {
        debugPrint(
          '⚠️ No se pudo restaurar el partido a scheduled: $restoreError',
        );
      }

      setState(() {
        _isSimulating = false;
      });
      showError('Error al simular: $e');
    }
  }

  Future<void> _saveMatchResult(
    DataManager dataManager,
    String matchId,
    MatchResult result,
    TeamWithPlayers homeTeam,
    TeamWithPlayers awayTeam,
  ) async {
    // Calcular passAccuracy basado en rating promedio y posesión
    final homePassAccuracy = _calculatePassAccuracy(
      homeTeam.players,
      result.homePossession,
    );
    final awayPassAccuracy = _calculatePassAccuracy(
      awayTeam.players,
      result.awayPossession,
    );

    // Calcular offsides basado en ataque del equipo
    final homeOffsides = _calculateOffsides(homeTeam.players, result.homeShots);
    final awayOffsides = _calculateOffsides(awayTeam.players, result.awayShots);

    // Actualizar resultado del partido
    await dataManager.matchRepository.updateMatch(
      matchId,
      homeScore: result.homeScore,
      awayScore: result.awayScore,
      status: 'finished',
    );

    // Guardar estadísticas
    await dataManager.matchRepository.saveMatchStats(
      matchId: matchId,
      teamSide: 'home',
      possession: result.homePossession.toDouble(),
      shots: result.homeShots,
      shotsOnTarget: result.homeShotsOnTarget,
      passes: result.homePasses,
      passAccuracy: homePassAccuracy.toDouble(),
      corners: result.homeCorners,
      fouls: result.homeFouls,
      yellowCards: result.homeYellowCards,
      redCards: result.homeRedCards,
      offsides: homeOffsides,
      expectedGoals: result.homeXg ?? 0.0,
    );

    await dataManager.matchRepository.saveMatchStats(
      matchId: matchId,
      teamSide: 'away',
      possession: result.awayPossession.toDouble(),
      shots: result.awayShots,
      shotsOnTarget: result.awayShotsOnTarget,
      passes: result.awayPasses,
      passAccuracy: awayPassAccuracy.toDouble(),
      corners: result.awayCorners,
      fouls: result.awayFouls,
      yellowCards: result.awayYellowCards,
      redCards: result.awayRedCards,
      offsides: awayOffsides,
      expectedGoals: result.awayXg ?? 0.0,
    );

    // Guardar eventos (goles, tarjetas, etc.)
    for (final event in result.events) {
      await dataManager.matchRepository.addMatchEvent(
        matchId: matchId,
        minute: event.minute,
        eventType: event.type.toString().split('.').last,
        playerId: event.playerId,
        secondaryPlayerId: event.secondaryPlayerId,
        description: event.description,
        teamSide: event.teamSide,
      );
    }

    // Note: Auto-simulation of remaining CPU matches is now handled
    // centrally by TimeManager when advancing gameweek
  }

  /// Crea una táctica por defecto para equipos CPU
  db.Tactic _getDefaultTactic() {
    return db.Tactic(
      id: 'cpu_default',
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

  int _calculatePassAccuracy(List<db.Player> players, int possession) {
    if (players.isEmpty) return 70; // Default

    // Rating promedio del equipo (50-85 típicamente)
    final avgRating =
        players.map((p) => p.rating).reduce((a, b) => a + b) / players.length;

    // Base accuracy from rating: 60-90%
    // Rating 50 → 60%, Rating 85 → 90%
    double baseAccuracy = 60 + ((avgRating - 50) / 35) * 30;
    baseAccuracy = baseAccuracy.clamp(60.0, 90.0);

    // Bonus por mayor posesión: +/- 5%
    // Possession 30 → -5%, Possession 70 → +5%
    final possessionBonus = ((possession - 50) / 20) * 5;

    final finalAccuracy = (baseAccuracy + possessionBonus).clamp(55.0, 95.0);
    return finalAccuracy.round();
  }

  /// Calcula offsides basado en rating ofensivo y tiros intentados
  int _calculateOffsides(List<db.Player> players, int shots) {
    if (players.isEmpty || shots == 0) return 0;

    // Calcular rating ofensivo (delanteros y medios)
    final offensivePlayers = players
        .where(
          (p) =>
              p.position.toLowerCase().contains('delantero') ||
              p.position.toLowerCase().contains('medio'),
        )
        .toList();

    if (offensivePlayers.isEmpty) return 0;

    final avgOffensiveRating =
        offensivePlayers.map((p) => p.rating).reduce((a, b) => a + b) /
        offensivePlayers.length;

    // Equipos más ofensivos tienden a más offsides
    // Usar shots como indicador de intensidad ofensiva
    // Typical: 1-4 offsides por partido
    final baseProbability = shots / 15.0; // 15 shots → ~1 offside
    final ratingFactor = (avgOffensiveRating / 70).clamp(0.8, 1.3);

    final expectedOffsides = (baseProbability * ratingFactor).clamp(0.0, 6.0);

    // Agregar variación aleatoria
    final random = Random().nextDouble();
    return (expectedOffsides + (random * 2 - 1)).round().clamp(0, 6);
  }

  void _togglePause() {
    setState(() {
      _isPaused = !_isPaused;
    });
  }

  void _changeSpeed() {
    setState(() {
      if (_simulationSpeed == 0.5) {
        _simulationSpeed = 1.0;
      } else if (_simulationSpeed == 1.0) {
        _simulationSpeed = 2.0;
      } else if (_simulationSpeed == 2.0) {
        _simulationSpeed = 3.0;
      } else {
        _simulationSpeed = 0.5;
      }
    });
    _saveSettings();
  }

  Future<void> _showHalfTimeDialog(
    BuildContext context,
    MatchState matchState,
    DataManager dataManager,
  ) async {
    final tactics = await dataManager.tacticsRepository.getAllTactics();
    // Ensure selectedTactic is an instance from the tactics list (same reference)
    // to avoid DropdownButton value/items identity mismatch
    final currentTacticId = matchState.homeTactic.id;
    db.Tactic? selectedTactic =
        tactics.where((t) => t.id == currentTacticId).firstOrNull ??
        tactics.firstOrNull;

    if (!context.mounted) return;
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Medio Tiempo'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Resultado: ${matchState.homeScore} - ${matchState.awayScore}',
                  ),
                  SizedBox(height: r.s(16)),
                  const Text('Cambiar táctica para el segundo tiempo:'),
                  DropdownButton<db.Tactic>(
                    value: selectedTactic,
                    items: tactics.map((tactic) {
                      return DropdownMenuItem<db.Tactic>(
                        value: tactic,
                        child: Text(tactic.name),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setState(() {
                        selectedTactic = value;
                      });
                    },
                  ),
                ],
              ),
              actions: [
                ElevatedButton(
                  onPressed: () {
                    if (selectedTactic != null) {
                      matchState.setSecondHalfTactic('home', selectedTactic!);
                    }
                    Navigator.of(dialogContext).pop();
                  },
                  child: const Text('Iniciar Segundo Tiempo'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final Color bg = AppColors.background(context);
    final Color surf = AppColors.surface2(context);
    final Color headerBg = AppColors.surface(context);
    final Color footerBg = AppColors.surface(context);
    final Color textP = AppColors.textP(context);
    final Color textS = AppColors.textS(context);
    final Color borderCol = AppColors.div(context);
    final Color chipBg = AppColors.surface2(context);
    final Color primary = AppColors.primary;
    final dataManager = DataManagerProvider.of(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: StreamBuilder<List<db.Matche>>(
          stream: dataManager.matchRepository.watchMatches(),
          builder: (context, matchesSnapshot) {
            if (matchesSnapshot.connectionState == ConnectionState.waiting) {
              return Center(child: CircularProgressIndicator(color: primary));
            }

            final matches = matchesSnapshot.data ?? [];

            int extractGameweek(String matchDate) {
              final regex = RegExp(r'GW(\d+)');
              final m = regex.firstMatch(matchDate);
              return m != null ? int.tryParse(m.group(1) ?? '') ?? 0 : 0;
            }

            db.Matche? pickMaxGameweek(Iterable<db.Matche> input) {
              db.Matche? best;
              int bestGw = -1;
              for (final m in input) {
                final gw = extractGameweek(m.matchDate);
                if (best == null || gw > bestGw) {
                  best = m;
                  bestGw = gw;
                }
              }
              return best;
            }

            db.Matche? pickMinGameweek(Iterable<db.Matche> input) {
              db.Matche? best;
              int bestGw = 1 << 30;
              for (final m in input) {
                final gw = extractGameweek(m.matchDate);
                if (best == null || gw < bestGw) {
                  best = m;
                  bestGw = gw;
                }
              }
              return best;
            }

            final finished = matches.where((m) => m.status == 'finished');
            final scheduled = matches.where((m) => m.status == 'scheduled');
            final live = matches.where((m) => m.status == 'live');
            // Prioridad: partido EN VIVO (la simulación actual) → próximo
            // programado → último finalizado. Antes pickMaxGameweek(finished)
            // seleccionaba el partido de la semana pasada a mitad de
            // simulación y el partido 'live' quedaba excluido de ambos filtros,
            // haciendo que la cabecera "saltara" a otro fixture.
            final activeMatch = live.isNotEmpty
                ? pickMaxGameweek(live)
                : scheduled.isNotEmpty
                    ? pickMinGameweek(scheduled)
                    : pickMaxGameweek(finished);

            if (activeMatch == null) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.sports_soccer_rounded,
                      size: 64,
                      color: textP.withValues(alpha: 0.3),
                    ),
                    SizedBox(height: r.s(16)),
                    Text(
                      'No hay partidos disponibles',
                      style: TextStyle(fontSize: r.sp(16), color: textP),
                    ),
                  ],
                ),
              );
            }

            return _buildMatchContent(
              context,
              isDark,
              bg,
              surf,
              headerBg,
              footerBg,
              textP,
              textS,
              borderCol,
              chipBg,
              primary,
              activeMatch,
            );
          },
        ),
      ),
    );
  }

  Widget _buildMatchContent(
    BuildContext context,
    bool isDark,
    Color bg,
    Color surf,
    Color headerBg,
    Color footerBg,
    Color textP,
    Color textS,
    Color borderCol,
    Color chipBg,
    Color primary,
    db.Matche match,
  ) {
    return Stack(
      children: [
        Column(
          children: [
            // ── Header ──────────────────────────────────────
            Container(
              decoration: BoxDecoration(
                color: headerBg,
                border: Border(bottom: BorderSide(color: borderCol)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 6,
                  ),
                ],
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back, color: textP),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          (match.competition ?? '').toUpperCase(),
                          style: TextStyle(
                            fontSize: r.sp(13),
                            fontWeight: FontWeight.w500,
                            color: textS,
                            letterSpacing: 1.2,
                          ),
                        ),
                        if (match.status == 'live') _LiveBadge(weekLabel: match.matchDate),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.settings_rounded, color: textP),
                    onPressed: () => _showSettingsDialog(context),
                  ),
                ],
              ),
            ),

            // ── Scrollable Body ──────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  children: [
                    // ── Match hero section ──────────────────
                    Container(
                      decoration: BoxDecoration(
                        gradient: isDark
                            ? const LinearGradient(
                                colors: [
                                  AppColors.backgroundDark,
                                  Colors.transparent,
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              )
                            : const LinearGradient(
                                colors: [Colors.white, Colors.transparent],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                      child: Column(
                        children: [
                          // Teams + Score
                          Row(
                            children: [
                              // Home team
                              Expanded(
                                child: Column(
                                  children: [
                                    _teamBadge(
                                      match.homeTeamName,
                                      'HOME',
                                      isDark,
                                    ),
                                    SizedBox(height: r.s(6)),
                                    Text(
                                      match.homeTeamName,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: r.sp(18),
                                        color: textP,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                              // Score center
                              Flexible(
                                flex: 1,
                                child: Column(
                                  children: [
                                    Text(
                                      _currentMatchState != null
                                          ? '${_currentMatchState!.homeScore} - ${_currentMatchState!.awayScore}'
                                          : '${match.homeScore ?? 0} - ${match.awayScore ?? 0}',
                                      style: TextStyle(
                                        fontSize: r.sp(46),
                                        fontWeight: FontWeight.w700,
                                        color: textP,
                                        letterSpacing: -1,
                                        height: r.s(1),
                                      ),
                                    ),
                                    SizedBox(height: r.s(6)),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: primary,
                                        borderRadius: BorderRadius.circular(8),
                                        boxShadow: [
                                          BoxShadow(
                                            color: primary.withValues(
                                              alpha: 0.4,
                                            ),
                                            blurRadius: 8,
                                          ),
                                        ],
                                      ),
                                      child: Text(
                                        "${_currentMatchState?.currentMinute ?? 0}'",
                                        style: TextStyle(
                                          fontSize: r.sp(15),
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                          letterSpacing: 1,
                                        ),
                                      ),
                                    ),
                                    SizedBox(height: r.s(6)),
                                    Text(
                                      _getHalfLabel(
                                        _currentMatchState?.currentHalf ?? 1,
                                      ),
                                      style: TextStyle(
                                        fontSize: r.sp(11),
                                        color: textS,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              // Away team
                              Expanded(
                                child: Column(
                                  children: [
                                    _teamBadge(
                                      match.awayTeamName,
                                      'AWAY',
                                      isDark,
                                    ),
                                    SizedBox(height: r.s(6)),
                                    Text(
                                      match.awayTeamName,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: r.sp(18),
                                        color: textP,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          SizedBox(height: r.s(20)),

                          // Possession bar - usando datos reales de la simulación
                          _buildPossessionBar(textS, textP, isDark, match),
                        ],
                      ),
                    ),

                    // ── Stat chips ───────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Builder(
                        builder: (context) {
                          // Durante la simulación: stats EN VIVO del motor.
                          // (Antes se leía un Future cacheado de BD que nunca
                          // se refrescaba: los chips quedaban clavados en 0-0.)
                          if (_isSimulating && _currentMatchState != null) {
                            final s = _currentMatchState!;
                            return Row(
                              children: [
                                Expanded(
                                  child: _statChip(
                                    'TIROS',
                                    '${s.homeShots} - ${s.awayShots}',
                                    surf,
                                    borderCol,
                                    textP,
                                    textS,
                                  ),
                                ),
                                SizedBox(width: r.s(8)),
                                Expanded(
                                  child: _statChip(
                                    'A PUERTA',
                                    '${s.homeShotsOnTarget} - ${s.awayShotsOnTarget}',
                                    surf,
                                    borderCol,
                                    textP,
                                    textS,
                                  ),
                                ),
                                SizedBox(width: r.s(8)),
                                Expanded(
                                  child: _statChip(
                                    'XG',
                                    '${(s.homeShotsOnTarget * 0.35).toStringAsFixed(1)} - ${(s.awayShotsOnTarget * 0.35).toStringAsFixed(1)}',
                                    surf,
                                    borderCol,
                                    textP,
                                    textS,
                                  ),
                                ),
                              ],
                            );
                          }
                          // Cache the future to avoid re-creating on every rebuild
                          if (_cachedStatsMatchId != match.id) {
                            _cachedStatsMatchId = match.id;
                            _cachedStatsFuture = DataManagerProvider.of(
                              context,
                            ).matchRepository.getMatchStats(match.id);
                          }
                          return FutureBuilder<List<db.MatchStat>>(
                            future: _cachedStatsFuture,
                            builder: (context, statsSnapshot) {
                              final stats = statsSnapshot.data ?? [];
                              final homeStats = stats
                                  .where((s) => s.teamSide == 'home')
                                  .firstOrNull;
                              final awayStats = stats
                                  .where((s) => s.teamSide == 'away')
                                  .firstOrNull;

                              return Row(
                                children: [
                                  Expanded(
                                    child: _statChip(
                                      'TIROS',
                                      '${homeStats?.shots ?? 0} - ${awayStats?.shots ?? 0}',
                                      surf,
                                      borderCol,
                                      textP,
                                      textS,
                                    ),
                                  ),
                                  SizedBox(width: r.s(8)),
                                  Expanded(
                                    child: _statChip(
                                      'A PUERTA',
                                      '${homeStats?.shotsOnTarget ?? 0} - ${awayStats?.shotsOnTarget ?? 0}',
                                      surf,
                                      borderCol,
                                      textP,
                                      textS,
                                    ),
                                  ),
                                  SizedBox(width: r.s(8)),
                                  Expanded(
                                    child: _statChip(
                                      'XG',
                                      '${homeStats?.expectedGoals.toStringAsFixed(1) ?? '0.0'} - ${awayStats?.expectedGoals.toStringAsFixed(1) ?? '0.0'}',
                                      surf,
                                      borderCol,
                                      textP,
                                      textS,
                                    ),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                    ),

                    // ── Commentary ───────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'CRONOLOGÍA DEL PARTIDO',
                            style: TextStyle(
                              fontSize: r.sp(12),
                              fontWeight: FontWeight.w700,
                              color: textS,
                              letterSpacing: 1.2,
                            ),
                          ),
                          SizedBox(height: r.s(12)),

                          _buildMatchTimeline(
                            match,
                            isDark,
                            surf,
                            textP,
                            textS,
                            primary,
                          ),
                        ],
                      ),
                    ),

                    SizedBox(height: r.s(100)),
                  ],
                ),
              ),
            ),

            // ── Footer (actions) ──────────────────────────────
            Container(
              decoration: BoxDecoration(
                color: footerBg,
                border: Border(top: BorderSide(color: borderCol)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: _footerActionButtonWithAction(
                      match.status == 'finished'
                          ? Icons.check_circle_rounded
                          : (_isPaused
                                ? Icons.play_arrow_rounded
                                : Icons.pause_rounded),
                      match.status == 'finished'
                          ? 'Finalizado'
                          : (_isPaused ? 'Jugar' : 'Pausa'),
                      textP,
                      textS,
                      borderCol,
                      isDark,
                      () {
                        if (match.status == 'scheduled' && !_isSimulating) {
                          _startSimulation(
                            context,
                            match,
                            (message) => ScaffoldMessenger.of(
                              context,
                            ).showSnackBar(SnackBar(content: Text(message))),
                          );
                        } else if (match.status == 'live' && _isSimulating) {
                          _togglePause();
                        } else if (match.status == 'live') {
                          // FIX-AUDIT-C4: partido marcado 'live' en BD pero
                          // sin simulación activa en esta sesión (la app se
                          // cerró a mitad de partido). Antes caía en
                          // _togglePause() eterno; ahora se relanza la
                          // simulación (_startSimulation vuelve a marcar
                          // 'live' y reproduce el partido desde 0').
                          _startSimulation(
                            context,
                            match,
                            (message) => ScaffoldMessenger.of(
                              context,
                            ).showSnackBar(SnackBar(content: Text(message))),
                          );
                        }
                      },
                      disabled: match.status == 'finished',
                    ),
                  ),
                  SizedBox(width: r.s(8)),
                  Expanded(
                    child: _footerActionButtonWithAction(
                      Icons.fast_forward_rounded,
                      '${_simulationSpeed}x',
                      textP,
                      textS,
                      borderCol,
                      isDark,
                      _changeSpeed,
                      disabled: match.status == 'finished',
                    ),
                  ),
                  SizedBox(width: r.s(8)),
                  Expanded(
                    child: _footerActionButtonWithAction(
                      Icons.sports_rounded,
                      'Tácticas',
                      textP,
                      textS,
                      borderCol,
                      isDark,
                      () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Cambios tácticos durante el partido - Próximamente',
                            ),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      disabled: false,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // Efecto de gol overlay
        if (_showGoalEffect) _buildGoalEffect(isDark, primary, textP),
      ],
    );
  }

  String _getHalfLabel(int half) {
    switch (half) {
      case 1:
        return '1ª Parte';
      case 2:
        return '2ª Parte';
      default:
        return 'Pre-Partido';
    }
  }

  Widget _buildGoalEffect(bool isDark, Color primary, Color textP) {
    final effectColor = _goalTeamSide == 'home'
        ? const Color(0xFF10B981) // Verde para local
        : const Color(0xFFDC2626); // Rojo para visitante

    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: _showGoalEffect ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 300),
          child: Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 1.2,
                colors: [
                  effectColor.withValues(alpha: 0.4),
                  effectColor.withValues(alpha: 0.2),
                  effectColor.withValues(alpha: 0.0),
                ],
              ),
            ),
            child: Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 800),
                curve: Curves.elasticOut,
                builder: (context, value, child) {
                  return Transform.scale(
                    scale: 0.5 + (value * 0.5),
                    child: Opacity(
                      opacity: value,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 40,
                          vertical: 20,
                        ),
                        decoration: BoxDecoration(
                          color: effectColor,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: effectColor.withValues(alpha: 0.6),
                              blurRadius: 30,
                              spreadRadius: 10,
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.sports_soccer_rounded,
                              size: 60,
                              color: Colors.white,
                            ),
                            SizedBox(height: r.s(8)),
                            Text(
                              '¡GOOOOOL!',
                              style: TextStyle(
                                fontSize: r.sp(48),
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: 2,
                                shadows: [
                                  Shadow(
                                    color: Colors.black.withValues(alpha: 0.3),
                                    offset: const Offset(2, 2),
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: r.s(4)),
                            Text(
                              _goalTeamSide == 'home' ? 'LOCAL' : 'VISITANTE',
                              style: TextStyle(
                                fontSize: r.sp(16),
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                letterSpacing: 3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPossessionBar(
    Color textS,
    Color textP,
    bool isDark,
    db.Matche match,
  ) {
    // Usar posesión de matchState si está disponible, sino de stats guardadas
    int homePossession = 50;
    int awayPossession = 50;

    if (_currentMatchState != null) {
      homePossession = _currentMatchState!.homePossession.round();
      awayPossession = _currentMatchState!.awayPossession.round();
    }

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '$homePossession%',
              style: TextStyle(
                fontSize: r.sp(12),
                fontWeight: FontWeight.w700,
                color: textS,
              ),
            ),
            Text(
              'POSESIÓN',
              style: TextStyle(
                fontSize: r.sp(11),
                fontWeight: FontWeight.w700,
                color: textS,
                letterSpacing: 1,
              ),
            ),
            Text(
              '$awayPossession%',
              style: TextStyle(
                fontSize: r.sp(12),
                fontWeight: FontWeight.w700,
                color: textS,
              ),
            ),
          ],
        ),
        SizedBox(height: r.s(6)),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: r.s(6),
            child: Row(
              children: [
                Expanded(
                  flex: homePossession,
                  child: Container(color: isDark ? Colors.white : Colors.black),
                ),
                Expanded(
                  flex: awayPossession,
                  child: Container(color: const Color(0xFFDC2626)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMatchTimeline(
    db.Matche match,
    bool isDark,
    Color surf,
    Color textP,
    Color textS,
    Color primary,
  ) {
    // PRIORIDAD: Si tenemos matchState con eventos, mostrarlos
    if (_currentMatchState != null) {
      final events = _currentMatchState!.events;

      // Filtrar eventos importantes
      final importantEvents = events.where((event) {
        final eventType = event.type.toString().split('.').last;
        return [
          'goal',
          'yellowCard',
          'redCard',
          'bigChance',
          'saveGoalkeeper',
          'substitution',
          'penalty',
          'missedPenalty',
          'ownGoal',
          'injuryMatch',
          'foul',
          'corner',
        ].contains(eventType);
      }).toList();

      // Ordenar cronológicamente (más antiguo primero)
      final sortedEvents = List.from(importantEvents)
        ..sort((a, b) => a.minute.compareTo(b.minute));

      // Si no hay eventos aún, mostrar mensaje
      if (sortedEvents.isEmpty) {
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: surf,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.black.withValues(alpha: 0.1),
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.timer_outlined,
                  size: 32,
                  color: textS.withValues(alpha: 0.5),
                ),
                SizedBox(height: r.s(8)),
                Text(
                  'Esperando eventos del partido...',
                  style: TextStyle(color: textS, fontSize: r.sp(13)),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      }

      // Mostrar timeline de eventos
      return Container(
        decoration: BoxDecoration(
          color: surf,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : Colors.black.withValues(alpha: 0.1),
          ),
        ),
        child: ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          itemCount: sortedEvents.length,
          itemBuilder: (context, index) {
            final event = sortedEvents[index];
            final isLast = index == sortedEvents.length - 1;
            return _buildTimelineItem(
              event,
              textP,
              textS,
              primary,
              isDark,
              isLast,
            );
          },
        ),
      );
    }

    // Si NO está simulando, cargar desde base de datos
    return StreamBuilder<List<db.MatchEvent>>(
      stream: DataManagerProvider.of(
        context,
      ).matchRepository.watchMatchEvents(match.id),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: surf,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.black.withValues(alpha: 0.1),
              ),
            ),
            child: Center(
              child: CircularProgressIndicator(color: primary, strokeWidth: 2),
            ),
          );
        }

        final dbEvents = snapshot.data ?? [];

        // Filtrar eventos importantes
        final importantEvents = dbEvents.where((event) {
          return [
            'goal',
            'yellow_card',
            'yellowCard',
            'red_card',
            'redCard',
            'bigChance',
            'saveGoalkeeper',
            'substitution',
            'penalty',
            'missedPenalty',
            'ownGoal',
            'injury',
            'foul',
            'corner',
          ].contains(event.eventType);
        }).toList();

        if (importantEvents.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: surf,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.black.withValues(alpha: 0.1),
              ),
            ),
            child: Center(
              child: Text(
                'No hay eventos importantes registrados',
                style: TextStyle(color: textS, fontSize: r.sp(13)),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        // Ordenar cronológicamente
        final sortedEvents = List.from(importantEvents)
          ..sort((a, b) => a.minute.compareTo(b.minute));

        return Container(
          decoration: BoxDecoration(
            color: surf,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.black.withValues(alpha: 0.1),
            ),
          ),
          child: ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            itemCount: sortedEvents.length,
            itemBuilder: (context, index) {
              final event = sortedEvents[index];
              final isLast = index == sortedEvents.length - 1;
              return _buildTimelineItemFromDB(
                event,
                textP,
                textS,
                primary,
                isDark,
                isLast,
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildTimelineItem(
    dynamic event,
    Color textP,
    Color textS,
    Color primary,
    bool isDark,
    bool isLast,
  ) {
    // Determinar icono y color según tipo de evento
    IconData icon;
    Color eventColor;
    String eventTypeLabel;

    final eventType = event.type.toString().split('.').last;

    switch (eventType) {
      case 'goal':
        icon = Icons.sports_soccer_rounded;
        eventColor = primary;
        eventTypeLabel = 'GOL';
        break;
      case 'ownGoal':
        icon = Icons.sports_soccer_rounded;
        eventColor = const Color(0xFFEF4444);
        eventTypeLabel = 'AUTOGOL';
        break;
      case 'yellowCard':
        icon = Icons.square_rounded;
        eventColor = const Color(0xFFFACC15);
        eventTypeLabel = 'TARJETA AMARILLA';
        break;
      case 'redCard':
        icon = Icons.square_rounded;
        eventColor = const Color(0xFFEF4444);
        eventTypeLabel = 'TARJETA ROJA';
        break;
      case 'penalty':
        icon = Icons.sports_score_rounded;
        eventColor = const Color(0xFF8B5CF6);
        eventTypeLabel = 'PENAL';
        break;
      case 'missedPenalty':
        icon = Icons.cancel_rounded;
        eventColor = const Color(0xFFEF4444);
        eventTypeLabel = 'PENAL FALLADO';
        break;
      case 'bigChance':
        icon = Icons.flash_on_rounded;
        eventColor = const Color(0xFFF59E0B);
        eventTypeLabel = 'GRAN OCASIÓN';
        break;
      case 'saveGoalkeeper':
        icon = Icons.shield_rounded;
        eventColor = const Color(0xFF06B6D4);
        eventTypeLabel = 'GRAN PARADA';
        break;
      case 'substitution':
        icon = Icons.swap_horiz_rounded;
        eventColor = const Color(0xFF10B981);
        eventTypeLabel = 'CAMBIO';
        break;
      case 'injury':
        icon = Icons.health_and_safety_rounded;
        eventColor = const Color(0xFFEF4444);
        eventTypeLabel = 'LESIÓN';
        break;
      default:
        icon = Icons.info_outline_rounded;
        eventColor = textS;
        eventTypeLabel = eventType.toUpperCase();
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Columna del tiempo con línea vertical
          Column(
            children: [
              // Minuto
              Container(
                width: r.s(55),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  "${event.minute}'",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: r.sp(15),
                    fontWeight: FontWeight.bold,
                    color: eventColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),

          // Línea vertical + icono
          SizedBox(
            width: r.s(40),
            child: Column(
              children: [
                // Línea superior
                if (!isLast)
                  Container(
                    width: r.s(2),
                    height: r.s(12),
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.2)
                        : Colors.black.withValues(alpha: 0.2),
                  ),

                // Icono
                Container(
                  width: r.s(40),
                  height: r.s(40),
                  decoration: BoxDecoration(
                    color: eventColor.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                    border: Border.all(color: eventColor, width: 2),
                  ),
                  child: Icon(icon, size: 20, color: eventColor),
                ),

                // Línea inferior
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: r.s(2),
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.2)
                          : Colors.black.withValues(alpha: 0.2),
                    ),
                  ),
              ],
            ),
          ),

          SizedBox(width: r.s(16)),

          // Contenido del evento
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 24),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: eventColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: eventColor.withValues(alpha: 0.3),
                  width: r.s(1),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        eventTypeLabel,
                        style: TextStyle(
                          fontSize: r.sp(12),
                          fontWeight: FontWeight.bold,
                          color: eventColor,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: eventColor.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          event.teamSide == 'home' ? 'LOCAL' : 'VISITANTE',
                          style: TextStyle(
                            fontSize: r.sp(9),
                            fontWeight: FontWeight.bold,
                            color: eventColor,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: r.s(6)),
                  Text(
                    event.description,
                    style: TextStyle(fontSize: r.sp(14), color: textP, height: 1.4),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineItemFromDB(
    db.MatchEvent event,
    Color textP,
    Color textS,
    Color primary,
    bool isDark,
    bool isLast,
  ) {
    // Determinar icono y color según tipo de evento (ya viene como string desde DB)
    IconData icon;
    Color eventColor;
    String eventTypeLabel;

    final eventType = event.eventType; // Ya es string desde BD

    switch (eventType) {
      case 'goal':
        icon = Icons.sports_soccer_rounded;
        eventColor = primary;
        eventTypeLabel = 'GOL';
        break;
      case 'ownGoal':
        icon = Icons.sports_soccer_rounded;
        eventColor = const Color(0xFFEF4444);
        eventTypeLabel = 'AUTOGOL';
        break;
      case 'yellowCard':
      case 'yellow_card':
        icon = Icons.square_rounded;
        eventColor = const Color(0xFFFACC15);
        eventTypeLabel = 'TARJETA AMARILLA';
        break;
      case 'redCard':
      case 'red_card':
        icon = Icons.square_rounded;
        eventColor = const Color(0xFFEF4444);
        eventTypeLabel = 'TARJETA ROJA';
        break;
      case 'penalty':
        icon = Icons.sports_score_rounded;
        eventColor = const Color(0xFF8B5CF6);
        eventTypeLabel = 'PENAL';
        break;
      case 'missedPenalty':
        icon = Icons.cancel_rounded;
        eventColor = const Color(0xFFEF4444);
        eventTypeLabel = 'PENAL FALLADO';
        break;
      case 'bigChance':
        icon = Icons.flash_on_rounded;
        eventColor = const Color(0xFFF59E0B);
        eventTypeLabel = 'GRAN OCASIÓN';
        break;
      case 'saveGoalkeeper':
        icon = Icons.shield_rounded;
        eventColor = const Color(0xFF06B6D4);
        eventTypeLabel = 'GRAN PARADA';
        break;
      case 'substitution':
        icon = Icons.swap_horiz_rounded;
        eventColor = const Color(0xFF10B981);
        eventTypeLabel = 'CAMBIO';
        break;
      case 'injury':
        icon = Icons.health_and_safety_rounded;
        eventColor = const Color(0xFFEF4444);
        eventTypeLabel = 'LESIÓN';
        break;
      case 'foul':
        icon = Icons.warning_rounded;
        eventColor = const Color(0xFFF97316);
        eventTypeLabel = 'FALTA';
        break;
      case 'corner':
        icon = Icons.flag_rounded;
        eventColor = const Color(0xFF8B5CF6);
        eventTypeLabel = 'CÓRNER';
        break;
      default:
        icon = Icons.info_outline_rounded;
        eventColor = textS;
        eventTypeLabel = eventType.toUpperCase();
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Columna del tiempo con línea vertical
          Column(
            children: [
              // Minuto
              Container(
                width: r.s(55),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  "${event.minute}'",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: r.sp(15),
                    fontWeight: FontWeight.bold,
                    color: eventColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),

          // Línea vertical + icono
          SizedBox(
            width: r.s(40),
            child: Column(
              children: [
                // Línea superior
                if (!isLast)
                  Container(
                    width: r.s(2),
                    height: r.s(12),
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.2)
                        : Colors.black.withValues(alpha: 0.2),
                  ),

                // Icono
                Container(
                  width: r.s(40),
                  height: r.s(40),
                  decoration: BoxDecoration(
                    color: eventColor.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                    border: Border.all(color: eventColor, width: 2),
                  ),
                  child: Icon(icon, size: 20, color: eventColor),
                ),

                // Línea inferior
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: r.s(2),
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.2)
                          : Colors.black.withValues(alpha: 0.2),
                    ),
                  ),
              ],
            ),
          ),

          SizedBox(width: r.s(16)),

          // Contenido del evento
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 24),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: eventColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: eventColor.withValues(alpha: 0.3),
                  width: r.s(1),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        eventTypeLabel,
                        style: TextStyle(
                          fontSize: r.sp(12),
                          fontWeight: FontWeight.bold,
                          color: eventColor,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: eventColor.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          event.half == 1 ? 'LOCAL' : 'VISITANTE',
                          style: TextStyle(
                            fontSize: r.sp(9),
                            fontWeight: FontWeight.bold,
                            color: eventColor,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: r.s(6)),
                  Text(
                    event.description ?? '',
                    style: TextStyle(fontSize: r.sp(14), color: textP, height: 1.4),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _footerActionButtonWithAction(
    IconData icon,
    String label,
    Color textP,
    Color textS,
    Color borderCol,
    bool isDark,
    VoidCallback onPressed, {
    bool disabled = false,
  }) {
    return InkWell(
      onTap: disabled ? null : onPressed,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: disabled
              ? (isDark ? const Color(0xFF0F1419) : const Color(0xFFE5E7EB))
              : (isDark ? const Color(0xFF1F2937) : const Color(0xFFF9FAFB)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderCol),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: disabled ? textS.withValues(alpha: 0.4) : textP,
              size: 20,
            ),
            SizedBox(height: r.s(4)),
            Text(
              label,
              style: TextStyle(
                fontSize: r.sp(11),
                fontWeight: FontWeight.w600,
                color: disabled ? textS.withValues(alpha: 0.4) : textS,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Team badge circle ────────────────────────────────────────────────────────────

  /// FIX-AUDIT-BETA3: iniciales del equipo (máx. 2 letras).
  String _teamInitials(String team) {
    final words = team
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      final w = words.first;
      return w.substring(0, w.length < 2 ? w.length : 2).toUpperCase();
    }
    return (words[0][0] + words[1][0]).toUpperCase();
  }

  /// Color estable derivado del nombre (misma entrada → mismo color).
  Color _teamBadgeColor(String team) {
    const palette = [
      Color(0xFF2563EB),
      Color(0xFF059669),
      Color(0xFFD97706),
      Color(0xFFDC2626),
      Color(0xFF7C3AED),
      Color(0xFF0891B2),
      Color(0xFFDB2777),
      Color(0xFF65A30D),
    ];
    return palette[team.hashCode.abs() % palette.length];
  }

  Widget _teamBadge(String team, String label, bool isDark) {
    final Color circleBg = isDark ? const Color(0xFF1F2937) : Colors.white;
    final Color borderCol = isDark
        ? const Color(0xFF374151)
        : const Color(0xFFE5E7EB);
    return Stack(
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.none,
      children: [
        Container(
          width: r.s(76),
          height: r.s(76),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: circleBg,
            border: Border.all(color: borderCol, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 8,
              ),
            ],
          ),
          // FIX-AUDIT-BETA3: sin red ni fotos de personas. Antes los
          // "escudos" eran avatares aleatorios de i.pravatar.cc (dependencia
          // de red para contenido central + caras humanas como escudo).
          // Ahora: iniciales del equipo sobre un color derivado estable.
          child: ClipOval(
            child: Container(
              alignment: Alignment.center,
              color: _teamBadgeColor(team),
              child: Text(
                _teamInitials(team),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: 1,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF1F2937),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF4B5563)),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: r.sp(9),
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Chip compacto de estadística (SHOTS / ON TARGET / XG) usado en la fila
  /// de estadísticas del partido. Reconstruido tras eliminar el bloque
  /// muerto `buildOld` (FIX-AUDIT: limpieza de código muerto).
  Widget _statChip(
    String label,
    String value,
    Color surf,
    Color borderCol,
    Color textP,
    Color textS,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderCol),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
              color: textS,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: textP,
            ),
          ),
        ],
      ),
    );
  }

  void _showSettingsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.surface(context),
              title: Row(
                children: [
                  Icon(Icons.settings_rounded, color: AppColors.primary),
                  SizedBox(width: r.s(8)),
                  Text(
                    'Ajustes de simulación',
                    style: TextStyle(color: AppColors.textP(context)),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Opciones de visualización:',
                    style: TextStyle(
                      color: AppColors.textS(context),
                      fontSize: r.sp(14),
                    ),
                  ),
                  SizedBox(height: r.s(16)),
                  SwitchListTile(
                    title: Text(
                      'Mostrar estadísticas detalladas',
                      style: TextStyle(color: AppColors.textP(context)),
                    ),
                    subtitle: Text(
                      'Incluye tiros a puerta, corners, etc.',
                      style: TextStyle(
                        color: AppColors.textS(context),
                        fontSize: r.sp(12),
                      ),
                    ),
                    value: _showDetailedStats,
                    onChanged: (value) {
                      setDialogState(() {
                        _showDetailedStats = value;
                      });
                      setState(() {
                        _showDetailedStats = value;
                      });
                      _saveSettings();
                    },
                    activeThumbColor: AppColors.primary,
                  ),
                  SwitchListTile(
                    title: Text(
                      'Auto-scroll a eventos',
                      style: TextStyle(color: AppColors.textP(context)),
                    ),
                    subtitle: Text(
                      'Desplaza automáticamente al último evento',
                      style: TextStyle(
                        color: AppColors.textS(context),
                        fontSize: r.sp(12),
                      ),
                    ),
                    value: _autoScroll,
                    onChanged: (value) {
                      setDialogState(() {
                        _autoScroll = value;
                      });
                      setState(() {
                        _autoScroll = value;
                      });
                      _saveSettings();
                    },
                    activeThumbColor: AppColors.primary,
                  ),
                  SizedBox(height: r.s(8)),
                  Divider(color: AppColors.div(context)),
                  SizedBox(height: r.s(8)),
                  Text(
                    'Velocidad de simulación',
                    style: TextStyle(
                      color: AppColors.textP(context),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: r.s(12)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildSpeedOptionClickable(
                        context,
                        '0.5x',
                        0.5,
                        setDialogState,
                      ),
                      _buildSpeedOptionClickable(
                        context,
                        '1x',
                        1.0,
                        setDialogState,
                      ),
                      _buildSpeedOptionClickable(
                        context,
                        '2x',
                        2.0,
                        setDialogState,
                      ),
                      _buildSpeedOptionClickable(
                        context,
                        '3x',
                        3.0,
                        setDialogState,
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('CERRAR'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildSpeedOptionClickable(
    BuildContext context,
    String label,
    double speed,
    StateSetter setDialogState,
  ) {
    final isSelected = _simulationSpeed == speed;
    return InkWell(
      onTap: () {
        setDialogState(() {
          _simulationSpeed = speed;
        });
        setState(() {
          _simulationSpeed = speed;
        });
        _saveSettings();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.2)
              : Colors.transparent,
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.div(context),
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? AppColors.primary : AppColors.textP(context),
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

// ── Animated LIVE badge ────────────────────────────────────────────────────
class _LiveBadge extends StatefulWidget {
  final String weekLabel;

  const _LiveBadge({required this.weekLabel});

  @override
  State<_LiveBadge> createState() => _LiveBadgeState();
}

class _LiveBadgeState extends State<_LiveBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  Responsive get r => Responsive.of(context);

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _anim = Tween<double>(
      begin: 0.4,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _anim,
      child: Text(
        'LIVE • ${widget.weekLabel}',
        style: TextStyle(
          fontSize: r.sp(11),
          fontWeight: FontWeight.w700,
          color: DesignTokens.matchLive,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}




