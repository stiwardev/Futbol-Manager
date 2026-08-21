import 'package:flutter/material.dart';

import '../../core/navigation/fm_main_nav.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_bottom_nav_bar.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

class TeamDynamicsScreen extends StatelessWidget {
  const TeamDynamicsScreen({super.key});

  // ── Primary colour for this screen (teal/green) ──
  static const Color _primary = AppColors.primary;
  static const Color _success = AppColors.green;
  static const Color _warning = AppColors.accent;
  static const Color _danger = AppColors.red;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.backgroundDark : AppColors.backgroundLight;
    final surface = isDark ? AppColors.cardDark : AppColors.cardLight;
    final surfaceDarker = AppColors.surface(context);
    final textPrimary = isDark
        ? AppColors.textPrimary
        : AppColors.textPrimaryLight;
    final borderColor = AppColors.div(context);
    final dataManager = DataManagerProvider.of(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: StreamBuilder<db.TeamMoraleData?>(
          stream: dataManager.moraleRepository.watchTeamMorale(),
          builder: (context, teamMoraleSnapshot) {
            final teamMorale = teamMoraleSnapshot.data;

            return StreamBuilder<List<db.PlayerMoraleData>>(
              stream: dataManager.moraleRepository.watchPlayerMorales(),
              builder: (context, playerMoralesSnapshot) {
                final playerMorales = playerMoralesSnapshot.data ?? [];

                return CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: _buildHeader(
                        context,
                        isDark,
                        surfaceDarker,
                        textPrimary,
                        borderColor,
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                        child: _buildArmoniaCard(
                          context,
                          isDark,
                          surface,
                          textPrimary,
                          borderColor,
                          teamMorale,
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                        child: _buildRelacionesSection(
                          context,
                          isDark,
                          surface,
                          textPrimary,
                          borderColor,
                          dataManager,
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 20, 0, 0),
                        child: _buildAlertasSection(
                          context,
                          isDark,
                          surface,
                          textPrimary,
                          playerMorales,
                        ),
                      ),
                    ),
                    // FIX-AUDIT-BETA2a: secciones OCULTADAS durante la beta.
                    // "Jerarquía del Equipo" mostraba 'Jugador #1/#2' con
                    // datos reales de moral y "Grupos Sociales" era 100%
                    // mock ('Grupo Principal +4 · 70%'). Presentar datos
                    // inventados como reales induce a decisiones erróneas;
                    // se reconnectarán cuando resuelvan nombres/capitán y
                    // grupos derivados de relaciones reales.
                    const SliverToBoxAdapter(child: SizedBox(height: 24)),
                  ],
                );
              },
            );
          },
        ),
      ),
      floatingActionButton: _buildFab(context, surface, textPrimary),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: _buildBottomNav(
        context,
        isDark,
        surfaceDarker,
        borderColor,
      ),
    );
  }

  // ─── Header ──────────────────────────────────────────────────────────────
  Widget _buildHeader(
    BuildContext context,
    bool isDark,
    Color surfaceDarker,
    Color textPrimary,
    Color borderColor,
  ) {
    return FmTopBar(
      title: 'DINÁMICA',
      onBack: () => Navigator.pop(context),
      trailing: IconButton(
        icon: const Icon(Icons.help_outline_rounded, color: _primary),
        onPressed: () => _showHelpDialog(context),
      ),
    );
  }

  // ─── Armonía General card ─────────────────────────────────────────────────
  Widget _buildArmoniaCard(
    BuildContext context,
    bool isDark,
    Color surface,
    Color textPrimary,
    Color borderColor,
    db.TeamMoraleData? teamMorale,
  ) {
    final subColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;
    final miniCardBg = isDark
        ? const Color(0xFF1F2937).withValues(alpha: 0.5)
        : const Color(0xFFF9FAFB);
    final miniCardBorder = isDark
        ? const Color(0xFF374151).withValues(alpha: 0.5)
        : const Color(0xFFE5E7EB);

    // Use team morale data or defaults
    final cohesion = teamMorale?.chemistryCohesion ?? 75;
    final morale = teamMorale?.overallMorale ?? 75;
    final confidence = teamMorale?.managerConfidence ?? 75;
    final atmosphere = teamMorale?.trainingAtmosphere ?? 75;

    // Determine status label and color
    String statusLabel;
    Color statusColor;
    IconData statusIcon;

    if (morale >= 85) {
      statusLabel = 'Excelente';
      statusColor = _success;
      statusIcon = Icons.sentiment_very_satisfied_rounded;
    } else if (morale >= 70) {
      statusLabel = 'Buena';
      statusColor = _primary;
      statusIcon = Icons.sentiment_satisfied_rounded;
    } else if (morale >= 50) {
      statusLabel = 'Regular';
      statusColor = _warning;
      statusIcon = Icons.sentiment_neutral_rounded;
    } else {
      statusLabel = 'Baja';
      statusColor = _danger;
      statusIcon = Icons.sentiment_dissatisfied_rounded;
    }

    // Helper for morale value label
    String moraleLabel(int value) {
      if (value >= 85) return 'Alta';
      if (value >= 70) return 'Med';
      if (value >= 50) return 'Baja';
      return 'Muy Baja';
    }

    // Helper for atmosphere pressure label
    String pressureLabel(int value) {
      if (value >= 85) return 'Muy Alta';
      if (value >= 70) return 'Alta';
      if (value >= 50) return 'Med';
      return 'Baja';
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(statusIcon, color: statusColor, size: 22),
                  const SizedBox(width: 8),
                  Text(
                    'Armonía General',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Cohesion bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Nivel de Cohesión',
                style: TextStyle(fontSize: 11, color: subColor),
              ),
              Text(
                '$cohesion%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: cohesion / 100,
              minHeight: 10,
              backgroundColor: isDark
                  ? const Color(0xFF374151)
                  : const Color(0xFFE5E7EB),
              valueColor: const AlwaysStoppedAnimation<Color>(_primary),
            ),
          ),
          const SizedBox(height: 16),
          // Mini stats row
          Row(
            children: [
              Expanded(
                child: _miniStat(
                  moraleLabel(morale),
                  'MORAL',
                  _success,
                  miniCardBg,
                  miniCardBorder,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _miniStat(
                  '$confidence',
                  'CONFIANZA',
                  _primary,
                  miniCardBg,
                  miniCardBorder,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _miniStat(
                  pressureLabel(atmosphere),
                  'PRESIÓN',
                  _warning,
                  miniCardBg,
                  miniCardBorder,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniStat(
    String value,
    String label,
    Color color,
    Color bg,
    Color border,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: Colors.grey.shade500,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Química y Relaciones del Equipo ──────────────────────────────────────
  Widget _buildRelacionesSection(
    BuildContext context,
    bool isDark,
    Color surface,
    Color textPrimary,
    Color borderColor,
    DataManager dataManager,
  ) {
    final subColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;

    return FutureBuilder<double>(
      future: dataManager.playerRelationshipsRepository.getTeamChemistryScore(),
      builder: (context, chemistrySnapshot) {
        final chemistryScore = chemistrySnapshot.data ?? 50.0;

        // Determine chemistry status
        String chemistryLabel;
        Color chemistryColor;
        IconData chemistryIcon;

        if (chemistryScore >= 80) {
          chemistryLabel = 'Excelente';
          chemistryColor = _success;
          chemistryIcon = Icons.favorite_rounded;
        } else if (chemistryScore >= 65) {
          chemistryLabel = 'Buena';
          chemistryColor = _primary;
          chemistryIcon = Icons.groups_rounded;
        } else if (chemistryScore >= 45) {
          chemistryLabel = 'Regular';
          chemistryColor = _warning;
          chemistryIcon = Icons.group_outlined;
        } else {
          chemistryLabel = 'Baja';
          chemistryColor = _danger;
          chemistryIcon = Icons.people_outline_rounded;
        }

        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Title
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(chemistryIcon, color: chemistryColor, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        'Química del Equipo',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: chemistryColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      chemistryLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: chemistryColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Chemistry Score
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Nivel de Química',
                    style: TextStyle(fontSize: 11, color: subColor),
                  ),
                  Text(
                    '${chemistryScore.toInt()}%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: chemistryColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: chemistryScore / 100,
                  minHeight: 10,
                  backgroundColor: isDark
                      ? const Color(0xFF374151)
                      : const Color(0xFFE5E7EB),
                  valueColor: AlwaysStoppedAnimation<Color>(chemistryColor),
                ),
              ),
              const SizedBox(height: 18),

              // Best Friends Section (if chemistry data available)
              if (chemistryScore > 0) ...[
                Text(
                  'MEJORES AMISTADES',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: subColor,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 10),
                FutureBuilder<List<db.PlayerRelationship>>(
                  future: _getTopFriendships(dataManager),
                  builder: (context, friendsSnapshot) {
                    final friendships = friendsSnapshot.data ?? [];

                    if (friendships.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'No hay datos de relaciones aún',
                          style: TextStyle(
                            fontSize: 12,
                            color: subColor,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      );
                    }

                    return Column(
                      children: friendships.take(5).map((rel) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _buildRelationshipItem(
                            rel,
                            _success,
                            Icons.favorite,
                            isDark,
                            textPrimary,
                            subColor,
                            borderColor,
                            dataManager,
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
                const SizedBox(height: 12),

                // Rivalries Section
                Text(
                  'RIVALIDADES A ATENDER',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: subColor,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 10),
                FutureBuilder<List<db.PlayerRelationship>>(
                  future: _getTopRivalries(dataManager),
                  builder: (context, rivalsSnapshot) {
                    final rivalries = rivalsSnapshot.data ?? [];

                    if (rivalries.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'No hay rivalidades detectadas',
                          style: TextStyle(
                            fontSize: 12,
                            color: subColor,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      );
                    }

                    return Column(
                      children: rivalries.take(3).map((rel) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _buildRelationshipItem(
                            rel,
                            _danger,
                            Icons.warning_amber_rounded,
                            isDark,
                            textPrimary,
                            subColor,
                            borderColor,
                            dataManager,
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<List<db.PlayerRelationship>> _getTopFriendships(
    DataManager dataManager,
  ) async {
    // Get all relationships and sort by highest strength
    final allRels = await dataManager.playerRelationshipsRepository.database
        .select(
          dataManager
              .playerRelationshipsRepository
              .database
              .playerRelationships,
        )
        .get();

    allRels.sort((a, b) => b.strength.compareTo(a.strength));
    return allRels.where((r) => r.strength >= 60).take(5).toList();
  }

  Future<List<db.PlayerRelationship>> _getTopRivalries(
    DataManager dataManager,
  ) async {
    // Get all relationships and sort by lowest strength
    final allRels = await dataManager.playerRelationshipsRepository.database
        .select(
          dataManager
              .playerRelationshipsRepository
              .database
              .playerRelationships,
        )
        .get();

    allRels.sort((a, b) => a.strength.compareTo(b.strength));
    return allRels.where((r) => r.strength < 40).take(3).toList();
  }

  Widget _buildRelationshipItem(
    db.PlayerRelationship relationship,
    Color statusColor,
    IconData icon,
    bool isDark,
    Color textPrimary,
    Color subColor,
    Color borderColor,
    DataManager dataManager,
  ) {
    return FutureBuilder<List<db.Player?>>(
      future: Future.wait([
        dataManager.playerRepository.getPlayer(relationship.player1Id),
        dataManager.playerRepository.getPlayer(relationship.player2Id),
      ]),
      builder: (context, playersSnapshot) {
        final players = playersSnapshot.data ?? [null, null];
        final player1 = players[0];
        final player2 = players[1];

        final player1Name =
            player1?.name ??
            'Jugador ${relationship.player1Id.substring(0, 8)}';
        final player2Name =
            player2?.name ??
            'Jugador ${relationship.player2Id.substring(0, 8)}';

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF1F2937).withValues(alpha: 0.3)
                : const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF374151).withValues(alpha: 0.5)
                  : const Color(0xFFE5E7EB),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: statusColor, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            player1Name,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: subColor,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            player2Name,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: relationship.strength / 100,
                              minHeight: 6,
                              backgroundColor: isDark
                                  ? const Color(0xFF374151)
                                  : const Color(0xFFE5E7EB),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                statusColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${relationship.strength}%',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ─── Alertas de Vestuario ─────────────────────────────────────────────────
  Widget _buildAlertasSection(
    BuildContext context,
    bool isDark,
    Color surface,
    Color textPrimary,
    List<db.PlayerMoraleData> playerMorales,
  ) {
    // Find players with low morale (below 60) or low happiness
    final lowMoralePlayers = playerMorales
        .where(
          (pm) =>
              pm.morale < 60 ||
              pm.playingTimeHappiness < 60 ||
              pm.contractHappiness < 60,
        )
        .toList();

    // Create alerts from low morale players
    final alerts = lowMoralePlayers.take(5).map((pm) {
      // Determine the primary issue
      String title;
      String body;
      Color borderColor;
      Color iconColor;
      Color iconBgLight;
      Color iconBgDark;
      IconData icon;
      IconData bgIcon;
      String actionLabel;

      if (pm.morale < 50) {
        title = 'Moral Baja';
        body = 'El jugador tiene una moral muy baja.';
        borderColor = _danger;
        iconColor = _danger;
        iconBgLight = const Color(0xFFFFE4E6);
        iconBgDark = const Color(0xFF450A0A).withValues(alpha: 0.3);
        icon = Icons.sentiment_dissatisfied_rounded;
        bgIcon = Icons.mood_bad_rounded;
        actionLabel = 'Conversar';
      } else if (pm.playingTimeHappiness < 60) {
        title = 'Demanda de Minutos';
        body = 'El jugador exige más tiempo de juego.';
        borderColor = _warning;
        iconColor = _warning;
        iconBgLight = const Color(0xFFFFFBEB);
        iconBgDark = const Color(0xFF422006).withValues(alpha: 0.3);
        icon = Icons.timer_rounded;
        bgIcon = Icons.schedule_rounded;
        actionLabel = 'Negociar';
      } else {
        title = 'Problemas Contractuales';
        body = 'El jugador no está satisfecho con su contrato.';
        borderColor = _primary;
        iconColor = _primary;
        iconBgLight = const Color(0xFFECFDF5);
        iconBgDark = const Color(0xFF022C22).withValues(alpha: 0.3);
        icon = Icons.description_rounded;
        bgIcon = Icons.attach_money_rounded;
        actionLabel = 'Ver Contrato';
      }

      return _Alert(
        icon: icon,
        iconBgLight: iconBgLight,
        iconBgDark: iconBgDark,
        iconColor: iconColor,
        borderColor: borderColor,
        title: title,
        body: body,
        time: 'Reciente',
        actionLabel: actionLabel,
        actionColor: borderColor,
        bgIcon: bgIcon,
      );
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Alertas de Vestuario',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.grey.shade200 : Colors.grey.shade700,
                ),
              ),
              if (alerts.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: const BoxDecoration(
                    color: _danger,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${alerts.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (alerts.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 48,
                      color: _success.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No hay alertas pendientes',
                      style: TextStyle(color: textPrimary),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          SizedBox(
            height: 200,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: alerts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) =>
                  _buildAlertCard(context, alerts[i], isDark, surface),
            ),
          ),
      ],
    );
  }

  Widget _buildAlertCard(
    BuildContext context,
    _Alert a,
    bool isDark,
    Color surface,
  ) {
    return Container(
      width: MediaQuery.of(context).size.width * 0.7,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: a.borderColor, width: 4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Background ghost icon
          Positioned(
            top: -4,
            right: -4,
            child: Icon(
              a.bgIcon,
              size: 64,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.04),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isDark ? a.iconBgDark : a.iconBgLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(a.icon, color: a.iconColor, size: 20),
                  ),
                  Text(
                    a.time,
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade400),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                a.title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? AppColors.textPrimary
                      : AppColors.textPrimaryLight,
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Text(
                  a.body,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Detalles del jugador próximamente'),
                        behavior: SnackBarBehavior.floating,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: a.actionColor,
                    side: BorderSide(
                      color: a.actionColor.withValues(alpha: 0.35),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    a.actionLabel,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Jerarquía del Equipo ─────────────────────────────────────────────────
  // FIX-AUDIT-BETA2a: reservado — se reconnectará cuando resuelva nombres
  // reales + capitán de la táctica activa.
  // ignore: unused_element
  Widget _buildJerarquiaSection(
    BuildContext context,
    bool isDark,
    Color surface,
    Color textPrimary,
    Color borderColor,
    List<db.PlayerMoraleData> playerMorales,
  ) {
    // Sort players by morale (highest first) and take top 3
    final topPlayers = playerMorales.toList()
      ..sort((a, b) => b.morale.compareTo(a.morale));
    final displayPlayers = topPlayers.take(3).toList();

    // Helper to get role info based on position in list
    Map<String, dynamic> getRoleInfo(int index, int morale) {
      if (index == 0) {
        return {
          'roleLabel': 'Líder del equipo',
          'roleColor': _primary,
          'roleTag': 'Influyente',
          'badgeColor': _warning,
          'badgeIcon': Icons.star_rounded,
        };
      } else if (index == 1) {
        return {
          'roleLabel': 'Capitán',
          'roleColor': Colors.grey.shade500,
          'roleTag': 'Veterano',
          'badgeColor': Colors.grey.shade500,
          'badgeIcon': Icons.copyright_rounded,
        };
      } else if (morale < 50) {
        return {
          'roleLabel': 'Problemático',
          'roleColor': _danger,
          'roleTag': 'Atención',
          'badgeColor': _danger,
          'badgeIcon': Icons.priority_high_rounded,
        };
      } else {
        return {
          'roleLabel': 'Miembro',
          'roleColor': _primary,
          'roleTag': 'Activo',
          'badgeColor': _primary,
          'badgeIcon': Icons.person_rounded,
        };
      }
    }

    // Helper to get mood info based on morale
    Map<String, dynamic> getMoodInfo(int morale, bool isDark) {
      if (morale >= 80) {
        return {
          'moodLabel': 'Feliz',
          'moodBgLight': const Color(0xFFDCFCE7),
          'moodBgDark': const Color(0xFF14532D).withValues(alpha: 0.4),
          'moodTextLight': const Color(0xFF15803D),
          'moodTextDark': const Color(0xFF4ADE80),
        };
      } else if (morale >= 60) {
        return {
          'moodLabel': 'Contento',
          'moodBgLight': const Color(0xFFDBEAFE),
          'moodBgDark': const Color(0xFF1E3A5F).withValues(alpha: 0.4),
          'moodTextLight': const Color(0xFF1D4ED8),
          'moodTextDark': const Color(0xFF60A5FA),
        };
      } else {
        return {
          'moodLabel': 'Molesto',
          'moodBgLight': const Color(0xFFFEE2E2),
          'moodBgDark': const Color(0xFF450A0A).withValues(alpha: 0.4),
          'moodTextLight': const Color(0xFFB91C1C),
          'moodTextDark': const Color(0xFFF87171),
        };
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Jerarquía del Equipo',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.grey.shade200 : Colors.grey.shade700,
              ),
            ),
            Text(
              'Ver Todo',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (displayPlayers.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor),
            ),
            child: Center(
              child: Text(
                'No hay jugadores disponibles',
                style: TextStyle(color: textPrimary),
              ),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: displayPlayers.asMap().entries.map((entry) {
                final index = entry.key;
                final player = entry.value;
                final roleInfo = getRoleInfo(index, player.morale);
                final moodInfo = getMoodInfo(player.morale, isDark);

                return _playerRow(
                  name: 'Jugador #${index + 1}',
                  roleLabel: roleInfo['roleLabel'],
                  roleColor: roleInfo['roleColor'],
                  roleTag: roleInfo['roleTag'],
                  badgeColor: roleInfo['badgeColor'],
                  badgeIcon: roleInfo['badgeIcon'],
                  badgeDark: false,
                  moodLabel: moodInfo['moodLabel'],
                  moodBgLight: moodInfo['moodBgLight'],
                  moodBgDark: moodInfo['moodBgDark'],
                  moodTextLight: moodInfo['moodTextLight'],
                  moodTextDark: moodInfo['moodTextDark'],
                  moral: player.morale,
                  isDark: isDark,
                  textPrimary: textPrimary,
                  borderColor: borderColor,
                  hasBorder: index < displayPlayers.length - 1,
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  Widget _playerRow({
    required String name,
    required String roleLabel,
    required Color roleColor,
    required String roleTag,
    required Color badgeColor,
    required IconData badgeIcon,
    required bool badgeDark,
    required String moodLabel,
    required Color moodBgLight,
    required Color moodBgDark,
    required Color moodTextLight,
    required Color moodTextDark,
    required int moral,
    required bool isDark,
    required Color textPrimary,
    required Color borderColor,
    required bool hasBorder,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: hasBorder
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: borderColor)),
            )
          : null,
      child: Row(
        children: [
          // Avatar
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark
                      ? const Color(0xFF4B5563)
                      : const Color(0xFFD1D5DB),
                ),
                child: ClipOval(
                  child: Icon(
                    Icons.person_rounded,
                    size: 30,
                    color: isDark ? Colors.grey.shade500 : Colors.grey.shade400,
                  ),
                ),
              ),
              Positioned(
                bottom: -2,
                right: -2,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark ? const Color(0xFF2D3748) : Colors.white,
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    badgeIcon,
                    size: 10,
                    color: badgeDark ? Colors.black : Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          // Name + role
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      roleLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: roleColor,
                      ),
                    ),
                    Container(
                      width: 3,
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: const BoxDecoration(
                        color: Colors.grey,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Text(
                      roleTag,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Mood + moral
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isDark ? moodBgDark : moodBgLight,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  moodLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isDark ? moodTextDark : moodTextLight,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Moral: $moral',
                style: TextStyle(fontSize: 10, color: Colors.grey.shade400),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Grupos Sociales ──────────────────────────────────────────────────────
  // FIX-AUDIT-BETA2a: reservado — grupos derivados de relaciones reales.
  // ignore: unused_element
  Widget _buildGruposSection(
    BuildContext context,
    bool isDark,
    Color surface,
    Color textPrimary,
    Color borderColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Grupos Sociales',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.grey.shade200 : Colors.grey.shade700,
          ),
        ),
        const SizedBox(height: 10),
        _groupCard(
          groupName: 'Grupo Principal',
          subtext: 'Alta influencia en el vestuario',
          memberCount: '+4',
          influence: 0.70,
          barColor: _primary,
          isDark: isDark,
          surface: surface,
          borderColor: borderColor,
        ),
        const SizedBox(height: 8),
        _groupCard(
          groupName: 'Los Nuevos',
          subtext: 'Problemas de adaptación',
          memberCount: '+2',
          influence: 0.25,
          barColor: _warning,
          isDark: isDark,
          surface: surface,
          borderColor: borderColor,
        ),
      ],
    );
  }

  Widget _groupCard({
    required String groupName,
    required String subtext,
    required String memberCount,
    required double influence,
    required Color barColor,
    required bool isDark,
    required Color surface,
    required Color borderColor,
  }) {
    final avatarBorderColor = isDark ? const Color(0xFF2D3748) : Colors.white;
    final overflowBg = isDark
        ? const Color(0xFF374151)
        : const Color(0xFFF3F4F6);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Stacked avatar circles
              SizedBox(
                width: 80,
                height: 32,
                child: Stack(
                  children: [
                    for (int i = 0; i < 3; i++)
                      Positioned(
                        left: i * 20.0,
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? const Color(0xFF4B5563)
                                : const Color(0xFFD1D5DB),
                            border: Border.all(
                              color: avatarBorderColor,
                              width: 2,
                            ),
                          ),
                          child: ClipOval(
                            child: Icon(
                              Icons.person_rounded,
                              size: 20,
                              color: isDark
                                  ? Colors.grey.shade500
                                  : Colors.grey.shade400,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: 60,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: overflowBg,
                          border: Border.all(
                            color: avatarBorderColor,
                            width: 2,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            memberCount,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      groupName,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? AppColors.textPrimary
                            : AppColors.textPrimaryLight,
                      ),
                    ),
                    Text(
                      subtext,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Influence bar
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: influence,
              minHeight: 6,
              backgroundColor: isDark
                  ? const Color(0xFF374151)
                  : const Color(0xFFE5E7EB),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Influencia',
                style: TextStyle(fontSize: 10, color: Colors.grey.shade400),
              ),
              Text(
                '${(influence * 100).round()}%',
                style: TextStyle(fontSize: 10, color: Colors.grey.shade400),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── FAB ─────────────────────────────────────────────────────────────────
  Widget _buildFab(BuildContext context, Color surface, Color textPrimary) {
    return ElevatedButton.icon(
      onPressed: () {
        showDialog(
          context: context,
          builder: (BuildContext dialogContext) {
            return AlertDialog(
              backgroundColor: surface,
              title: Row(
                children: [
                  const Icon(Icons.meeting_room_rounded, color: _primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Reunión de Equipo',
                      style: TextStyle(color: textPrimary, fontSize: 18),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '🎯 Próximamente',
                    style: TextStyle(
                      color: _primary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Las reuniones de equipo te permitirán:',
                    style: TextStyle(color: textPrimary, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  _buildFeatureItem(
                    '• Resolver conflictos entre jugadores',
                    textPrimary,
                  ),
                  _buildFeatureItem(
                    '• Motivar al equipo antes de partidos',
                    textPrimary,
                  ),
                  _buildFeatureItem(
                    '• Mejorar la armonía del vestuario',
                    textPrimary,
                  ),
                  _buildFeatureItem(
                    '• Establecer objetivos grupales',
                    textPrimary,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          color: _primary,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Esta función estará disponible en la próxima actualización',
                            style: TextStyle(color: textPrimary, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text(
                    'ENTENDIDO',
                    style: TextStyle(color: _primary),
                  ),
                ),
              ],
            );
          },
        );
      },
      icon: const Icon(Icons.meeting_room_rounded, size: 18),
      label: Text(
        'Reunión de Equipo',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        elevation: 6,
        shadowColor: _primary.withValues(alpha: 0.5),
      ),
    );
  }

  Widget _buildFeatureItem(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(text, style: TextStyle(color: color, fontSize: 13)),
    );
  }

  // ─── Bottom nav ───────────────────────────────────────────────────────────
  Widget _buildBottomNav(
    BuildContext context,
    bool isDark,
    Color surfaceDarker,
    Color borderColor,
  ) {
    return FmBottomNavBar(
      currentIndex: FmMainNav.home,
      onTabSelected: (i) => FmMainNav.onTabSelected(context, i),
      onCenterTap: () => FmMainNav.onCenterTap(context),
    );
  }

  void _showHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppColors.surface(context),
          title: Row(
            children: [
              Icon(Icons.help_outline_rounded, color: _primary),
              const SizedBox(width: 8),
              Text(
                'Ayuda - Dinámica',
                style: TextStyle(color: AppColors.textP(context)),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Armonía del Equipo',
                  style: TextStyle(
                    color: AppColors.textP(context),
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'La armonía afecta el rendimiento del equipo. Se basa en:\n'
                  '• Ambiente del vestuario\n'
                  '• Conexión con el entrenador\n'
                  '• Resultados recientes\n'
                  '• Cumplimiento de objetivos',
                  style: TextStyle(
                    color: AppColors.textS(context),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Grupos de Jugadores',
                  style: TextStyle(
                    color: AppColors.textP(context),
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Los jugadores forman grupos naturales basados en:\n'
                  '• Nacionalidad\n'
                  '• Edad\n'
                  '• Tiempo en el club\n'
                  '• Posición en el campo',
                  style: TextStyle(
                    color: AppColors.textS(context),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Consejos',
                  style: TextStyle(
                    color: AppColors.textP(context),
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '• Mantén a los jugadores clave contentos\n'
                  '• Rota el equipo para evitar fatiga\n'
                  '• Atiende las quejas rápidamente\n'
                  '• Celebra las victorias importantes',
                  style: TextStyle(
                    color: AppColors.textS(context),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('ENTENDIDO'),
            ),
          ],
        );
      },
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Internal Models
// ────────────────────────────────────────────────────────────────────────────

class _Alert {
  final IconData icon;
  final Color iconBgLight;
  final Color iconBgDark;
  final Color iconColor;
  final Color borderColor;
  final String title;
  final String body;
  final String time;
  final String actionLabel;
  final Color actionColor;
  final IconData bgIcon;

  const _Alert({
    required this.icon,
    required this.iconBgLight,
    required this.iconBgDark,
    required this.iconColor,
    required this.borderColor,
    required this.title,
    required this.body,
    required this.time,
    required this.actionLabel,
    required this.actionColor,
    required this.bgIcon,
  });
}
