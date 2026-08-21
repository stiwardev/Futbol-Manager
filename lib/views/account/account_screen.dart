import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_card.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../core/state/auth_session.dart';
import '../../core/state/auth_state_manager.dart';
import '../auth/auth_start_screen.dart';
import '../../main.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  void _openAuthStart() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthStartScreen()),
      (route) => false,
    );
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  String _sessionTitle(AuthSession? session) {
    if (session == null) return 'Sin sesión';
    if (session.isGuest) return 'Invitado';
    if (session.provider == AuthProviderType.google) return 'Google';
    return 'Email';
  }

  String _sessionSubtitle(AuthSession? session) {
    if (session == null) return 'Debes iniciar sesión o entrar como invitado.';
    if (session.isGuest) {
      return 'Estás jugando como invitado. Puedes vincular una cuenta luego.';
    }
    return session.email?.isNotEmpty == true
        ? session.email!
        : 'Sesión iniciada';
  }

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.background(context);
    final surf = AppColors.surface(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    // Acceder al AuthStateManager a través de AuthStateScope para cambios reactivos
    final authState = AuthStateScope.maybeOf(context);
    final session = authState?.session;
    final hasSession = authState?.hasSession ?? false;

    // Acceder a FutbolManagerApp para signOut() que también limpia el equipo
    final appState = FutbolManagerApp.maybeOf(context);

    final isConnected = hasSession && (session?.isGuest == false);
    final statusLabel = isConnected ? 'Conectado' : 'Modo local';
    final statusHint = isConnected
        ? 'Tu cuenta puede guardar backups en la nube.'
        : 'Juega local o entra con cuenta para backups.';

    final statusChipBg = isConnected
        ? AppColors.green.withValues(alpha: 0.14)
        : AppColors.purple.withValues(alpha: 0.14);
    final statusChipBorder = isConnected
        ? AppColors.green.withValues(alpha: 0.35)
        : AppColors.purple.withValues(alpha: 0.35);
    final statusChipText = isConnected ? AppColors.green : AppColors.purple;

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
                          'SESIÓN',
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
                                session?.isGuest == true
                                    ? Icons.person_outline_rounded
                                    : Icons.verified_user_rounded,
                                color: session?.isGuest == true
                                    ? textS
                                    : AppColors.primary,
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
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: appState == null
                                    ? null
                                    : () {
                                        if (hasSession) {
                                          appState.signOut();
                                        }
                                        _openAuthStart();
                                      },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: textP,
                                  side: BorderSide(color: border),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  backgroundColor: surf,
                                ),
                                child: Text(
                                  hasSession ? 'Cerrar sesión' : 'Ir a login',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: ElevatedButton(
                                onPressed: appState == null
                                    ? null
                                    : () {
                                        _toast(
                                          'Cambia de cuenta desde la pantalla inicial.',
                                        );
                                        appState.signOut();
                                        _openAuthStart();
                                      },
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
                                child: const Text(
                                  'Cambiar cuenta',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ],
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
                          'Esta pantalla gestiona tu sesión. Para iniciar sesión como Email/Google o entrar como invitado, usa la pantalla inicial (se abre al cerrar sesión o cambiar cuenta).',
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
