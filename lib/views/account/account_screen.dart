import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_card.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../core/state/auth_session.dart';
import '../../core/state/auth_state_manager.dart';
import '../../main.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  // NEW-CAREER-GUARD-FIX: "Empezar nueva partida" es una acción destructiva
  // (borra TODA la partida). Antes corría sin guard: un segundo tap durante
  // el await podía lanzar un segundo borrado/navegación concurrente.
  bool _newCareerInProgress = false;

  /// OFFLINE-ONLY: confirmación antes de borrar la partida local completa.
  Future<void> _confirmNewCareer(
    BuildContext context,
    dynamic appState,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: AppColors.surface(d),
        title: const Text('¿Empezar nueva partida?'),
        content: const Text(
          'Se borrará TODA tu partida actual (equipo, jugadores, finanzas, '
          'clasificación y progreso). Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Borrar y empezar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    if (_newCareerInProgress) return;
    _newCareerInProgress = true;
    try {
      await appState.startNewCareer();
    } finally {
      _newCareerInProgress = false;
    }
  }

  String _sessionTitle(AuthSession? session) {
    if (session == null) return 'Sin sesión';
    return 'Modo local';
  }

  String _sessionSubtitle(AuthSession? session) {
    if (session == null) return 'Aún no has empezado a jugar.';
    return 'Tu progreso se guarda en este dispositivo.';
  }

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.background(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    // Acceder al AuthStateManager a través de AuthStateScope para cambios reactivos
    final authState = AuthStateScope.maybeOf(context);
    final session = authState?.session;
    final hasSession = authState?.hasSession ?? false;

    // Acceder a FutbolManagerApp para startNewCareer (borra datos locales)
    final appState = FutbolManagerApp.maybeOf(context);

    final statusLabel = 'Modo local';
    final statusHint = 'Tu progreso se guarda en este dispositivo.';

    final statusChipBg = AppColors.purple.withValues(alpha: 0.14);
    final statusChipBorder = AppColors.purple.withValues(alpha: 0.35);
    final statusChipText = AppColors.purple;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            FmTopBar(title: 'CUENTA', onBack: () => Navigator.pop(context)),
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
                            Icons.person_rounded,
                            color: AppColors.primary,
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
                                      'Estado',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: textS,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: statusChipBg,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: statusChipBorder,
                                      ),
                                    ),
                                    child: Text(
                                      statusLabel,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                        color: statusChipText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                statusHint,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textS,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  FmCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DATOS',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: textP,
                            letterSpacing: 0.8,
                            height: 1,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.surface2(context),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                hasSession
                                    ? Icons.person_outline_rounded
                                    : Icons.person_off_outlined,
                                color: hasSession ? textS : textS,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _sessionTitle(session),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: textP,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _sessionSubtitle(session),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: textS,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: appState == null
                                ? null
                                : () => _confirmNewCareer(context, appState),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 3,
                              shadowColor: AppColors.primary.withValues(
                                alpha: 0.35,
                              ),
                            ),
                            icon: const Icon(Icons.restart_alt_rounded),
                            label: const Text(
                              'Empezar nueva partida',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  FmCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'NOTA',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: textP,
                            letterSpacing: 0.8,
                            height: 1,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tu partida se guarda automáticamente en este dispositivo. "Empezar nueva partida" borra todo el progreso actual y te devuelve a la selección de equipo.',
                          style: TextStyle(
                            fontSize: 12,
                            color: textS,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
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
