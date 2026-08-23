import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../core/utils/responsive.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

class LeagueTableScreen extends StatefulWidget {
  final String? leagueId;
  final String? userTeamId;

  const LeagueTableScreen({super.key, this.leagueId, this.userTeamId});

  @override
  State<LeagueTableScreen> createState() => _LeagueTableScreenState();
}

class _LeagueTableScreenState extends State<LeagueTableScreen> {
  // TEAMS-MAP-CACHE-FIX: antes CADA fila de la tabla tenía su propio
  // FutureBuilder(getTeam) inline (+ otro para el líder): cada emisión del
  // stream de standings relanzaba N+1 consultas y las celdas parpadeaban a
  // 'Cargando...'/'Team xxxx'. Ahora UNA consulta getTeamsByLeague se resuelve
  // en un Map<String, Team> cacheado por leagueId y compartido por toda la
  // pantalla.
  String? _teamsCacheKey;
  Future<Map<String, db.Team>>? _teamsMapFuture;

  Future<Map<String, db.Team>> _resolveTeamsMap(
    DataManager dataManager,
    String leagueId,
  ) {
    if (_teamsCacheKey != leagueId) {
      _teamsCacheKey = leagueId;
      _teamsMapFuture = dataManager.teamRepository
          .getTeamsByLeague(leagueId)
          .then(
            (teams) => {for (final t in teams) t.id: t},
          );
    }
    return _teamsMapFuture!;
  }

  @override
  Widget build(BuildContext context) {
    final dataManager = DataManagerProvider.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final leagueId = widget.leagueId;
    final userTeamId = widget.userTeamId;

    final Color bg = AppColors.background(context);
    final Color surf = AppColors.surface(context);
    final Color textP = AppColors.textP(context);
    final Color textS = AppColors.textS(context);
    final Color borderCol = AppColors.div(context);
    final Color primary = AppColors.primary;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            FmTopBar(
              title: 'CLASIFICACIÓN',
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              // ✅ FIXED: Use StreamBuilder instead of FutureBuilder to prevent unnecessary calls
              child: StreamBuilder<db.GameState?>(
                stream: dataManager.gameStateRepository.watchGameState(),
                builder: (context, gameStateSnapshot) {
                  final gameState = gameStateSnapshot.data;
                  final effectiveLeagueId = leagueId ?? gameState?.leagueId;
                  final effectiveUserTeamId = userTeamId ?? gameState?.teamId;

                  if (effectiveLeagueId == null || effectiveLeagueId.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.emoji_events_rounded,
                            size: 64,
                            color: textS.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No hay datos de clasificación',
                            style: TextStyle(fontSize: 16, color: textS),
                          ),
                        ],
                      ),
                    );
                  }

                  return StreamBuilder<List<db.League>>(
                    stream: dataManager.leagueRepository.watchLeagueTable(
                      effectiveLeagueId,
                    ),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return Center(
                          child: CircularProgressIndicator(color: primary),
                        );
                      }

                      final standings = snapshot.data ?? [];

                      if (standings.isNotEmpty) {
                        debugPrint(
                          '🏆 Clasificación cargada: ${standings.length} equipos',
                        );
                        try {
                          final userEntry = standings.firstWhere(
                            (s) => s.teamId == effectiveUserTeamId,
                            orElse: () => standings.first,
                          );
                          debugPrint(
                            '   Posición: ${userEntry.position}, Puntos: ${userEntry.points}',
                          );
                          debugPrint(
                            '   PJ: ${userEntry.played}, V-E-D: ${userEntry.wins}-${userEntry.draws}-${userEntry.losses}',
                          );
                        } catch (e) {
                          debugPrint(
                            '⚠️ Error obteniendo datos del equipo: $e',
                          );
                        }
                      }

