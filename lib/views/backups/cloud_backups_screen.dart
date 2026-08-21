import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_card.dart';
import '../../core/ui/fm_top_bar.dart';
import 'backup_slots_screen.dart';

class CloudBackupsScreen extends StatefulWidget {
  const CloudBackupsScreen({super.key});

  @override
  State<CloudBackupsScreen> createState() => _CloudBackupsScreenState();
}

class _CloudBackupsScreenState extends State<CloudBackupsScreen> {
  int _slot = 1;

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _pickSlot() async {
    final picked = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => BackupSlotsScreen(selectedSlot: _slot),
      ),
    );
    if (!mounted) return;
    if (picked == null) return;
    setState(() => _slot = picked);
  }

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.background(context);
    final surf = AppColors.surface(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            FmTopBar(
              title: 'BACKUPS',
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  FmCard(
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.primary.withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Icon(
                            Icons.cloud_rounded,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Backups en la nube',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: textP,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Requiere iniciar sesión para guardar tu partida.',
                                style: TextStyle(fontSize: 12, color: textS),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FmCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Slot seleccionado',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textS,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Slot $_slot',
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  color: textP,
                                  height: 1,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                // CLU-07-FIX: no inventar una fecha de backup
                                // (no existe ningún backup real; Firebase usa
                                // credenciales placeholder).
                                'Sin backups en la nube (Firebase no configurado)',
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
                          onPressed: _pickSlot,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: textP,
                            side: BorderSide(color: border),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            backgroundColor: surf,
                          ),
                          child: const Text(
                            'Cambiar',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _toast(
                            'Pendiente: restaurar backup del Slot $_slot.',
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: textP,
                            side: BorderSide(color: border),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            backgroundColor: surf,
                          ),
                          child: const Text(
                            'Restaurar',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: () => _toast(
                            'Pendiente: guardar backup del Slot $_slot.',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 3,
                            shadowColor:
                                AppColors.primary.withValues(alpha: 0.35),
                          ),
                          child: const Text(
                            'Guardar en la nube',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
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
    );
  }
}
