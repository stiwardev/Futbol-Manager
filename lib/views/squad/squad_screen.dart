import '../../core/ui/push_once.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/player_cartoon_avatar.dart';
import '../../core/utils/position_helper.dart';
import '../../core/utils/responsive.dart';
import '../../core/services/player_rating_changes_service.dart';
import '../../models/player_model.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import 'player_detail_screen.dart';

class SquadScreen extends StatefulWidget {
  const SquadScreen({super.key});

  @override
  State<SquadScreen> createState() => _SquadScreenState();
}

class _SquadScreenState extends State<SquadScreen> {
  // Filter and sort state
  String _filterPosition = 'Todos';
  String _sortBy = 'Overall';
  bool _sortAscending = false;

  // RANKING-FUTURE-CACHE-FIX: el FutureBuilder del ranking recibía un future
  // NUEVO en cada build (cada emisión de cualquiera de sus dos streams
  // anidados) → la consulta getLeagueTable se relanzaba y el valor parpadeaba
  // ('--' mientras resuelve). Se cachea por (teamId, leagueId).
  String? _rankingCacheKey;
  Future<int>? _rankingFuture;

  Future<int> _resolveRankingFuture(
    DataManager dataManager,
    String teamId,
    String leagueId,
  ) {
    final key = '$teamId|$leagueId';
    if (_rankingCacheKey != key) {
      _rankingCacheKey = key;
      _rankingFuture = _getTeamRanking(dataManager, teamId, leagueId);
    }
    return _rankingFuture!;
  }

  // Servicio de cambios de rating
  final _ratingChangesService = PlayerRatingChangesService();

  // STREAMS-CACHE-FIX: ambos streams se creaban INLINE en build → cualquier
  // setState (filtro/orden del diálogo, toggle ascendente) recreaba las
  // instancias, StreamBuilder se resuscribía y TODA la pantalla volvía a
  // ConnectionState.waiting (spinner a pantalla completa en cada toque).
  //  - GameState: UNA instancia por pantalla.
  //  - Jugadores: UNA instancia por teamId (solo cambia al cambiar de carrera).
  // Cada instancia alimenta exactamente UN StreamBuilder → seguro con streams
  // de suscripción única de Drift.
  Stream<db.GameState?>? _gameStateStream;
  String? _playersStreamTeamId;
  Stream<List<db.Player>>? _playersStream;

  Stream<db.GameState?> _resolveGameStateStream(DataManager dataManager) =>
      _gameStateStream ??= dataManager.gameStateRepository.watchGameState();

  Stream<List<db.Player>> _resolvePlayersStream(
    DataManager dataManager,
    String teamId,
  ) {
    if (_playersStreamTeamId != teamId) {
      _playersStreamTeamId = teamId;
      _playersStream = dataManager.playerRepository.watchPlayersByTeam(teamId);
    }
    return _playersStream!;
  }

  Color get _bgDark => AppColors.background(context);
  Color get _surfaceDark => AppColors.surface(context);
  Color get _cardDark => AppColors.surface2(context);
  Color get _divider => AppColors.div(context);
  Color get _textMuted => AppColors.textM(context);

