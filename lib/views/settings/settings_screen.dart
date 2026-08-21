import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../account/account_screen.dart';
import '../backups/cloud_backups_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.background(context);
    final surf = AppColors.surface(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);

    // FIX-AUDIT-BETA1: isDark ya no se consulta aquí (tema oscuro único).
    // appState tampoco es necesario mientras el toggle esté desactivado.

    return Material(
      color: bg,
      child: SafeArea(
        child: Column(
          children: [
            const FmTopBar(title: 'AJUSTES'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                children: [
                  // Cuenta
                  Material(
                    color: surf,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: border),
                    ),
                    child: ListTile(
                      leading: const Icon(
                        Icons.person_rounded,
                        color: AppColors.primary,
                      ),
                      title: Text(
                        'Cuenta',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: textP,
                        ),
                      ),
                      subtitle: Text(
                        'Inicio de sesión para backups',
                        style: TextStyle(color: AppColors.textS(context)),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textS(context),
                      ),
                      onTap: () => _open(context, const AccountScreen()),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Backups
                  Material(
                    color: surf,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: border),
                    ),
                    child: ListTile(
                      leading: const Icon(
                        Icons.cloud_rounded,
                        color: AppColors.primary,
                      ),
                      title: Text(
                        'Backups en la nube',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: textP,
                        ),
                      ),
                      subtitle: Text(
                        'Guardar / restaurar partida',
                        style: TextStyle(color: AppColors.textS(context)),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textS(context),
                      ),
                      onTap: () => _open(context, const CloudBackupsScreen()),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // FIX-AUDIT-BETA1: tema oscuro ÚNICO durante la beta. El
                  // toggle está desactivado porque decenas de vistas usan
                  // colores hardcodeados que solo cuadran en oscuro; mostrar
                  // el switch permitía un tema claro roto.
                  Material(
                    color: surf,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: border),
                    ),
                    child: ListTile(
                      enabled: false,
                      title: Text(
                        'Tema oscuro',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: textP,
                        ),
                      ),
                      subtitle: Text(
                        'Único tema disponible en la beta',
                        style: TextStyle(color: AppColors.textS(context)),
                      ),
                      trailing: Icon(
                        Icons.lock_rounded,
                        color: AppColors.textS(context),
                      ),
                      leading: const Icon(
                        Icons.dark_mode_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      // ✅ Bottom Nav Bar ahora es global en MainNavigationScreen
    );
  }
}
