import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_card.dart';
import '../../core/ui/fm_top_bar.dart';

class BackupSlotsScreen extends StatelessWidget {
  const BackupSlotsScreen({super.key, this.selectedSlot = 1});

  /// 1-based slot index.
  final int selectedSlot;

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.background(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            FmTopBar(
              title: 'SLOTS DE BACKUP',
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  Text(
                    'Elige dónde guardar/recuperar tu partida',
                    style: TextStyle(fontSize: 12, color: textS),
                  ),
                  const SizedBox(height: 12),
                  ...List.generate(3, (i) {
                    final slot = i + 1;
                    final isSelected = slot == selectedSlot;
                    // CLU-07-FIX: no inventar una fecha de backup inexistente.
                    final lastLabel = isSelected
                        ? 'Sin backups en la nube'
                        : 'Sin backups';

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: FmCard(
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.surface2(context),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: Text(
                                  '$slot',
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                    color: textP,
                                    height: 1,
                                  ),
                                ),
                              ),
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
                                          'Slot $slot',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: textP,
                                          ),
                                        ),
                                      ),
                                      if (isSelected)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.primary.withValues(
                                              alpha: 0.14,
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: AppColors.primary
                                                  .withValues(alpha: 0.35),
                                            ),
                                          ),
                                          child: const Text(
                                            'Actual',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: AppColors.primary,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    lastLabel,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: textS,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            OutlinedButton(
                              onPressed: () => Navigator.pop(context, slot),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: textP,
                                side: BorderSide(color: AppColors.div(context)),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                backgroundColor: AppColors.surface(context),
                              ),
                              child: const Text(
                                'Elegir',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