  @override
  Widget build(BuildContext context) {
    final dataManager = DataManagerProvider.of(context);

    return StreamBuilder<db.GameState?>(
      stream: _resolveGameStateStream(dataManager),
      builder: (context, gsSnapshot) {
        final gameState = gsSnapshot.data;
        return StreamBuilder<List<db.Player>>(
          stream: _resolvePlayersStream(
            dataManager,
            gameState?.teamId ?? '',
          ),
          builder: (context, snapshot) {
            final players = snapshot.data ?? [];

            return Scaffold(
              backgroundColor: _bgDark,
              body: Column(
                children: [
                  _buildStickyHeader(
                    context,
                    gameState: gameState,
                    players: players,
                  ),
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return Center(
                            child: CircularProgressIndicator(
                              color: AppColors.primary,
                            ),
                          );
                        }

                        if (snapshot.hasError) {
                          return Center(
                            child: Text(
                              'Error: ${snapshot.error}',
                              style: TextStyle(color: AppColors.textS(context)),
                            ),
                          );
                        }

                        if (players.isEmpty) {
                          return Center(
                            child: Text(
                              'No hay jugadores en la plantilla',
                              style: TextStyle(color: AppColors.textM(context)),
                            ),
                          );
                        }

                        // Apply filters
                        List<db.Player> filteredPlayers = players.where((
                          player,
                        ) {
                          if (_filterPosition == 'Todos') return true;
                          final pos = _getPlayerPosition(player.position);
                          if (_filterPosition == 'Portero') {
                            return pos == PlayerPosition.portero;
                          }
                          if (_filterPosition == 'Defensa') {
                            return pos == PlayerPosition.defensa;
                          }
                          if (_filterPosition == 'Medio') {
                            return pos == PlayerPosition.medio;
                          }
                          if (_filterPosition == 'Delantero') {
                            return pos == PlayerPosition.delantero;
                          }
                          return false;
                        }).toList();

                        // Apply sorting
                        filteredPlayers.sort((a, b) {
                          int comparison = 0;
                          switch (_sortBy) {
                            case 'Overall':
                              comparison = b.rating.compareTo(a.rating);
                              if (comparison == 0) {
                                comparison = a.age.compareTo(b.age);
                              }
                              break;
                            case 'Valor':
                              comparison = b.marketValue.compareTo(
                                a.marketValue,
                              );
                              break;
                            case 'Nombre':
                              comparison = a.name.compareTo(b.name);
                              break;
                            case 'Edad':
                              comparison = a.age.compareTo(b.age);
                              break;
                          }
                          return _sortAscending ? -comparison : comparison;
                        });

                        if (filteredPlayers.isEmpty) {
                          return Center(
                            child: Text(
                              'No hay jugadores con este filtro',
                              style: TextStyle(color: AppColors.textM(context)),
                            ),
                          );
                        }

                        return ListView.builder(
                          padding: EdgeInsets.zero,
                          itemCount: filteredPlayers.length,
                          itemBuilder: (context, index) {
                            return _buildPlayerCardFromDb(
                              filteredPlayers[index],
                              index,
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
              // ✅ Bottom Nav Bar ahora es global en MainNavigationScreen
            ); // end Scaffold
          }, // end builder of player StreamBuilder
        ); // end player StreamBuilder
      }, // end builder of gameState StreamBuilder
    ); // end gameState StreamBuilder
  } // end build method

  // ─────────────────────── STICKY HEADER ───────────────────────

  Widget _buildStickyHeader(
    BuildContext context, {
    db.GameState? gameState,
    required List<db.Player> players,
  }) {
    final r = Responsive.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Status bar space
        Container(
          color: _surfaceDark,
          child: SafeArea(
            bottom: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top bar: back + title + filter
                Container(
                  color: _surfaceDark,
                  padding: EdgeInsets.symmetric(
                    horizontal: r.s(4),
                    vertical: r.s(8),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.arrow_back_rounded,
                          color: AppColors.textS(context),
                          size: r.icon(22),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Expanded(
                        child: Text(
                          gameState?.teamName ?? 'Mi Equipo',
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: r.sp(17),
                            fontWeight: FontWeight.bold,
                            color: AppColors.textP(context),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.filter_list_rounded,
                          color: AppColors.textS(context),
                          size: r.icon(22),
                        ),
                        onPressed: _showFilterDialog,
                      ),
                    ],
                  ),
                ),
                // Coach banner - MODIFICADO: Ahora recibe players
                _buildCoachBanner(gameState: gameState, players: players),
                // Stats row - MODIFICADO: Ahora recibe players para calcular stats
                _buildStatsRow(players: players, gameState: gameState),
                // Column headers
                _buildColumnHeaders(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCoachBanner({
    db.GameState? gameState,
    required List<db.Player> players,
  }) {
    final surf = AppColors.surface(context);
    final bg = AppColors.background(context);
    final teamName = gameState?.teamName;
    final initials = teamName != null && teamName.isNotEmpty
        ? teamName
              .trim()
              .split(RegExp(r'\s+'))
              .take(2)
              .map((w) => w[0].toUpperCase())
              .join()
        : 'FC';

    // Calcular poder global (rating promedio del equipo)
    final averageRating = players.isEmpty
        ? 70
        : (players.map((p) => p.rating).reduce((a, b) => a + b) /
                  players.length)
              .round();

    // Calcular moral basada en aprobación
    final approval = gameState?.approvalPct ?? 75;
    String moralText = 'Moral Media';
    Color moralBg = const Color(0xFF713F12);
    Color moralBorder = const Color(0xFF78350F);
    Color moralColor = const Color(0xFFFBBF24);

    if (approval >= 80) {
      moralText = 'Moral Alta';
      moralBg = const Color(0xFF064E3B);
      moralBorder = const Color(0xFF065F46);
      moralColor = const Color(0xFF6EE7B7);
    } else if (approval < 50) {
      moralText = 'Moral Baja';
      moralBg = const Color(0xFF7F1D1D);
      moralBorder = const Color(0xFF991B1B);
      moralColor = const Color(0xFFFCA5A5);
    }

    // Rating coach basado en reputación del club
    final clubReputation = gameState?.clubReputation ?? 50;
    final coachRating = (clubReputation / 20).clamp(1.0, 5.0); // 1-5 estrellas

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: Responsive.of(context).s(16),
        vertical: Responsive.of(context).s(14),
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [surf, bg],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
      child: Row(
        children: [
          // Club logo with initials
          Container(
            width: Responsive.of(context).s(60),
            height: Responsive.of(context).s(60),
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initials,
              style: TextStyle(
                color: Colors.white,
                fontSize: Responsive.of(context).sp(20),
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ),
          SizedBox(width: Responsive.of(context).s(14)),
          // Coach info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ENTRENADOR',
                  style: TextStyle(
                    fontSize: Responsive.of(context).sp(10),
                    color: const Color(0xFF9CA3AF),
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Manager',
                  style: TextStyle(
                    fontSize: Responsive.of(context).sp(18),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: Responsive.of(context).s(5)),
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: Responsive.of(context).s(8),
                          vertical: Responsive.of(context).s(3),
                        ),
                        decoration: BoxDecoration(
                          color: moralBg,
                          border: Border.all(color: moralBorder, width: 1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          moralText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: Responsive.of(context).sp(10),
                            color: moralColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: Responsive.of(context).s(8)),
                    _buildStars(coachRating),
                  ],
                ),
              ],
            ),
          ),
          // League logo + global power
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                width: Responsive.of(context).s(38),
                height: Responsive.of(context).s(38),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  Icons.emoji_events_rounded,
                  color: Colors.white38,
                  size: Responsive.of(context).icon(22),
                ),
              ),
              SizedBox(height: Responsive.of(context).s(4)),
              Text(
                '$averageRating',
                style: TextStyle(
                  fontSize: Responsive.of(context).sp(26),
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                  height: 1,
                ),
              ),
              Text(
                'PODER GLOBAL',
                style: TextStyle(
                  fontSize: Responsive.of(context).sp(8),
                  color: const Color(0xFF9CA3AF),
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStars(double rating) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        String star;
        if (i < rating.floor()) {
          star = '⭐'; // Estrella completa
        } else if (i < rating) {
          star = '⭐'; // Media estrella (usamos completa por compatibilidad web)
        } else {
          star = '☆'; // Estrella vacía
        }
        return Text(star, style: const TextStyle(fontSize: 14, height: 1));
      }),
    );
  }

  Widget _buildStatsRow({
    required List<db.Player> players,
    db.GameState? gameState,
  }) {
    final divider = AppColors.div(context);
    final dataManager = DataManagerProvider.of(context);

    // Calcular stats dinámicas
    final squadSize = players.length;
    final averageAge = players.isEmpty
        ? 0.0
        : players.map((p) => p.age).reduce((a, b) => a + b) / players.length;
    final totalValue = players.fold(0.0, (sum, p) => sum + p.marketValue);

    return Container(
      color: _surfaceDark,
      child: Column(
        children: [
          Divider(color: divider, height: 1, thickness: 1),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                // Ranking desde la clasificación (async)
                FutureBuilder<int>(
                  future: _resolveRankingFuture(
                    dataManager,
                    gameState?.teamId ?? '',
                    gameState?.leagueId ?? '',
                  ),
                  builder: (context, snapshot) {
                    final ranking = snapshot.data ?? 0;
                    return _buildStatItem(
                      'Ranking',
                      ranking > 0 ? '$ranking°' : '--',
                    );
                  },
                ),
                _buildStatDivider(),
                _buildStatItem('Plantilla', '$squadSize'),
                _buildStatDivider(),
                _buildStatItem(
                  'Edad Media',
                  averageAge > 0 ? averageAge.toStringAsFixed(1) : '--',
                ),
                _buildStatDivider(),
                _buildStatItem(
                  'Valor',
                  _formatValue(totalValue),
                  valueColor: const Color(0xFF34D399),
                ),
              ],
            ),
          ),
          Divider(color: divider, height: 1, thickness: 1),
        ],
      ),
    );
  }

