import '../../core/ui/push_once.dart';
import 'package:flutter/material.dart';
import '../../core/constants/game_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/design_tokens.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../calendar/season_calendar_screen.dart';

class CompetitionsScreen extends StatelessWidget {
  const CompetitionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.background(context);
    final surf = AppColors.surface(context);
    final borderCol = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final primary = AppColors.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dataManager = DataManagerProvider.of(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            FmTopBar(
              title: 'COMPETICIONES',
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: StreamBuilder<db.GameState?>(
                stream: dataManager.gameStateRepository.watchGameState(),
                builder: (context, gsSnapshot) {
                  final gameState = gsSnapshot.data;

                  // Fuente de verdad para posición/puntos: tabla de liga.
                  final leagueId = gameState?.leagueId ?? '';
                  final teamId = gameState?.teamId ?? '';

                  return StreamBuilder<List<db.League>>(
                    stream: leagueId.isNotEmpty
                        ? dataManager.leagueRepository.watchLeagueTable(
                            leagueId,
                          )
                        : Stream<List<db.League>>.empty(),
                    builder: (context, leagueSnap) {
                      db.League? userEntry;
                      final table = leagueSnap.data;
                      if (table != null && teamId.isNotEmpty) {
                        try {
                          userEntry = table.firstWhere(
                            (entry) => entry.teamId == teamId,
                          );
                        } catch (_) {
                          // TABLA-FIX: si el equipo no está en la tabla, NO usar
                          // el líder (antes `table.first` mostraba la posición
                          // del 1º como propia). Se deja null → se usa el valor
                          // guardado en gameState.
                          userEntry = null;
                        }
                      }

                      final effectiveLeaguePosition =
                          userEntry?.position ?? gameState?.leaguePosition;
                      final effectiveLeaguePoints =
                          userEntry?.points ?? (gameState?.leaguePoints ?? 0);
                      final effectiveLeagueWins =
                          userEntry?.wins ?? (gameState?.leagueWins ?? 0);
                      final effectiveLeagueDraws =
                          userEntry?.draws ?? (gameState?.leagueDraws ?? 0);
                      final effectiveLeagueLosses =
                          userEntry?.losses ?? (gameState?.leagueLosses ?? 0);

                      return StreamBuilder<List<db.Competition>>(
                        stream: dataManager.competitionRepository
                            .watchCompetitions(),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return Center(
                              child: CircularProgressIndicator(color: primary),
                            );
                          }

                          final competitions = snapshot.data ?? [];

                          return ListView(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                            children: [
                              // â”€â”€ LIGAS ACTIVAS â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                              if (competitions.isNotEmpty) ...[
                                _sectionHeader(
                                  'Competiciones Activas',
                                  competitions.length,
                                  textP,
                                ),
                                const SizedBox(height: 12),
                                ...competitions.map(
                                  (comp) => Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: _buildActiveCard(
                                      context,
                                      comp,
                                      gameState,
                                      surf,
                                      borderCol,
                                      textP,
                                      textS,
                                      primary,
                                      isDark,
                                      leaguePosition: effectiveLeaguePosition,
                                      leaguePoints: effectiveLeaguePoints,
                                      leagueWins: effectiveLeagueWins,
                                      leagueDraws: effectiveLeagueDraws,
                                      leagueLosses: effectiveLeagueLosses,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 24),
                              ],

                              // â”€â”€ COPA NACIONAL â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                              _sectionHeader('Copa Nacional', null, textP),
                              const SizedBox(height: 12),
                              _buildLockedCard(
                                name: _getCopaNombre(
                                  gameState?.leagueName,
                                  competitions,
                                ),
                                subtitle: 'Copa',
                                icon: Icons.emoji_events_rounded,
                                color: const Color(0xFFFFD700),
                                reason: 'Disponible en próximas temporadas',
                                surf: surf,
                                borderCol: borderCol,
                                textP: textP,
                                textS: textS,
                                isDark: isDark,
                              ),
                              const SizedBox(height: 24),

                              // â”€â”€ COMPETICIONES EUROPEAS â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                              _sectionHeader(
                                'Competiciones Europeas',
                                null,
                                textP,
                              ),
                              const SizedBox(height: 12),
                              _buildLockedCard(
                                name: 'Champions League',
                                subtitle: 'UEFA · Europa',
                                icon: Icons.star_rounded,
                                color: const Color(0xFF1E3A8A),
                                reason: _euroUnlockHint(
                                  effectiveLeaguePosition,
                                  1,
                                  4,
                                ),
                                surf: surf,
                                borderCol: borderCol,
                                textP: textP,
                                textS: textS,
                                isDark: isDark,
                              ),
                              const SizedBox(height: 8),
                              _buildLockedCard(
                                name: 'Europa League',
                                subtitle: 'UEFA · Europa',
                                icon: Icons.public_rounded,
                                color: const Color(0xFFFF6B35),
                                reason: _euroUnlockHint(
                                  effectiveLeaguePosition,
                                  5,
                                  7,
                                ),
                                surf: surf,
                                borderCol: borderCol,
                                textP: textP,
                                textS: textS,
                                isDark: isDark,
                              ),
                              const SizedBox(height: 8),
                              _buildLockedCard(
                                name: 'Conference League',
                                subtitle: 'UEFA · Europa',
                                icon: Icons.language_rounded,
                                color: const Color(0xFF10B981),
                                reason: _euroUnlockHint(
                                  effectiveLeaguePosition,
                                  8,
                                  10,
                                ),
                                surf: surf,
                                borderCol: borderCol,
                                textP: textP,
                                textS: textS,
                                isDark: isDark,
                              ),
                            ],
                          );
                        },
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

  // â”€â”€â”€ SECTION HEADER â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _sectionHeader(String title, int? count, Color textP) {
    return Row(
      children: [
        Flexible(
          child: Text(
            count != null ? '$title ($count)' : title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: textP,
            ),
          ),
        ),
      ],
    );
  }

  // â”€â”€â”€ ACTIVE COMPETITION CARD â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildActiveCard(
    BuildContext context,
    db.Competition comp,
    db.GameState? gs,
    Color surf,
    Color borderCol,
    Color textP,
    Color textS,
    Color primary,
    bool isDark, {
    int? leaguePosition,
    int leaguePoints = 0,
    int leagueWins = 0,
    int leagueDraws = 0,
    int leagueLosses = 0,
  }) {
    final color = _getCompetitionColor(comp.type);
    final icon = _getCompetitionIcon(comp.type);

    final currentWeek = gs?.currentWeek ?? 1;
    const totalWeeks = GameConstants.totalGameweeks;
    final progress = (currentWeek / totalWeeks).clamp(0.0, 1.0).toDouble();

    final pos = leaguePosition ?? gs?.leaguePosition;
    final pts = leaguePoints;
    final wins = leagueWins;
    final draws = leagueDraws;
    final losses = leagueLosses;

    return Container(
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primary.withValues(alpha: 0.5), width: 2),
        boxShadow: [
          BoxShadow(color: primary.withValues(alpha: 0.1), blurRadius: 12),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color, width: 2),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      comp.name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: textP,
                      ),
                    ),
                    Text(
                      '${_formatCompetitionType(comp.type)} · ${comp.country ?? ''}',
                      style: TextStyle(fontSize: 13, color: textS),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: primary.withValues(alpha: 0.4)),
                ),
                child: Text(
                  'ACTIVA',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: primary,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Season progress bar
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Progreso de temporada',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: textS),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'J$currentWeek / J$totalWeeks',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: textS,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: color.withValues(alpha: 0.15),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Stats row: Position | Points | W/D/L
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.2)
                  : Colors.black.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderCol),
            ),
            child: Row(
              children: [
                _statItem(
                  pos != null ? '$posº' : '-',
                  'POSICIÓN',
                  textS,
                  textP,
                  color,
                ),
                _divider(borderCol),
                _statItem('$pts', 'PUNTOS', textS, textP, color),
                _divider(borderCol),
                _statItem(
                  '$wins',
                  'V',
                  textS,
                  textP,
                  DesignTokens.matchWin,
                ),
                _divider(borderCol),
                _statItem(
                  '$draws',
                  'E',
                  textS,
                  textP,
                  DesignTokens.matchDraw,
                ),
                _divider(borderCol),
                _statItem(
                  '$losses',
                  'D',
                  textS,
                  textP,
                  DesignTokens.matchLoss,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.calendar_today_rounded, size: 14, color: textS),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Temporada ${comp.currentSeason ?? '-'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: textS),
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => pushScreenOnce(
                  context,
                  (_) => SeasonCalendarScreen(
                    competitionFilter: comp.name,
                    competitionId: comp.id,
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: primary.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_month_rounded,
                        size: 13,
                        color: primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Ver Calendario',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statItem(
    String value,
    String label,
    Color textS,
    Color textP,
    Color valueColor,
  ) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: textS,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider(Color borderCol) {
    return Container(width: 1, height: 32, color: borderCol);
  }

  // â”€â”€â”€ LOCKED CARD â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildLockedCard({
    required String name,
    required String subtitle,
    required IconData icon,
    required Color color,
    required String reason,
    required Color surf,
    required Color borderCol,
    required Color textP,
    required Color textS,
    required bool isDark,
  }) {
    return Opacity(
      opacity: 0.65,
      child: Container(
        decoration: BoxDecoration(
          color: surf,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderCol, width: 1),
        ),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: color.withValues(alpha: 0.4),
                  width: 1.5,
                ),
              ),
              child: Icon(icon, color: color.withValues(alpha: 0.7), size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: textP,
                    ),
                  ),
                  Text(subtitle, style: TextStyle(fontSize: 12, color: textS)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 11, color: textS),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          reason,
                          style: TextStyle(
                            fontSize: 11,
                            color: textS,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: textS.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Pronto',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: textS,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // â”€â”€â”€ HELPERS â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  String _getCopaNombre(String? leagueName, List<db.Competition> competitions) {
    final country = competitions.isNotEmpty
        ? competitions.first.country?.toLowerCase()
        : null;
    final ln = (leagueName ?? '').toLowerCase();

    if (country == 'españa' ||
        ln.contains('españ') ||
        ln.contains('spain') ||
        ln.contains('laliga') ||
        ln.contains('la liga')) {
      return 'Copa del Rey';
    } else if (country == 'francia' ||
        ln.contains('franc') ||
        ln.contains('ligue')) {
      return 'Coupe de France';
    } else if (country == 'england' ||
        country == 'inglaterra' ||
        ln.contains('premier')) {
      return 'FA Cup';
    } else if (country == 'alemania' ||
        country == 'germany' ||
        ln.contains('bundesliga')) {
      return 'DFB-Pokal';
    } else if (country == 'italia' ||
        country == 'italy' ||
        ln.contains('serie')) {
      return 'Coppa Italia';
    } else if (country == 'portugal' || ln.contains('portug')) {
      return 'Taça de Portugal';
    } else {
      return 'Copa Nacional';
    }
  }

  String _euroUnlockHint(int? position, int from, int to) {
    if (position == null) {
      return 'Clasifica entre los $fromº - $toº de tu liga';
    }
    if (position >= from && position <= to) {
      return '¡Vas en posición $positionº! Continúa así';
    }
    return 'Clasifica entre los $fromº - $toº de tu liga';
  }

  // â”€â”€â”€ COLOR / ICON / TYPE â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Color _getCompetitionColor(String type) {
    switch (type) {
      case 'league':
        return AppColors.primary;
      case 'cup':
        return AppColors.accent;
      case 'champions':
      case 'international':
        return AppColors.green;
      default:
        return AppColors.primary;
    }
  }

  IconData _getCompetitionIcon(String type) {
    switch (type) {
      case 'league':
        return Icons.table_chart_rounded;
      case 'cup':
        return Icons.emoji_events_rounded;
      case 'champions':
      case 'international':
        return Icons.public_rounded;
      default:
        return Icons.sports_soccer_rounded;
    }
  }

  String _formatCompetitionType(String type) {
    switch (type) {
      case 'league':
        return 'Liga';
      case 'cup':
        return 'Copa';
      case 'champions':
        return 'Champions';
      case 'international':
        return 'Internacional';
      default:
        return type;
    }
  }
}