                      if (standings.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.emoji_events_rounded,
                                size: 64,
                                color: textS.withValues(alpha: 0.5),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'No hay datos de clasificación',
                                style: TextStyle(fontSize: 16, color: textS),
                              ),
                            ],
                          ),
                        );
                      }

                      // Sort by position
                      final sortedStandings = List<db.League>.from(standings)
                        ..sort((a, b) => a.position.compareTo(b.position));

                      return ListView(
                        padding: EdgeInsets.fromLTRB(
                          Responsive.of(context).screenPadding,
                          Responsive.of(context).s(14),
                          Responsive.of(context).screenPadding,
                          100,
                        ),
                        children: [
                          // Legend
                          Container(
                            padding: EdgeInsets.all(
                              Responsive.of(context).s(12),
                            ),
                            decoration: BoxDecoration(
                              color: surf,
                              borderRadius: BorderRadius.circular(
                                Responsive.of(context).cardRadius,
                              ),
                              border: Border.all(color: borderCol),
                            ),
                            child: Row(
                              children: [
                                _legendItem(
                                  'Champions',
                                  AppColors.green,
                                  isDark,
                                ),
                                SizedBox(width: Responsive.of(context).s(16)),
                                _legendItem('Europa', AppColors.accent, isDark),
                                SizedBox(width: Responsive.of(context).s(16)),
                                _legendItem('Descenso', AppColors.red, isDark),
                              ],
                            ),
                          ),
                          SizedBox(height: Responsive.of(context).s(14)),

                          // Table Header
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: Responsive.of(context).s(12),
                              vertical: Responsive.of(context).s(10),
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.black.withValues(alpha: 0.3)
                                  : Colors.black.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: Responsive.of(context).s(30),
                                  child: _headerText('#', textS, context),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: _headerText('EQUIPO', textS, context),
                                ),
                                SizedBox(
                                  width: Responsive.of(context).s(32),
                                  child: _headerText('PJ', textS, context),
                                ),
                                SizedBox(
                                  width: Responsive.of(context).s(32),
                                  child: _headerText('G', textS, context),
                                ),
                                SizedBox(
                                  width: Responsive.of(context).s(32),
                                  child: _headerText('E', textS, context),
                                ),
                                SizedBox(
                                  width: Responsive.of(context).s(32),
                                  child: _headerText('P', textS, context),
                                ),
                                SizedBox(
                                  width: Responsive.of(context).s(40),
                                  child: _headerText('GD', textS, context),
                                ),
                                SizedBox(
                                  width: Responsive.of(context).s(38),
                                  child: _headerText('PTS', textS, context),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: Responsive.of(context).s(8)),

                          // Table Rows
                          ...sortedStandings.map((standing) {
                            final isUserTeam =
                                standing.teamId == (effectiveUserTeamId ?? '');
                            final Color? positionColor = _getPositionColor(
                              standing.position,
                              sortedStandings.length,
                            );

                            return Container(
                              margin: EdgeInsets.only(
                                bottom: Responsive.of(context).s(6),
                              ),
                              decoration: BoxDecoration(
                                color: isUserTeam
                                    ? primary.withValues(alpha: 0.1)
                                    : surf,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isUserTeam
                                      ? primary.withValues(alpha: 0.4)
                                      : borderCol,
                                  width: isUserTeam ? 2 : 1,
                                ),
                              ),
                              padding: EdgeInsets.symmetric(
                                horizontal: Responsive.of(context).s(12),
                                vertical: Responsive.of(context).s(12),
                              ),
                              child: Row(
                                children: [
                                  // Position
                                  SizedBox(
                                    width: Responsive.of(context).s(30),
                                    child: Row(
                                      children: [
                                        if (positionColor != null)
                                          Container(
                                            width: 4,
                                            height: Responsive.of(
                                              context,
                                            ).s(24),
                                            decoration: BoxDecoration(
                                              color: positionColor,
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        SizedBox(
                                          width: Responsive.of(context).s(6),
                                        ),
                                        Text(
                                          standing.position.toString(),
                                          style: TextStyle(
                                            fontSize: Responsive.of(
                                              context,
                                            ).sp(14),
                                            fontWeight: FontWeight.w800,
                                            color: textP,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Team Name (loaded from Teams table)
                                  Expanded(
                                    flex: 3,
                                    child: FutureBuilder<Map<String, db.Team>>(
                                      // TEAMS-MAP-CACHE-FIX: lookup local,
                                      // sin consulta por fila.
                                      future: _resolveTeamsMap(
                                        dataManager,
                                        effectiveLeagueId,
                                      ),
                                      builder: (context, teamSnapshot) {
                                        final team = teamSnapshot
                                            .data?[standing.teamId];
                                        final teamName =
                                            teamSnapshot.hasData && team != null
                                            ? team.name
                                            : 'Team ${standing.teamId.substring(0, 8)}';

                                        return Text(
                                          teamName,
                                          style: TextStyle(
                                            fontSize: Responsive.of(
                                              context,
                                            ).sp(13),
                                            fontWeight: isUserTeam
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: textP,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        );
                                      },
                                    ),
                                  ),

                                  // Played
                                  SizedBox(
                                    width: Responsive.of(context).s(32),
                                    child: _cellText(
                                      standing.played.toString(),
                                      textP,
                                      context: context,
                                    ),
                                  ),

                                  // Won
                                  SizedBox(
                                    width: Responsive.of(context).s(32),
                                    child: _cellText(
                                      standing.wins.toString(),
                                      textP,
                                      context: context,
                                    ),
                                  ),

                                  // Drawn
                                  SizedBox(
                                    width: Responsive.of(context).s(32),
                                    child: _cellText(
                                      standing.draws.toString(),
                                      textP,
                                      context: context,
                                    ),
                                  ),

                                  // Lost
                                  SizedBox(
                                    width: Responsive.of(context).s(32),
                                    child: _cellText(
                                      standing.losses.toString(),
                                      textP,
                                      context: context,
                                    ),
                                  ),

                                  // Goal Difference
                                  SizedBox(
                                    width: Responsive.of(context).s(40),
                                    child: _cellText(
                                      standing.goalDifference >= 0
                                          ? '+${standing.goalDifference}'
                                          : standing.goalDifference.toString(),
                                      standing.goalDifference >= 0
                                          ? AppColors.green
                                          : AppColors.red,
                                      bold: true,
                                      context: context,
                                    ),
                                  ),

                                  // Points
                                  SizedBox(
                                    width: Responsive.of(context).s(38),
                                    child: Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: Responsive.of(context).s(8),
                                        vertical: Responsive.of(context).s(4),
                                      ),
                                      decoration: BoxDecoration(
                                        color: primary.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        standing.points.toString(),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: Responsive.of(
                                            context,
                                          ).sp(13),
                                          fontWeight: FontWeight.w900,
                                          color: primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),

                          const SizedBox(height: 16),

                          // Form Summary
                          if (sortedStandings.isNotEmpty) ...[
                            Builder(
                              builder: (context) {
                                // Check if the season has started (any team has played)
                                final seasonStarted = sortedStandings.any(
                                  (standing) => standing.played > 0,
                                );

                                if (!seasonStarted) {
                                  // Season hasn't started yet
                                  return Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: surf,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: borderCol),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'ESTADÍSTICAS GENERALES',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: textS,
                                            letterSpacing: 0.8,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceAround,
                                          children: [
                                            _summaryItem(
                                              'Total Equipos',
                                              sortedStandings.length.toString(),
                                              textP,
                                              textS,
                                              ctx: context,
                                            ),
                                            _summaryItem(
                                              'Líder',
                                              'Sin datos',
                                              textP,
                                              textS,
                                              ctx: context,
                                            ),
                                            _summaryItem(
                                              'Puntos Líder',
                                              '-',
                                              textP,
                                              textS,
                                              ctx: context,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                }

                                // Season has started, show leader
                                return FutureBuilder<Map<String, db.Team>>(
                                  // TEAMS-MAP-CACHE-FIX: mismo mapa cacheado
                                  // (una sola consulta para toda la pantalla).
                                  future: _resolveTeamsMap(
                                    dataManager,
                                    effectiveLeagueId,
                                  ),
                                  builder: (context, teamSnapshot) {
                                    final leaderTeam = teamSnapshot
                                        .data?[sortedStandings.first.teamId];
                                    final leaderName = teamSnapshot.hasError
                                        ? 'Error'
                                        : (leaderTeam?.name ?? 'Cargando...');

                                    return Container(
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: surf,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: borderCol),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'ESTADÍSTICAS GENERALES',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: textS,
                                              letterSpacing: 0.8,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceAround,
                                            children: [
                                              _summaryItem(
                                                'Total Equipos',
                                                sortedStandings.length
                                                    .toString(),
                                                textP,
                                                textS,
                                                ctx: context,
                                              ),
                                              _summaryItem(
                                                'Líder',
                                                leaderName,
                                                textP,
                                                textS,
                                                ctx: context,
                                              ),
                                              _summaryItem(
                                                'Puntos Líder',
                                                sortedStandings.first.points
                                                    .toString(),
                                                textP,
                                                textS,
                                                ctx: context,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                          ],
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      // ✅ Bottom Nav Bar ahora es global en MainNavigationScreen
    );
  }

  Widget _legendItem(String label, Color color, bool isDark) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
          ),
        ),
      ],
    );
  }

  Widget _headerText(String text, Color color, BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: Responsive.of(context).sp(11),
        fontWeight: FontWeight.w800,
        color: color,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _cellText(
    String text,
    Color color, {
    bool bold = false,
    BuildContext? context,
  }) {
    final fontSize = context != null ? Responsive.of(context).sp(13) : 13.0;
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
        color: color,
      ),
    );
  }

  Widget _summaryItem(
    String label,
    String value,
    Color textP,
    Color textS, {
    BuildContext? ctx,
  }) {
    final r = ctx != null ? Responsive.of(ctx) : null;
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: r?.sp(24) ?? 24,
            fontWeight: FontWeight.w700,
            color: textP,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: r?.sp(11) ?? 11, color: textS),
        ),
      ],
    );
  }

  Color? _getPositionColor(int position, int totalTeams) {
    // Champions League spots (top 4)
    if (position <= 4) {
      return AppColors.green;
    }
    // Europa League spots (5-6)
    if (position <= 6) {
      return AppColors.accent;
    }
    // Relegation zone (bottom 3)
    if (position > totalTeams - 3) {
      return AppColors.red;
    }
    return null;
  }
}
