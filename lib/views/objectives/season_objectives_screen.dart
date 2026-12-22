import 'package:flutter/material.dart';
import '../../core/constants/game_constants.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

class SeasonObjectivesScreen extends StatefulWidget {
  const SeasonObjectivesScreen({super.key});

  @override
  State<SeasonObjectivesScreen> createState() => _SeasonObjectivesScreenState();
}

class _SeasonObjectivesScreenState extends State<SeasonObjectivesScreen> {
  bool _isClaimingReward = false;

  Future<void> _claimReward(
    BuildContext context,
    db.Objective objective,
  ) async {
    if (_isClaimingReward) return;

    setState(() => _isClaimingReward = true);

    try {
      final dataManager = DataManagerProvider.of(context);
      final rewardAmount = await dataManager.objectivesRepository.claimReward(
        objective.id,
      );

      if (!context.mounted) return;

      // REWARD-UNITS-FIX: claimReward devuelve MILLONES enteros (garantía
      // documentada en objectives_repository: €800K → 1, €2.5M → 3). El
      // formato anterior trataba el valor como EUROS: +€15M mostraba
      // "+€15.0 añadidos".
      final formattedAmount = '€${rewardAmount}M';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '¡Recompensa reclamada! +$formattedAmount añadidos al presupuesto',
          ),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al reclamar: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isClaimingReward = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.background(context);
    final surf = AppColors.surface(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final primary = AppColors.primary;
    final dataManager = DataManagerProvider.of(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            FmTopBar(title: 'OBJETIVOS', onBack: () => Navigator.pop(context)),
            Expanded(
              child: StreamBuilder<db.GameState?>(
                stream: dataManager.gameStateRepository.watchGameState(),
                builder: (context, gsSnapshot) {
                  final gameState = gsSnapshot.data;

                  return StreamBuilder<List<db.Objective>>(
                    stream: dataManager.objectivesRepository.watchObjectives(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return Center(
                          child: CircularProgressIndicator(color: primary),
                        );
                      }

                      final objectives = snapshot.data ?? [];

                      if (objectives.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.track_changes_rounded,
                                size: 64,
                                color: textS.withValues(alpha: 0.5),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'No hay objetivos definidos',
                                style: TextStyle(fontSize: 16, color: textS),
                              ),
                            ],
                          ),
                        );
                      }

                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                        itemCount: objectives.length + 1, // +1 para el banner
                        itemBuilder: (context, index) {
                          // Primer item: Banner de temporada
                          if (index == 0 && gameState != null) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: primary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: primary.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.calendar_today,
                                          color: primary,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Temporada ${gameState.currentSeason}',
                                          style: TextStyle(
                                            color: primary,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Jornada ${gameState.currentGameweek}/${GameConstants.totalGameweeks}',
                                      style: TextStyle(
                                        color: textS,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Los objetivos se actualizan automáticamente después de cada jornada',
                                      style: TextStyle(
                                        color: textS,
                                        fontSize: 12,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }

                          // Ajustar índice para los objetivos
                          final objIndex = gameState != null
                              ? index - 1
                              : index;
                          if (objIndex < 0 || objIndex >= objectives.length) {
                            return const SizedBox.shrink();
                          }

                          final objective = objectives[objIndex];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _objectiveCard(
                              objective: objective,
                              surf: surf,
                              border: border,
                              titleColor: textP,
                              subColor: textS,
                              onClaimReward: () =>
                                  _claimReward(context, objective),
                            ),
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

  Widget _objectiveCard({
    required db.Objective objective,
    required Color surf,
    required Color border,
    required Color titleColor,
    required Color subColor,
    required VoidCallback onClaimReward,
  }) {
    // Map objective type to icon and color
    IconData icon;
    Color accent;

    switch (objective.objectiveType) {
      case 'league_position':
        icon = Icons.emoji_events_rounded;
        accent = const Color(0xFFFFA726); // Orange
        break;
      case 'points':
        icon = Icons.stars_rounded;
        accent = const Color(0xFF42A5F5); // Blue
        break;
      case 'youth_development':
        icon = Icons.school_rounded;
        accent = const Color(0xFF66BB6A); // Green
        break;
      case 'youth_minutes':
        icon = Icons.timer_rounded;
        accent = const Color(0xFF26A69A); // Teal
        break;
      case 'financial':
        icon = Icons.account_balance_wallet_rounded;
        accent = const Color(0xFFFFCA28); // Amber
        break;
      case 'player_development':
        icon = Icons.trending_up_rounded;
        accent = const Color(0xFFAB47BC); // Purple
        break;
      default:
        icon = Icons.track_changes_rounded;
        accent = AppColors.primary;
    }

    final currentVal = objective.currentValue ?? 0;
    // OBJ-FIX: guard targetVal <= 0 → división por cero (NaN) y barra rota.
    final targetVal = (objective.targetValue ?? 1) > 0
        ? objective.targetValue!
        : 1;
    final progressPct = (currentVal / targetVal).clamp(0.0, 1.0).toDouble();
    final isCompleted = objective.status == 'completed';
    final isFailed = objective.status == 'failed';

    return Container(
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isCompleted
              ? const Color(0xFF66BB6A)
              : isFailed
              ? Colors.red.withValues(alpha: 0.3)
              : border,
          width: isCompleted ? 2 : 1,
        ),
        boxShadow: isCompleted
            ? [
                BoxShadow(
                  color: const Color(0xFF66BB6A).withValues(alpha: 0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: accent, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            objective.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: titleColor,
                              decoration: isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                        if (isCompleted)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF66BB6A),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle,
                                  size: 12,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'COMPLETADO',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      objective.description ?? '',
                      style: TextStyle(fontSize: 12, color: subColor),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Progress bar
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Progreso',
                          style: TextStyle(
                            fontSize: 11,
                            color: subColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '$currentVal / $targetVal',
                          style: TextStyle(
                            fontSize: 11,
                            color: titleColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progressPct,
                        minHeight: 8,
                        backgroundColor: accent.withValues(alpha: 0.12),
                        valueColor: AlwaysStoppedAnimation<Color>(accent),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Reward
          if (objective.reward != null && objective.reward!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFCA28).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFFFCA28).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.card_giftcard,
                    size: 18,
                    color: Color(0xFFFFCA28),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Recompensa: ',
                    style: TextStyle(
                      fontSize: 11,
                      color: subColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    objective.reward!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFFFCA28),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            // Claim reward button
            if (isCompleted && !objective.rewardClaimed) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: onClaimReward,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF66BB6A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    elevation: 2,
                  ),
                  icon: const Icon(Icons.emoji_events, size: 20),
                  label: const Text(
                    'RECLAMAR RECOMPENSA',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ],
            // Already claimed message
            if (isCompleted && objective.rewardClaimed) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.green.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.check_circle,
                      size: 18,
                      color: Colors.green,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Recompensa reclamada',
                      style: TextStyle(
                        fontSize: 12,
                        color: titleColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