  // Obtiene el ranking del equipo en la liga
  Future<int> _getTeamRanking(
    DataManager dataManager,
    String teamId,
    String leagueId,
  ) async {
    if (teamId.isEmpty || leagueId.isEmpty) return 0;
    try {
      final standings = await dataManager.leagueRepository.getLeagueTable(
        leagueId,
      );
      final sortedStandings = List<db.League>.from(standings)
        ..sort((a, b) {
          final ptsDiff = b.points.compareTo(a.points);
          if (ptsDiff != 0) return ptsDiff;
          final gdDiff = (b.goalsFor - b.goalsAgainst).compareTo(
            a.goalsFor - a.goalsAgainst,
          );
          if (gdDiff != 0) return gdDiff;
          return b.goalsFor.compareTo(a.goalsFor);
        });

      final index = sortedStandings.indexWhere((s) => s.teamId == teamId);
      return index >= 0 ? index + 1 : 0;
    } catch (e) {
      return 0;
    }
  }

  // Formatea el valor de mercado
  String _formatValue(double value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}M';
    } else if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(0)}K';
    } else {
      return value.toStringAsFixed(0);
    }
  }

  Widget _buildStatItem(String label, String value, {Color? valueColor}) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10, color: AppColors.textM(context)),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: valueColor ?? AppColors.textP(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatDivider() {
    return Container(width: 1, height: 28, color: AppColors.div(context));
  }

  Widget _buildColumnHeaders() {
    final r = Responsive.of(context);
    return Container(
      color: AppColors.surface(context),
      padding: EdgeInsets.symmetric(horizontal: r.s(12), vertical: r.s(8)),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Padding(
              padding: EdgeInsets.only(left: r.s(56)),
              child: Text(
                'JUGADOR',
                style: TextStyle(
                  fontSize: r.sp(10),
                  fontWeight: FontWeight.w700,
                  color: AppColors.textM(context),
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
          _buildHeaderLabel('POS'),
          _buildHeaderLabel('SALARIO'),
          _buildHeaderLabel('MEDIA'),
        ],
      ),
    );
  }

  Widget _buildHeaderLabel(String text) {
    final r = Responsive.of(context);
    return SizedBox(
      width: r.s(52),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: r.sp(10),
          fontWeight: FontWeight.w700,
          color: AppColors.textM(context),
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  // (Footer de flujo removido: esta pantalla ya usa la bottom nav principal.)

  // ─────────────────────── PLAYER CARD FROM DB ───────────────────────

  Widget _buildPlayerCardFromDb(db.Player dbPlayer, int index) {
    final r = Responsive.of(context);
    final ratingColor = _getRatingColor(dbPlayer.rating);
    final posColor = PositionHelper.getBestColor(
      dbPlayer.position,
      dbPlayer.positionDetail,
    );
    final posLabel = PositionHelper.getBestLabel(
      dbPlayer.position,
      dbPlayer.positionDetail,
    );
    final lastName = dbPlayer.name.contains(' ')
        ? dbPlayer.name.split(' ').last
        : dbPlayer.name;
    final firstName = dbPlayer.name.contains(' ')
        ? dbPlayer.name.split(' ').first
        : '';

    return GestureDetector(
      onTap: () {
        pushScreenOnce(
          context,
          (context) => PlayerDetailScreen(playerId: dbPlayer.id),
        );
      },
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: r.s(12), vertical: r.s(4)),
        decoration: BoxDecoration(
          color: _cardDark,
          borderRadius: BorderRadius.circular(r.cardRadius),
          border: Border.all(color: _divider.withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            // Barra lateral de color por posición
            Container(
              width: 4,
              height: r.s(62),
              decoration: BoxDecoration(
                color: posColor,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(r.cardRadius),
                  bottomLeft: Radius.circular(r.cardRadius),
                ),
              ),
            ),
            SizedBox(width: r.s(10)),
            // Avatar
            _buildPlayerAvatarFromDb(dbPlayer),
            SizedBox(width: r.s(12)),
            // Nombre + info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (firstName.isNotEmpty)
                    Text(
                      firstName,
                      style: TextStyle(
                        fontSize: r.sp(10),
                        color: AppColors.textS(context),
                        height: 1.0,
                      ),
                    ),
                  Text(
                    lastName,
                    style: TextStyle(
                      fontSize: r.sp(14),
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      height: 1.2,
                    ),
                  ),
                  SizedBox(height: r.s(3)),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${dbPlayer.age} años',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: r.sp(11),
                            color: AppColors.textS(context),
                          ),
                        ),
                      ),
                      if (dbPlayer.isInjured) ...[
                        SizedBox(width: r.s(6)),
                        Icon(
                          Icons.medical_services_rounded,
                          color: const Color(0xFFEF4444),
                          size: r.icon(11),
                        ),
                      ],
                      if (dbPlayer.isFavourite) ...[
                        SizedBox(width: r.s(6)),
                        Icon(
                          Icons.star_rounded,
                          color: const Color(0xFFF59E0B),
                          size: r.icon(12),
                        ),
                      ],
                      if (dbPlayer.isHot) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: const Text(
                            'HOT',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 7,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: r.s(5)),
                  Wrap(
                    spacing: r.s(4),
                    runSpacing: 2,
                    children: [
                      _miniAttrChip(
                        '⚡ ${dbPlayer.speed ?? 50}',
                        const Color(0xFFEF4444),
                      ),
                      _miniAttrChip(
                        '⚙ ${dbPlayer.technique ?? 50}',
                        const Color(0xFF3B82F6),
                      ),
                      _miniAttrChip(
                        '💪 ${dbPlayer.physical ?? 50}',
                        const Color(0xFF10B981),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Posición
            SizedBox(
              width: r.s(52),
              child: Center(
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: r.s(7),
                    vertical: r.s(4),
                  ),
                  decoration: BoxDecoration(
                    color: posColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: posColor.withValues(alpha: 0.4),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    posLabel,
                    style: TextStyle(
                      fontSize: r.sp(10),
                      fontWeight: FontWeight.bold,
                      color: posColor,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
            ),
            // Salario
            SizedBox(
              width: r.s(52),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _formatSalary(dbPlayer.salary),
                    style: TextStyle(
                      fontSize: r.sp(11),
                      fontWeight: FontWeight.w600,
                      color: AppColors.textS(context),
                    ),
                  ),
                  Text(
                    '/sem',
                    style: TextStyle(fontSize: r.sp(9), color: _textMuted),
                  ),
                ],
              ),
            ),
            // Rating
            SizedBox(
              width: r.s(52),
              child: Center(
                child: ListenableBuilder(
                  listenable: _ratingChangesService,
                  builder: (context, child) {
                    final ratingChange = _ratingChangesService.getChange(
                      dbPlayer.id,
                    );

                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: r.s(40),
                          height: r.s(40),
                          decoration: BoxDecoration(
                            color: ratingColor,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: dbPlayer.rating >= 85
                                ? [
                                    BoxShadow(
                                      color: ratingColor.withValues(alpha: 0.4),
                                      blurRadius: 8,
                                      spreadRadius: 1,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Center(
                            child: Text(
                              '${dbPlayer.rating}',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: r.sp(14),
                              ),
                            ),
                          ),
                        ),
                        if (ratingChange != null) ...[
                          Positioned(
                            top: -8,
                            right: -8,
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0.0, end: 1.0),
                              duration: const Duration(milliseconds: 400),
                              curve: Curves.elasticOut,
                              builder: (context, value, child) {
                                return Transform.scale(
                                  scale: value,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ratingChange > 0
                                          ? const Color(0xFF10B981)
                                          : ratingChange < 0
                                          ? const Color(0xFFEF4444)
                                          : const Color(0xFF6B7280),
                                      borderRadius: BorderRadius.circular(8),
                                      boxShadow: [
                                        BoxShadow(
                                          color:
                                              (ratingChange > 0
                                                      ? const Color(0xFF10B981)
                                                      : ratingChange < 0
                                                      ? const Color(0xFFEF4444)
                                                      : const Color(0xFF6B7280))
                                                  .withValues(alpha: 0.5),
                                          blurRadius: 4,
                                          spreadRadius: 1,
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      ratingChange > 0
                                          ? '↑+$ratingChange'
                                          : ratingChange < 0
                                          ? '↓$ratingChange'
                                          : '=',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 8,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniAttrChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  String _formatSalary(int salary) {
    if (salary >= 1000) return '${(salary / 1000).toStringAsFixed(0)}K';
    return '$salary';
  }

  Widget _buildPlayerAvatarFromDb(db.Player player) {
    final posColor = PositionHelper.getBestColor(
      player.position,
      player.positionDetail,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Cartoon avatar with glow
        PlayerCartoonAvatar(
          playerName: player.name,
          nationality: player.nationality,
          position: player.position,
          rating: player.rating,
          positionColor: player.isInjured ? const Color(0xFFEF4444) : posColor,
          size: 48,
        ),
        // Nationality flag
        Positioned(
          bottom: -2,
          right: -2,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: const Color(0xFF1F2937),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF374151), width: 1.5),
            ),
            child: Center(
              child: Text(
                PositionHelper.nationalityToFlag(player.nationality),
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ),
        ),
        // HOT badge
        if (player.isHot)
          Positioned(
            top: -2,
            right: -4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(3),
              ),
              child: const Text(
                'HOT',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 7,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // Helper methods
  PlayerPosition _getPlayerPosition(String position) {
    switch (position.toUpperCase()) {
      case 'DEF':
      case 'DEFENSA':
      case 'DF':
        return PlayerPosition.defensa;
      case 'MED':
      case 'MEDIO':
      case 'M':
        return PlayerPosition.medio;
      case 'DEL':
      case 'DELANTERO':
      case 'D':
        return PlayerPosition.delantero;
      case 'POR':
      case 'PORTERO':
      case 'PO':
        return PlayerPosition.portero;
      default:
        return PlayerPosition.medio;
    }
  }

  Color _getRatingColor(int rating) {
    if (rating >= 85) return const Color(0xFF14B8A6); // teal-500
    if (rating >= 81) return const Color(0xFF0D9488); // teal-600
    if (rating >= 75) return const Color(0xFF0F766E); // teal-700
    if (rating >= 65) return const Color(0xFF6B7280); // gray-500
    return const Color(0xFF9CA3AF); // gray-400
  }

  // ─────────────────────── FILTER DIALOG ───────────────────────

  void _showFilterDialog() {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        // FILTER-DIALOG-FIX: el diálogo es una ruta overlay INDEPENDIENTE del
        // State de la pantalla. Los setState de _buildFilterOption/
        // _buildSortOption/SwitchListTile reconstruían la pantalla DEBAJO pero
        // no el diálogo: el check/color de la opción elegida no cambiaba
        // hasta cerrar y reabrir. El StatefulBuilder interior reconstruye el
        // contenido del diálogo en cada cambio (y el setState de pantalla
        // sigue aplicando el filtro a la lista en vivo).
        return AlertDialog(
          backgroundColor: AppColors.surface(context),
          title: Text(
            'Filtrar y Ordenar',
            style: TextStyle(
              color: AppColors.textP(context),
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Sección de Filtro
                Text(
                  'FILTRAR POR POSICIÓN',
                  style: TextStyle(
                    color: AppColors.textS(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                StatefulBuilder(
                  builder: (context, setDialogState) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildFilterOption('Todos', setDialogState),
                      _buildFilterOption('Portero', setDialogState),
                      _buildFilterOption('Defensa', setDialogState),
                      _buildFilterOption('Medio', setDialogState),
                      _buildFilterOption('Delantero', setDialogState),
                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 8),
                      Text(
                        'ORDENAR POR',
                        style: TextStyle(
                          color: AppColors.textS(context),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildSortOption('Overall', setDialogState),
                      _buildSortOption('Nombre', setDialogState),
                      _buildSortOption('Edad', setDialogState),
                      _buildSortOption('Valor', setDialogState),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Orden ascendente',
                          style: TextStyle(
                            color: AppColors.textP(context),
                            fontSize: 14,
                          ),
                        ),
                        value: _sortAscending,
                        onChanged: (value) {
                          setState(() => _sortAscending = value);
                          setDialogState(() {});
                        },
                        activeThumbColor: AppColors.primary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('CERRAR'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilterOption(String position, StateSetter setDialogState) {
    final isSelected = _filterPosition == position;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        position,
        style: TextStyle(
          color: isSelected ? AppColors.primary : AppColors.textP(context),
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          fontSize: 14,
        ),
      ),
      trailing: isSelected
          ? Icon(Icons.check_circle, color: AppColors.primary, size: 20)
          : null,
      onTap: () {
        setState(() => _filterPosition = position);
        setDialogState(() {});
      },
    );
  }

  Widget _buildSortOption(String sortType, StateSetter setDialogState) {
    final isSelected = _sortBy == sortType;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        sortType,
        style: TextStyle(
          color: isSelected ? AppColors.primary : AppColors.textP(context),
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          fontSize: 14,
        ),
      ),
      trailing: isSelected
          ? Icon(Icons.check_circle, color: AppColors.primary, size: 20)
          : null,
      onTap: () {
        setState(() => _sortBy = sortType);
        setDialogState(() {});
      },
    );
  }
}
