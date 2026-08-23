import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../core/ui/player_cartoon_avatar.dart';
import '../../core/utils/position_helper.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

class PlayerDetailScreen extends StatefulWidget {
  final String playerId;

  const PlayerDetailScreen({super.key, required this.playerId});

  @override
  State<PlayerDetailScreen> createState() => _PlayerDetailScreenState();
}

class _PlayerDetailScreenState extends State<PlayerDetailScreen> {
  // FUTURES-CACHE-FIX: antes era un StatelessWidget con DOS FutureBuilder
  // cuyos futures se creaban INLINE en build: cada rebuild (tabs, interacción
  // del padre, rotación) relanzaba getPlayer + getPlayerSkills y reponía el
  // spinner central. Se cachean una vez por pantalla.
  Future<db.Player?>? _playerFuture;
  Future<db.PlayerSkill?>? _skillsFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_playerFuture == null) {
      final dataManager = DataManagerProvider.of(context);
      _playerFuture = dataManager.playerRepository.getPlayer(widget.playerId);
      _skillsFuture = dataManager.playerSkillsRepository.getPlayerSkills(
        widget.playerId,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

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
              title: 'DETALLES DEL JUGADOR',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: FutureBuilder<db.Player?>(
                future: _playerFuture,
                builder: (context, playerSnapshot) {
                  if (playerSnapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Error al cargar jugador',
                          style: TextStyle(fontSize: 16, color: textS),
                        ),
                      ),
                    );
                  }

                  if (playerSnapshot.connectionState ==
                      ConnectionState.waiting) {
                    return Center(
                      child: CircularProgressIndicator(color: primary),
                    );
                  }

                  final player = playerSnapshot.data;
                  if (player == null) {
                    return Center(
                      child: Text(
                        'Jugador no encontrado',
                        style: TextStyle(fontSize: 16, color: textS),
                      ),
                    );
                  }

                  return FutureBuilder<db.PlayerSkill?>(
                    future: _skillsFuture,
                    builder: (context, skillsSnapshot) {
                      if (skillsSnapshot.hasError) {
                        debugPrint(
                          'Error loading skills: ${skillsSnapshot.error}',
                        );
                      }

                      final skills = skillsSnapshot.data;

                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildPlayerHeader(
                              player,
                              surf,
                              borderCol,
                              textP,
                              textS,
                              primary,
                            ),
                            const SizedBox(height: 16),
                            _buildStatsCard(
                              player,
                              surf,
                              borderCol,
                              textP,
                              textS,
                            ),
                            const SizedBox(height: 16),
                            _buildAttributesCard(
                              player,
                              surf,
                              borderCol,
                              textP,
                              textS,
                              primary,
                            ),
                            const SizedBox(height: 16),
                            if (skills != null)
                              _buildSkillsCard(
                                skills,
                                surf,
                                borderCol,
                                textP,
                                textS,
                                primary,
                              ),
                            const SizedBox(height: 16),
                            _buildContractCard(
                              player,
                              surf,
                              borderCol,
                              textP,
                              textS,
                              isDark,
                            ),
                            const SizedBox(height: 16),
                            _buildMarketCard(
                              player,
                              surf,
                              borderCol,
                              textP,
                              textS,
                              primary,
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerHeader(
    db.Player player,
    Color surf,
    Color borderCol,
    Color textP,
    Color textS,
    Color primary,
  ) {
    final isDark = surf.computeLuminance() < 0.1;
    final posColor = PositionHelper.getBestColor(
      player.position,
      player.positionDetail,
    );
    final posLabel = PositionHelper.getBestLabel(
      player.position,
      player.positionDetail,
    );

    return PlayerHeroBanner(
      playerName: player.name,
      nationality: player.nationality,
      position: player.position,
      rating: player.rating,
      positionColor: posColor,
      positionLabel: posLabel,
      age: player.age,
      potential: player.potential,
      isInjured: player.isInjured,
      textP: textP,
      textS: textS,
      primary: primary,
      isDark: isDark,
    );
  }

  Widget _buildStatsCard(
    db.Player player,
    Color surf,
    Color borderCol,
    Color textP,
    Color textS,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.bar_chart_rounded,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Text(
                'Estadísticas de Temporada',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: textP,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _statColumn(
                  'Partidos',
                  '${player.appearances}',
                  Icons.sports_soccer,
                  const Color(0xFF3B82F6),
                  textP,
                  textS,
                ),
              ),
              Expanded(
                child: _statColumn(
                  'Goles',
                  '${player.goals}',
                  Icons.sports_soccer_rounded,
                  const Color(0xFF10B981),
                  textP,
                  textS,
                ),
              ),
              Expanded(
                child: _statColumn(
                  'Asistencias',
                  '${player.assists}',
                  Icons.handshake_outlined,
                  AppColors.primary,
                  textP,
                  textS,
                ),
              ),
              Expanded(
                child: _statColumn(
                  'Forma',
                  player.currentForm.toStringAsFixed(1),
                  Icons.trending_up_rounded,
                  const Color(0xFFF59E0B),
                  textP,
                  textS,
                ),
              ),
            ],
          ),
          Divider(color: borderCol, height: 28),
          Row(
            children: [
              Expanded(
                child: _statColumnBar(
                  'Moral',
                  player.morale ?? 70,
                  const Color(0xFF8B5CF6),
                  textP,
                  textS,
                ),
              ),
              Expanded(
                child: _statColumnBar(
                  'Fitness',
                  player.fitnessLevel ?? 80,
                  const Color(0xFF10B981),
                  textP,
                  textS,
                ),
              ),
              Expanded(
                child: _statColumn(
                  'Años Club',
                  '${player.yearsAtClub ?? 0}',
                  Icons.home_work_outlined,
                  textS,
                  textP,
                  textS,
                ),
              ),
              Expanded(
                child: _statColumn(
                  'Potencial',
                  '${player.potential}',
                  Icons.auto_graph_rounded,
                  AppColors.primary,
                  textP,
                  textS,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statColumn(
    String label,
    String value,
    IconData icon,
    Color iconColor,
    Color textP,
    Color textS,
  ) {
    return Column(
      children: [
        Icon(icon, size: 16, color: iconColor),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: textP,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: 10, color: textS),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _statColumnBar(
    String label,
    int value,
    Color barColor,
    Color textP,
    Color textS,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Text(
            '$value%',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: textP,
            ),
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: value / 100,
              backgroundColor: barColor.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation(barColor),
              minHeight: 4,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(fontSize: 10, color: textS),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildAttributesCard(
    db.Player player,
    Color surf,
    Color borderCol,
    Color textP,
    Color textS,
    Color primary,
  ) {
    final speed = player.speed ?? 50;
    final technique = player.technique ?? 50;
    final physical = player.physical ?? 50;
    final age = player.age;

    // Trend label based on age
    final String trendLabel;
    final Color trendColor;
    final IconData trendIcon;
    if (age < 24) {
      trendLabel = 'En desarrollo';
      trendColor = const Color(0xFF10B981);
      trendIcon = Icons.trending_up_rounded;
    } else if (age < 30) {
      trendLabel = 'Peak';
      trendColor = primary;
      trendIcon = Icons.trending_flat_rounded;
    } else if (age < 33) {
      trendLabel = 'Maduro';
      trendColor = const Color(0xFFF59E0B);
      trendIcon = Icons.trending_flat_rounded;
    } else {
      trendLabel = 'Declive';
      trendColor = const Color(0xFFEF4444);
      trendIcon = Icons.trending_down_rounded;
    }

    return Container(
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.fitness_center_rounded,
                size: 16,
                color: Color(0xFF8B5CF6),
              ),
              const SizedBox(width: 8),
              Text(
                'Atributos de Desarrollo',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: textP,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: trendColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: trendColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(trendIcon, size: 12, color: trendColor),
                    const SizedBox(width: 4),
                    Text(
                      trendLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: trendColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Estos atributos mejoran con el entrenamiento semanal',
            style: TextStyle(fontSize: 11, color: textS),
          ),
          const SizedBox(height: 16),
          _attrBar(
            'Velocidad',
            speed,
            const Color(0xFFEF4444),
            Icons.speed_rounded,
            textP,
            textS,
          ),
          const SizedBox(height: 12),
          _attrBar(
            'Técnica',
            technique,
            const Color(0xFF3B82F6),
            Icons.sports_rounded,
            textP,
            textS,
          ),
          const SizedBox(height: 12),
          _attrBar(
            'Físico',
            physical,
            const Color(0xFF10B981),
            Icons.fitness_center_rounded,
            textP,
            textS,
          ),
          const SizedBox(height: 16),
          // Summary row
          Row(
            children: [
              _attrChip('Vel', speed, const Color(0xFFEF4444), textP),
              const SizedBox(width: 8),
              _attrChip('Téc', technique, const Color(0xFF3B82F6), textP),
              const SizedBox(width: 8),
              _attrChip('Fís', physical, const Color(0xFF10B981), textP),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Media', style: TextStyle(fontSize: 10, color: textS)),
                  Text(
                    '${((speed + technique + physical) / 3).round()}',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: textP,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _attrBar(
    String label,
    int value,
    Color color,
    IconData icon,
    Color textP,
    Color textS,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: textS,
              ),
            ),
            const Spacer(),
            Text(
              '$value',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _getAttrColor(value, color),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: value / 99,
            backgroundColor: color.withValues(alpha: 0.12),
            valueColor: AlwaysStoppedAnimation(_getAttrColor(value, color)),
            minHeight: 7,
          ),
        ),
      ],
    );
  }

  Widget _attrChip(String label, int value, Color color, Color textP) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 9, color: color.withValues(alpha: 0.8)),
          ),
        ],
      ),
    );
  }

  Color _getAttrColor(int value, Color fallback) {
    if (value >= 80) return const Color(0xFF10B981);
    if (value >= 65) return fallback;
    if (value >= 50) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }

  Widget _buildSkillsCard(
    db.PlayerSkill skills,
    Color surf,
    Color borderCol,
    Color textP,
    Color textS,
    Color primary,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Habilidades',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: textP,
            ),
          ),
          const SizedBox(height: 16),
          _skillBar('Ritmo', skills.pace, primary, textP, textS),
          _skillBar('Disparo', skills.shooting, primary, textP, textS),
          _skillBar('Pases', skills.passing, primary, textP, textS),
          _skillBar('Regate', skills.dribbling, primary, textP, textS),
          _skillBar('Defensa', skills.defending, primary, textP, textS),
          _skillBar('Físico', skills.physical, primary, textP, textS),
          const SizedBox(height: 12),
          Text(
            'Habilidades Específicas',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: textP,
            ),
          ),
          const SizedBox(height: 12),
          _skillBar(
            'Posicionamiento',
            skills.positioning,
            primary,
            textP,
            textS,
          ),
          _skillBar('Visión', skills.vision, primary, textP, textS),
          _skillBar('Definición', skills.finishing, primary, textP, textS),
          _skillBar('Control', skills.ballControl, primary, textP, textS),
          _skillBar('Aceleración', skills.acceleration, primary, textP, textS),
          _skillBar('Resistencia', skills.stamina, primary, textP, textS),
          _skillBar('Fuerza', skills.strength, primary, textP, textS),
        ],
      ),
    );
  }

  Widget _skillBar(
    String label,
    int value,
    Color primary,
    Color textP,
    Color textS,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: TextStyle(fontSize: 13, color: textS)),
              Text(
                '$value',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: textP,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value / 100,
              backgroundColor: textS.withValues(alpha: 0.2),
              valueColor: AlwaysStoppedAnimation(
                _getSkillColor(value, primary),
              ),
              minHeight: 6,
            ),
          ),
        ],
      ),
    );
  }

  Color _getSkillColor(int value, Color primary) {
    if (value >= 80) return AppColors.green;
    if (value >= 60) return primary;
    if (value >= 40) return AppColors.accent;
    return AppColors.red;
  }

  Widget _buildContractCard(
    db.Player player,
    Color surf,
    Color borderCol,
    Color textP,
    Color textS,
    bool isDark,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Contrato',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: textP,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _infoItem(
                  'Salario Semanal',
                  _formatNumber(player.salary),
                  textP,
                  textS,
                ),
              ),
              Expanded(
                child: _infoItem(
                  'Tiempo Restante',
                  '${player.contractYearsRemaining} años',
                  textP,
                  textS,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _infoItem(
                  'Vence',
                  _formatDate(player.contractEndDate ?? ''),
                  textP,
                  textS,
                ),
              ),
              Expanded(
                child: _infoItem(
                  'Cláusula',
                  player.releaseClause != null
                      ? '${(player.releaseClause! / 1000000).toStringAsFixed(1)}M'
                      : 'N/A',
                  textP,
                  textS,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMarketCard(
    db.Player player,
    Color surf,
    Color borderCol,
    Color textP,
    Color textS,
    Color primary,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Mercado',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: textP,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _infoItem(
                  'Valor de Mercado',
                  '${(player.marketValue / 1000000).toStringAsFixed(1)}M',
                  textP,
                  textS,
                ),
              ),
              Expanded(
                child: _infoItem(
                  'Estado',
                  _getTransferStatusLabel(player.transferStatus ?? ''),
                  textP,
                  textS,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoItem(String label, String value, Color textP, Color textS) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: textS)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: textP,
          ),
        ),
      ],
    );
  }

  String _formatNumber(int number) {
    if (number >= 1000000) {
      return '${(number / 1000000).toStringAsFixed(1)}M';
    } else if (number >= 1000) {
      return '${(number / 1000).toStringAsFixed(0)}K';
    }
    return number.toString();
  }

  String _formatDate(String isoDate) {
    try {
      final date = DateTime.parse(isoDate);
      return '${date.day}/${date.month}/${date.year}';
    } catch (e) {
      return isoDate;
    }
  }

  String _getTransferStatusLabel(String status) {
    switch (status) {
      case 'not_for_sale':
        return 'No en venta';
      case 'available':
        return 'Disponible';
      case 'listed':
        return 'En lista';
      default:
        return status;
    }
  }
}
