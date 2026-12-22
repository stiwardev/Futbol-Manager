import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/constants/game_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/responsive.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../squad/squad_screen.dart';
import '../tactics/tactics_screen.dart';
import '../market/market_screen.dart';
import '../club/club_screen.dart';
import '../academy/youth_academy_screen.dart';
import '../finances/finances_screen.dart';
import '../objectives/season_objectives_screen.dart';
import '../calendar/season_calendar_screen.dart';
import '../league/league_table_screen.dart';
import '../competitions/competitions_screen.dart';
import '../training/training_schedule_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/ui/push_once.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  db.Matche? _nextMatch;
  String? _homeTeamName;
  String? _awayTeamName;

  int? _lastPrefetchedGameweek;
  String? _lastPrefetchedTeamId;
  bool _prefetchingNextMatch = false;

  // Cached futures to avoid re-creating in build()
  Future<db.Tactic?>? _activeTacticFuture;

  // F3-12-FIX: el header creaba `getTeam(teamId)` nuevo en cada rebuild
  // (cada emisión del gameState reiniciaba el FutureBuilder → parpadeo de
  // estrellas de reputación y consulta repetida). Se cachea por teamId.
  String? _headerTeamId;
  Future<db.Team?>? _headerTeamFuture;

  // FUTURES-CACHE-FIX: mismo antipatrón en la tarjeta de clasificación —
  // getTeamsByLeague se creaba inline en build() dentro del StreamBuilder de
  // standings: cada emisión de la tabla relanzaba la consulta y hacía
  // parpadear los nombres ("---" mientras resuelve). Se cachea por leagueId.
  String? _standingsLeagueId;
  Future<List<db.Team>>? _standingsTeamsFuture;

  Future<List<db.Team>>? _resolveStandingsTeamsFuture(String? leagueId) {
    if (leagueId == null || leagueId.isEmpty) return null;
    if (_standingsLeagueId != leagueId) {
      _standingsLeagueId = leagueId;
      _standingsTeamsFuture = DataManagerProvider.of(
        context,
      ).teamRepository.getTeamsByLeague(leagueId);
    }
    return _standingsTeamsFuture;
  }

  Future<db.Team?>? _resolveHeaderTeamFuture(String? teamId) {
    if (teamId == null || teamId.isEmpty) return Future.value(null);
    if (_headerTeamId != teamId) {
      _headerTeamId = teamId;
      _headerTeamFuture = DataManagerProvider.of(
        context,
      ).teamRepository.getTeam(teamId);
    }
    return _headerTeamFuture;
  }

  StreamSubscription<db.GameState?>? _gameStateSubscription;

  // STREAMS-CACHE-FIX: los StreamBuilder creaban el stream INLINE en build →
  // cada setState recreaba la instancia del stream y StreamBuilder se
  // resuscribía (primer frame sin datos: parpadeo de €50M / "0 Jugadores").
  // Se cachean como campos, mismo patrón que los FUTURES-CACHE de arriba.
  Stream<db.GameState?>? _gameStateStream;
  String? _squadStreamTeamId;
  Stream<List<db.Player>>? _squadStream;

  Stream<db.GameState?> _resolveGameStateStream() {
    final dataManager = DataManagerProvider.of(context);
    return _gameStateStream ??= dataManager.gameStateRepository.watchGameState();
  }

  Stream<List<db.Player>> _resolveSquadStream(String? teamId) {
    if (teamId == null || teamId.isEmpty) return const Stream.empty();
    if (_squadStreamTeamId != teamId || _squadStream == null) {
      _squadStreamTeamId = teamId;
      _squadStream = DataManagerProvider.of(
        context,
      ).playerRepository.watchPlayersByTeam(teamId);
    }
    return _squadStream!;
  }


  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _gameStateSubscription ??= DataManagerProvider.of(context)
        .gameStateRepository
        .watchGameState()
        .listen((gameState) {
          _maybeRefreshNextMatch(gameState);
        });
    _prefetchNextMatch();
    _activeTacticFuture = DataManagerProvider.of(
      context,
    ).tacticsRepository.getActiveTactic();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkWelcomeMessage();
    });
  }

  @override
  void dispose() {
    _gameStateSubscription?.cancel();
    super.dispose();
  }

  Future<void> _checkWelcomeMessage() async {
    SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (e) {
      // Platform plugin not available (e.g. widget tests). Skip welcome flow.
      // FIX-LOG: rastreo sin ruido; en producción este catch no debería
      // ejecutarse nunca (SharedPreferences existe en todas las plataformas
      // soportadas).
      debugPrint('⚠️ dashboard: SharedPreferences ilegible, se omite '
          'mensaje de bienvenida: $e');
      return;
    }

    // We defer checking shared prefs until we actually have the gameState
    if (!mounted) return;
    final dataManager = DataManagerProvider.of(context);
    final gameState = await dataManager.gameStateRepository.getGameState();
    if (!mounted || gameState == null) return;

    // Use a unique key per user/career so that if they restart, they see it again
    final userKey =
        'has_seen_welcome_${gameState.userId}_${gameState.teamId}_${gameState.currentSeason}';
    final bool hasSeenWelcome = prefs.getBool(userKey) ?? false;

    if (!hasSeenWelcome) {
      int initialBudgetStr = gameState.fundsMillions;
      String expectationsText =
          'Luchar por el ascenso y mantener la estabilidad financiera.';

      if ((gameState.clubReputation ?? 0) > 80) {
        expectationsText = 'Ganar la liga y dominar en competiciones europeas.';
      } else if ((gameState.clubReputation ?? 0) > 60) {
        expectationsText =
            'Clasificar a competiciones europeas y pelear los puestos altos.';
      } else if ((gameState.clubReputation ?? 0) > 40) {
        expectationsText =
            'Terminar en la mitad superior de la tabla de la liga.';
      } else {
        expectationsText = 'Evitar el descenso a toda costa esta temporada.';
      }

      await _showWelcomeDialog(
        gameState.teamName ?? '',
        initialBudgetStr,
        expectationsText,
      );
      await prefs.setBool(userKey, true);
    }
  }

  Future<void> _showWelcomeDialog(
    String teamName,
    int budget,
    String expectations,
  ) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        final surf = AppColors.surface(context);
        final accent = AppColors.accent;
        final textP = AppColors.textP(context);

        return AlertDialog(
          scrollable: true,
          backgroundColor: surf,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(Icons.mail_outline, color: accent, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Mensaje de la Directiva',
                  style: TextStyle(
                    color: textP,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '¡Bienvenido a $teamName, Míster!',
                  style: TextStyle(
                    color: textP,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Estamos encantados de tenerte a bordo. Confiamos en tu proyecto deportivo para llevar este club a lo más alto de la liga.',
                  style: TextStyle(
                    color: AppColors.textS(context),
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.background(context),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.div(context)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.account_balance_wallet,
                            color: AppColors.green,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Presupuesto Inicial:',
                            style: TextStyle(
                              color: textP,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '€$budget M',
                            style: TextStyle(
                              color: AppColors.green,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.flag, color: AppColors.blue, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Expectativas:',
                                  style: TextStyle(
                                    color: textP,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  expectations,
                                  style: TextStyle(
                                    color: AppColors.textS(context),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Te sugerimos revisar tu plantilla y la pantalla de tácticas antes de simular el primer partido.',
                  style: TextStyle(
                    color: AppColors.textS(context),
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Comenzar Temporada',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  void _maybeRefreshNextMatch(db.GameState? gameState) {
    final teamId = gameState?.teamId;
    if (teamId == null || teamId.isEmpty) {
      if (_nextMatch != null) {
        setState(() {
          _nextMatch = null;
          _homeTeamName = null;
          _awayTeamName = null;
        });
      }
      _lastPrefetchedTeamId = null;
      _lastPrefetchedGameweek = null;
      return;
    }

    final gw = gameState?.currentGameweek;
    // F2-11b-FIX: refrescar también si el partido mostrado ya se jugó
    // (antes, tras jugar sin avanzar la jornada, la tarjeta seguía mostrando
    // el partido terminado como "PRÓXIMO PARTIDO" hasta cambiar de jornada).
    final shouldFetch =
        _nextMatch == null ||
        _nextMatch?.status == 'finished' ||
        _lastPrefetchedTeamId != teamId ||
        (gw != null && _lastPrefetchedGameweek != gw);

    if (!shouldFetch || _prefetchingNextMatch) return;

    _prefetchingNextMatch = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (!mounted) return;
        await _prefetchNextMatch();
        _lastPrefetchedTeamId = teamId;
        _lastPrefetchedGameweek = gw;
      } finally {
        _prefetchingNextMatch = false;
      }
    });
  }

  Future<void> _prefetchNextMatch() async {
    final dataManager = DataManagerProvider.of(context);
    final gameState = await dataManager.gameStateRepository.getGameState();
    if (gameState == null || !mounted) return;
    final match = await dataManager.matchRepository.getNextMatchForTeam(
      gameState.teamId ?? '',
      leagueId: gameState.leagueId,
    );
    if (match == null || !mounted) return;
    final teams = await Future.wait([
      dataManager.teamRepository.getTeam(match.homeTeamId),
      dataManager.teamRepository.getTeam(match.awayTeamId),
    ]);
    if (!mounted) return;
    setState(() {
      _nextMatch = match;
      _homeTeamName = teams[0]?.name ?? match.homeTeamName;
      _awayTeamName = teams[1]?.name ?? match.awayTeamName;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background(context),
      child: StreamBuilder<db.GameState?>(
        stream: _resolveGameStateStream(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error, size: 64, color: Colors.red),
                  const SizedBox(height: 16),
                  Text(
                    'Error cargando datos del juego',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    snapshot.error.toString(),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => setState(() {}),
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            );
          }

          final gameState = snapshot.data;
          final r = Responsive.of(context);
          final hPad = r.screenPadding;

          return Column(
            children: [
              _buildHeader(gameState),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(hPad, r.s(14), hPad, r.s(24)),
                  child: ResponsiveConstraint(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildNextMatchCard(),
                        SizedBox(height: r.s(14)),
                        _buildMainGrid(gameState),
                        SizedBox(height: r.s(14)),
                        _buildQuickActions(),
                        SizedBox(height: r.s(14)),
                        _buildLeagueTable(gameState),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ──────────────────────────── HEADER ────────────────────────────

  Widget _buildHeader(db.GameState? gameState) {
    final surf = AppColors.surface(context);
    final div = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    // Default values if gameState is null
    final funds = (gameState?.fundsMillions ?? 50) * 1000000;
    final energy = gameState?.energyPct ?? 100;
    final approval = gameState?.approvalPct ?? 75;

    final r = Responsive.of(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.s(16), vertical: r.s(8)),
      decoration: BoxDecoration(
        color: surf,
        border: Border(bottom: BorderSide(color: div, width: 1)),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            // Club logo with level badge
            _buildClubLogo(gameState?.teamName, r),
            SizedBox(width: r.s(8)),
            // Club name + reputation
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Temporada y Jornada - NUEVO
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.calendar_today,
                                size: r.icon(10),
                                color: AppColors.primary,
                              ),
                              SizedBox(width: r.s(4)),
                              Text(
                                gameState?.currentSeason ?? "2024/25",
                                style: TextStyle(
                                  fontSize: r.sp(10),
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.sports_soccer,
                                size: r.icon(10),
                                color: AppColors.accent,
                              ),
                              SizedBox(width: r.s(4)),
                              Text(
                                'J${gameState?.currentGameweek ?? 1}/${GameConstants.totalGameweeks}',
                                style: TextStyle(
                                  fontSize: r.sp(10),
                                  color: AppColors.accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: r.s(4)),
                    Text(
                      (gameState?.teamName ?? 'MI EQUIPO').toUpperCase(),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: r.sp(22),
                        fontWeight: FontWeight.w600,
                        color: textP,
                        letterSpacing: 1.2,
                        height: 1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FutureBuilder<db.Team?>(
                      // F3-12-FIX: future cacheado (ver _resolveHeaderTeamFuture).
                      future: _resolveHeaderTeamFuture(gameState?.teamId),
                      builder: (context, teamSnapshot) {
                        // Error handling
                        if (teamSnapshot.hasError) {
                          // FIX-AUDIT-VIS-1: antes mostraba 'Reputación  '
                          // con espacios sobrantes y sin estrellas (rama de
                          // error inconsistente con el estado normal).
                          return Text(
                            'Reputación —',
                            style: TextStyle(fontSize: r.sp(11), color: textS),
                          );
                        }

                        final team = teamSnapshot.data;
                        final rating = team?.overallRating ?? 70;

                        // Convertir rating a estrellas basado en tamaño del equipo
                        double stars;
                        if (rating >= 83) {
                          stars = 5.0; // Equipos GRANDES (élite): 5 estrellas
                        } else if (rating >= 78) {
                          stars = 4.0; // Equipos muy buenos: 4 estrellas
                        } else if (rating >= 73) {
                          stars = 3.0; // Equipos MEDIANOS (buenos): 3 estrellas
                        } else if (rating >= 68) {
                          stars = 2.0; // Equipos modestos: 2 estrellas
                        } else {
                          stars = 1.0; // Equipos PEQUEÑOS (débiles): 1 estrella
                        }

                        return Row(
                          children: [
                            Text(
                              'Reputación  ',
                              style: TextStyle(
                                fontSize: r.sp(11),
                                color: textS,
                              ),
                            ),
                            _buildStars(stars, r),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            // Money + stats
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Money chip
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: r.s(10),
                    vertical: r.s(4),
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.background(context).withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.monetization_on_rounded,
                        color: AppColors.accent,
                        size: r.icon(16),
                      ),
                      SizedBox(width: r.s(4)),
                      Text(
                        _formatFunds(funds),
                        style: TextStyle(
                          fontSize: r.sp(16),
                          fontWeight: FontWeight.w500,
                          color: textP,
                          letterSpacing: 0.8,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: r.s(4)),
                Row(
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.bolt,
                          color: AppColors.primary,
                          size: r.icon(14),
                        ),
                        SizedBox(width: r.s(2)),
                        Text(
                          '$energy',
                          style: TextStyle(
                            fontSize: r.sp(11),
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(width: r.s(8)),
                    Row(
                      children: [
                        Icon(
                          Icons.sentiment_very_satisfied_rounded,
                          color: AppColors.blue,
                          size: r.icon(14),
                        ),
                        SizedBox(width: r.s(2)),
                        Text(
                          '$approval%',
                          style: TextStyle(
                            fontSize: r.sp(11),
                            color: AppColors.blue,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClubLogo(String? teamName, [Responsive? rOverride]) {
    final r = rOverride ?? Responsive.of(context);
    final initials = teamName != null && teamName.isNotEmpty
        ? teamName
              .trim()
              .split(RegExp(r'\s+'))
              .take(2)
              .map((w) => w[0].toUpperCase())
              .join()
        : 'FC';
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: r.s(44),
          height: r.s(44),
          padding: EdgeInsets.all(r.s(2)),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.grey.shade700, Colors.black],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.3),
                blurRadius: 10,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initials,
              style: TextStyle(
                color: Colors.white,
                fontSize: r.sp(13),
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStars(double rating, [Responsive? rOverride]) {
    final r = rOverride ?? Responsive.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        String star;
        if (i < rating.floor()) {
          star = '⭐';
        } else if (i < rating) {
          star = '⭐';
        } else {
          star = '☆';
        }
        return Text(star, style: TextStyle(fontSize: r.sp(13), height: 1));
      }),
    );
  }

  // ─────────────────────── NEXT MATCH CARD ───────────────────────

  Widget _buildNextMatchCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = AppColors.surface(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    if (_nextMatch == null) {
      return _buildNoMatchCard(surface, textS, textP);
    }

    final match = _nextMatch!;
    final homeTeamName = _homeTeamName ?? match.homeTeamName;
    final awayTeamName = _awayTeamName ?? match.awayTeamName;

    // Gradient dinámico
    final gradientStart = isDark
        ? const Color(0xFF1a2332)
        : const Color(0xFFF0F5FF);
    final gradientEnd = isDark
        ? const Color(0xFF0f1419)
        : const Color(0xFFE8F0FF);
    final accentColor = AppColors.primary;

    final r = Responsive.of(context);
    // Responsive sizes
    final cardPadding = r.s(16);
    final shieldSize = r.s(54).clamp(40.0, 70.0);
    final shieldIconSize = r.s(28).clamp(20.0, 38.0);
    final shieldRadius = r.s(10).clamp(8.0, 14.0);
    final teamFontSize = r.sp(13).clamp(11.0, 15.0);
    final vsFontSize = r.sp(20).clamp(16.0, 24.0);
    final dividerHeight = r.s(40).clamp(28.0, 60.0);
    final labelFontSize = r.sp(10).clamp(9.0, 12.0);
    final footerFontSize = r.sp(11).clamp(9.0, 13.0);
    final footerIconSize = r.s(14).clamp(12.0, 16.0);
    final gapSm = r.s(8).clamp(4.0, 12.0);
    final gapMd = r.s(14).clamp(8.0, 20.0);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [gradientStart, gradientEnd],
        ),
        borderRadius: BorderRadius.circular(r.s(16).clamp(12.0, 20.0)),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.2),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.15),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(r.s(16).clamp(12.0, 20.0)),
        child: Padding(
          padding: EdgeInsets.all(cardPadding),
          child: Column(
            children: [
              // Header: Título + Gameweek
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'PRÓXIMO PARTIDO',
                    style: TextStyle(
                      fontSize: labelFontSize,
                      fontWeight: FontWeight.w700,
                      color: textS,
                      letterSpacing: 1.2,
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: r.s(10),
                      vertical: r.s(4),
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.3),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      // TEM-13-FIX: mostrar la jornada legible en vez del
                      // código interno 'GW07' como fecha del partido.
                      match.gameweek != null
                          ? 'Jornada ${match.gameweek}'
                          : match.matchDate,
                      style: TextStyle(
                        fontSize: labelFontSize,
                        fontWeight: FontWeight.w700,
                        color: accentColor,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: gapMd),
              // Teams vs Layout
              Row(
                children: [
                  // Home Team
                  Expanded(
                    child: Column(
                      children: [
                        Container(
                          width: shieldSize,
                          height: shieldSize,
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(shieldRadius),
                            border: Border.all(
                              color: accentColor.withValues(alpha: 0.2),
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            Icons.shield,
                            color: accentColor,
                            size: shieldIconSize,
                          ),
                        ),
                        SizedBox(height: gapSm),
                        Text(
                          homeTeamName,
                          style: TextStyle(
                            fontSize: teamFontSize,
                            fontWeight: FontWeight.w700,
                            color: textP,
                            height: 1.2,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  // VS Divider
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 1,
                          height: dividerHeight,
                          color: accentColor.withValues(alpha: 0.1),
                        ),
                        SizedBox(height: gapSm),
                        Text(
                          'VS',
                          style: TextStyle(
                            fontSize: vsFontSize,
                            fontWeight: FontWeight.w900,
                            color: accentColor,
                            letterSpacing: 1,
                          ),
                        ),
                        SizedBox(height: gapSm),
                        Container(
                          width: 1,
                          height: dividerHeight,
                          color: accentColor.withValues(alpha: 0.1),
                        ),
                      ],
                    ),
                  ),
                  // Away Team
                  Expanded(
                    child: Column(
                      children: [
                        Container(
                          width: shieldSize,
                          height: shieldSize,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(shieldRadius),
                            border: Border.all(
                              color: textS.withValues(alpha: 0.1),
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            Icons.shield,
                            color: textS.withValues(alpha: 0.4),
                            size: shieldIconSize,
                          ),
                        ),
                        SizedBox(height: gapSm),
                        Text(
                          awayTeamName,
                          style: TextStyle(
                            fontSize: teamFontSize,
                            fontWeight: FontWeight.w700,
                            color: textS,
                            height: 1.2,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: gapMd),
              // Footer: Info line con Jornada
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.s(12),
                  vertical: r.s(8),
                ),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.15),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.sports_soccer,
                      size: footerIconSize,
                      color: accentColor,
                    ),
                    SizedBox(width: gapSm),
                    Text(
                      'Jornada ${match.gameweek ?? 1} / ${GameConstants.totalGameweeks}',
                      style: TextStyle(
                        fontSize: footerFontSize,
                        fontWeight: FontWeight.w600,
                        color: accentColor,
                      ),
                    ),
                    SizedBox(width: r.s(10)),
                    Container(
                      width: 1,
                      height: 14,
                      color: accentColor.withValues(alpha: 0.2),
                    ),
                    SizedBox(width: r.s(10)),
                    Icon(
                      Icons.calendar_month,
                      size: footerIconSize,
                      color: textS,
                    ),
                    SizedBox(width: gapSm),
                    Text(
                      match.matchDate,
                      style: TextStyle(
                        fontSize: footerFontSize,
                        fontWeight: FontWeight.w600,
                        color: textS,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNoMatchCard(Color surface, Color textS, Color textP) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: AppColors.primary, width: 4)),
      ),
      child: Column(
        children: [
          Icon(Icons.calendar_today, color: textS, size: 40),
          const SizedBox(height: 12),
          Text(
            'No hay partidos programados',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: textP,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Selecciona un equipo para empezar',
            style: TextStyle(fontSize: 13, color: textS),
          ),
        ],
      ),
    );
  }

  // ─────────────────────── 2×2 MAIN GRID ───────────────────────

  Widget _buildMainGrid(db.GameState? gameState) {
    final textS = AppColors.textS(context);
    final textP = AppColors.textP(context);
    final surface2 = AppColors.surface2(context);
    final dataManager = DataManagerProvider.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        late final int crossAxisCount;
        if (constraints.maxWidth >= 960) {
          crossAxisCount = 4;
        } else if (constraints.maxWidth >= 700) {
          crossAxisCount = 3;
        } else if (constraints.maxWidth >= 420) {
          crossAxisCount = 2;
        } else {
          crossAxisCount = 1;
        }
        return GridView.count(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.12,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            StreamBuilder<List<db.Player>>(
              stream: _resolveSquadStream(gameState?.teamId),
              builder: (context, snap) {
                final count = snap.data?.length ?? 0;
                const maxSquad = 30;
                final ratio = (count / maxSquad).clamp(0.0, 1.0);
                return _buildMenuCard(
                  title: 'Plantilla',
                  subtitle: '$count Jugadores',
                  iconData: Icons.person_outline_rounded,
                  iconColor: AppColors.blue,
                  bgIconData: Icons.groups_rounded,
                  onTap: () => pushOnce(
                    context,
                    MaterialPageRoute(builder: (_) => const SquadScreen()),
                  ),
                  bottom: _buildProgressBar(ratio, AppColors.blue),
                );
              },
            ),
            FutureBuilder<db.Tactic?>(
              future: _activeTacticFuture,
              builder: (context, tacticSnap) {
                // Error handling
                if (tacticSnap.hasError) {
                  return _buildMenuCard(
                    title: 'Tácticas',
                    subtitle: 'Error cargando táctica',
                    iconData: Icons.dashboard_customize_rounded,
                    iconColor: AppColors.primary,
                    bgIconData: Icons.sports_soccer_rounded,
                    onTap: () => pushOnce(
                      context,
                      MaterialPageRoute(builder: (_) => const TacticsScreen()),
                    ),
                    bottom: SizedBox(),
                  );
                }

                final tactic = tacticSnap.data;
                final tacticLabel = tactic != null
                    ? '${tactic.formation} · ${_capitalise(tactic.mentalidad)}'
                    : 'Sin táctica activa';
                return _buildMenuCard(
                  title: 'Tácticas',
                  subtitle: tacticLabel,
                  iconData: Icons.dashboard_customize_rounded,
                  iconColor: AppColors.primary,
                  bgIconData: Icons.sports_soccer_rounded,
                  onTap: () => pushOnce(
                    context,
                    MaterialPageRoute(builder: (_) => const TacticsScreen()),
                  ),
                  bottom: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: tactic != null
                              ? AppColors.primary
                              : AppColors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        tactic != null ? 'ACTIVA' : 'CONFIGURA',
                        style: TextStyle(
                          fontSize: 10,
                          color: textS,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            StreamBuilder<List<db.TransferOffer>>(
              // MER-01-FIX: el badge de "Ofertas pendientes" del Mercado debe
              // contar las ofertas ENTRANTES (las que el usuario debe
              // responder), no mezclarlas con las salientes (antes usaba
              // watchTransferOffers, que tras el fix excluye 'incoming').
              stream: dataManager.transferOfferRepository.watchIncomingOffers(),
              builder: (context, offersSnap) {
                final pendingOffers = (offersSnap.data ?? [])
                    .where((o) => o.status == 'pending')
                    .toList();
                final hasPending = pendingOffers.isNotEmpty;
                return _buildMenuCard(
                  title: 'Mercado',
                  subtitle: null,
                  iconData: Icons.shopping_cart_outlined,
                  iconColor: AppColors.green,
                  bgIconData: Icons.swap_horiz_rounded,
                  onTap: () => pushOnce(
                    context,
                    MaterialPageRoute(builder: (_) => const MarketScreen()),
                  ),
                  bottom: Row(
                    children: [
                      if (hasPending) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${pendingOffers.length}',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.accent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            pendingOffers.length == 1
                                ? 'Oferta pendiente'
                                : 'Ofertas pendientes',
                            style: TextStyle(fontSize: 11, color: textS),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ] else
                        Flexible(
                          child: Text(
                            'Buscar jugadores',
                            style: TextStyle(fontSize: 11, color: textS),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            _buildLeaguePositionCard(
              gameState,
              textS,
              textP,
              surface2,
              dataManager,
            ),
          ],
        );
      },
    );
  }

  Widget _buildMenuCard({
    required String title,
    String? subtitle,
    required IconData iconData,
    required Color iconColor,
    required IconData bgIconData,
    required Widget bottom,
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = AppColors.surface(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final bgIconCol = (isDark ? Colors.white : Colors.black).withValues(
      alpha: 0.04,
    );
    final r = Responsive.of(context);
    final iconBoxSize = r.s(36);

    return GestureDetector(
      onTap: onTap ?? () {},
      child: Container(
        padding: EdgeInsets.all(r.s(10)),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(r.cardRadius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Background icon (decorative)
            Positioned(
              right: -4,
              top: -4,
              child: Icon(bgIconData, size: r.s(58), color: bgIconCol),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Icon container
                Container(
                  width: iconBoxSize,
                  height: iconBoxSize,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(r.s(10)),
                  ),
                  child: Icon(iconData, color: iconColor, size: r.icon(19)),
                ),
                SizedBox(height: r.s(8)),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: r.sp(17),
                    fontWeight: FontWeight.w500,
                    color: textP,
                    height: 1,
                  ),
                ),
                if (subtitle != null) ...[
                  SizedBox(height: r.s(2)),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: r.sp(11), color: textS),
                  ),
                ],
                const Spacer(),
                bottom,
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar(double value, Color color) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: value,
        minHeight: 4,
        backgroundColor: AppColors.background(context),
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ),
    );
  }

  Widget _buildLeaguePositionCard(
    db.GameState? gameState,
    Color textS,
    Color textP,
    Color surface2,
    DataManager dataManager,
  ) {
    if (gameState == null) {
      return _buildMenuCard(
        title: 'Liga',
        subtitle: null,
        iconData: Icons.format_list_numbered_rounded,
        iconColor: AppColors.purple,
        bgIconData: Icons.emoji_events_rounded,
        onTap: () => pushOnce(
          context,
          MaterialPageRoute(builder: (_) => const LeagueTableScreen()),
        ),
        bottom: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Posición', style: TextStyle(fontSize: 11, color: textS)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: surface2,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '-',
                style: TextStyle(
                  fontSize: 12,
                  color: textP,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return StreamBuilder<List<db.League>>(
      stream: dataManager.leagueRepository.watchLeagueTable(
        gameState.leagueId ?? '',
      ),
      builder: (context, snapshot) {
        final standings = snapshot.data ?? [];
        int position = 0;

        if (standings.isNotEmpty && gameState.teamId != null) {
          // TABLA-FIX: si el equipo del usuario no está en la tabla, NO mostrar
          // la posición del líder (antes `orElse: () => standings.first` hacía
          // ver "1º" como propio). Se deja position=0 → la UI muestra '-'.
          final teamStanding = standings
              .where((s) => s.teamId == gameState.teamId)
              .toList();
          if (teamStanding.isNotEmpty) {
            position = teamStanding.first.position;
          }
        }

        return _buildMenuCard(
          title: 'Liga',
          subtitle: null,
          iconData: Icons.format_list_numbered_rounded,
          iconColor: AppColors.purple,
          bgIconData: Icons.emoji_events_rounded,
          onTap: () => pushOnce(
            context,
            MaterialPageRoute(
              builder: (_) => LeagueTableScreen(
                leagueId: gameState.leagueId,
                userTeamId: gameState.teamId,
              ),
            ),
          ),
          bottom: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Posición', style: TextStyle(fontSize: 11, color: textS)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: surface2,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  position > 0 ? '$positionº' : '-',
                  style: TextStyle(
                    fontSize: 12,
                    color: textP,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ─────────────────────── QUICK ACTIONS ───────────────────────

  Widget _buildQuickActions() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildQuickActionButtonContent(
                Icons.account_balance_rounded,
                'Finanzas',
                () => pushOnce(
                  context,
                  MaterialPageRoute(builder: (_) => const FinancesScreen()),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildQuickActionButtonContent(
                Icons.stadium_rounded,
                'Club',
                () => pushOnce(
                  context,
                  MaterialPageRoute(builder: (_) => const ClubScreen()),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildQuickActionButtonContent(
                Icons.school_rounded,
                'Cantera',
                () => pushOnce(
                  context,
                  MaterialPageRoute(builder: (_) => const YouthAcademyScreen()),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildQuickActionButtonContent(
                Icons.fitness_center_rounded,
                'Entrenamiento',
                () => pushOnce(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const TrainingScheduleScreen(),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildQuickActionButtonContent(
                Icons.calendar_month_rounded,
                'Calendario',
                () => pushOnce(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SeasonCalendarScreen(),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildQuickActionButtonContent(
                Icons.emoji_events_rounded,
                'Competiciones',
                () => pushOnce(
                  context,
                  MaterialPageRoute(builder: (_) => const CompetitionsScreen()),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildQuickActionButtonContent(
                Icons.check_circle_outline_rounded,
                'Objetivos',
                () => pushOnce(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SeasonObjectivesScreen(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuickActionButtonContent(
    IconData icon,
    String label,
    VoidCallback? onTap,
  ) {
    final surface = AppColors.surface(context);
    final textS = AppColors.textS(context);
    final r = Responsive.of(context);

    return GestureDetector(
      onTap: onTap ?? () {},
      child: Container(
        padding: EdgeInsets.symmetric(vertical: r.s(12)),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(r.cardRadius),
        ),
        child: Column(
          children: [
            Icon(icon, color: textS, size: r.icon(21)),
            SizedBox(height: r.s(5)),
            Text(
              label,
              style: TextStyle(
                fontSize: r.sp(10),
                color: textS,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────── LEAGUE TABLE ───────────────────────

  Widget _buildLeagueTable(db.GameState? gameState) {
    final surface = AppColors.surface(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final div = AppColors.div(context);
    final dataManager = DataManagerProvider.of(context);
    final r = Responsive.of(context);

    return Container(
      padding: EdgeInsets.all(r.s(14)),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(r.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tabla - Top 5',
            style: TextStyle(
              fontSize: r.sp(18),
              color: textP,
              fontWeight: FontWeight.w500,
            ),
          ),
          Divider(color: div, height: 1),
          const SizedBox(height: 8),
          if (gameState == null)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Cargando clasificación...',
                  style: TextStyle(color: textS),
                ),
              ),
            )
          else
            StreamBuilder<List<db.League>>(
              stream: dataManager.leagueRepository.watchLeagueTable(
                gameState.leagueId ?? '',
              ),
              builder: (context, standingsSnap) {
                final standings = standingsSnap.data ?? [];
                if (standings.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Sin datos de clasificación',
                        style: TextStyle(color: textS),
                      ),
                    ),
                  );
                }
                return FutureBuilder<List<db.Team>>(
                  future: _resolveStandingsTeamsFuture(
                    gameState.leagueId ?? '',
                  ),
                  builder: (context, teamsSnap) {
                    // Error handling
                    if (teamsSnap.hasError) {
                      return Center(
                        child: Text(
                          'Error al cargar equipos',
                          style: TextStyle(color: textS),
                        ),
                      );
                    }

                    final teamMap = {
                      for (final t in teamsSnap.data ?? []) t.id: t.shortName,
                    };
                    final sorted = [...standings]
                      ..sort((a, b) {
                        final pc = b.points.compareTo(a.points);
                        if (pc != 0) return pc;
                        return b.goalDifference.compareTo(a.goalDifference);
                      });
                    final top5 = sorted.take(5).toList();
                    return Column(
                      children: List.generate(top5.length, (i) {
                        final entry = top5[i];
                        final name = teamMap[entry.teamId] ?? '---';
                        return _buildTableRow(
                          _TeamEntry(
                            pos: i + 1,
                            name: name,
                            pts: entry.points,
                            isUser: entry.teamId == gameState.teamId,
                          ),
                        );
                      }),
                    );
                  },
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildTableRow(_TeamEntry team) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final overlay = (isDark ? Colors.white : Colors.black).withValues(
      alpha: 0.06,
    );
    final iconFaint = isDark ? Colors.white24 : Colors.black12;
    final textS = AppColors.textS(context);

    final isUser = team.isUser;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: isUser
          ? BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            )
          : null,
      child: Row(
        children: [
          SizedBox(
            width: 20,
            child: Text(
              '${team.pos}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isUser ? AppColors.primary : textS,
                fontWeight: isUser ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: overlay,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Image.asset(
              // GEN-43-FIX: faltaba el prefijo 'assets/' (la clave declarada
              // en pubspec es 'assets/images/...'); con 'images/...' ninguna
              // carga y TODOS los equipos caían al icono shield de fallback.
              'assets/images/${team.name.toLowerCase().replaceAll(' ', '_')}_crest.png',
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Icon(
                Icons.shield,
                size: 14,
                color: isUser
                    ? AppColors.primary.withValues(alpha: 0.7)
                    : iconFaint,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              team.name,
              style: TextStyle(
                fontSize: 13,
                color: isUser ? AppColors.primary : textS,
                fontWeight: isUser ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          Text(
            '${team.pts}',
            style: TextStyle(
              fontSize: 13,
              color: isUser ? AppColors.primary : textS,
              fontWeight: isUser ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────── HELPER METHODS ───────────────────────

  String _formatFunds(int funds) {
    if (funds >= 1000000) {
      return '${(funds / 1000000).toStringAsFixed(1)}M';
    } else if (funds >= 1000) {
      return '${(funds / 1000).toStringAsFixed(0)}K';
    }
    return funds.toString();
  }

  /// Capitalises first letter of a word (e.g. 'ofensiva' → 'Ofensiva')
  String _capitalise(String? text) {
    if (text == null || text.isEmpty) return '';
    return text[0].toUpperCase() + text.substring(1);
  }
}

class _TeamEntry {
  final int pos;
  final String name;
  final int pts;
  final bool isUser;
  const _TeamEntry({
    required this.pos,
    required this.name,
    required this.pts,
    required this.isUser,
  });
}
