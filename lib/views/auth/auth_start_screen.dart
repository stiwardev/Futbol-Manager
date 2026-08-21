import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_card.dart';
import '../../main.dart';
import '../team_selection/team_selection.dart';

class AuthStartScreen extends StatefulWidget {
  const AuthStartScreen({super.key});

  @override
  State<AuthStartScreen> createState() => _AuthStartScreenState();
}

class _AuthStartScreenState extends State<AuthStartScreen> {
  static const String _bannerAsset = 'assets/images/auth_banner.png';

  @override
  void dispose() {
    super.dispose();
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Widget _controlWidth(Widget child) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: SizedBox(width: double.infinity, child: child),
    );
  }

  Widget _background(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Stack(
      children: [
        Positioned.fill(
          child: Image.asset(
            _bannerAsset,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            errorBuilder: (context, error, stackTrace) {
              return Container(
                color: AppColors.background(context),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.sports_soccer_rounded,
                  size: 54,
                  color: AppColors.primary,
                ),
              );
            },
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: isDark ? 0.56 : 0.50),
                  Colors.black.withValues(alpha: isDark ? 0.88 : 0.82),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context) {
    return const SizedBox.shrink();
  }

  Widget _heroSection(BuildContext context) {
    return Column(
      children: [
        // Slogan principal
        Text(
          '¿TIENES LO QUE SE NECESITA?',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            letterSpacing: 1.5,
            height: 1.1,
            shadows: [
              Shadow(
                color: AppColors.primary.withValues(alpha: 0.5),
                blurRadius: 12,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Domina la táctica. Construye tu legado.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            color: Colors.white.withValues(alpha: 0.85),
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 20),

        // Badges de características
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            _featureBadge(
              icon: Icons.dashboard_customize_rounded,
              label: 'Tácticas',
            ),
            _featureBadge(icon: Icons.groups_rounded, label: 'Plantilla'),
            _featureBadge(icon: Icons.storefront_rounded, label: 'Mercado'),
            _featureBadge(
              icon: Icons.play_circle_outline_rounded,
              label: 'Simulación',
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Divider decorativo
        Container(
          width: 60,
          height: 3,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                Colors.transparent,
                AppColors.primary,
                Colors.transparent,
              ],
            ),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }

  Widget _featureBadge({required IconData icon, required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.3),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.15),
            blurRadius: 8,
            spreadRadius: 0,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.primary),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.90),
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _content({
    required BuildContext context,
    required Color surf,
    required Color surf2,
    required Color border,
    required Color textP,
    required Color textS,
  }) {
    return FmCard(
      withBorder: false,
      color: Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            'ENTRAR',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: textP,
              letterSpacing: 0.8,
              height: 1,
            ),
          ),
          const SizedBox(height: 10),
          _controlWidth(
            ElevatedButton.icon(
              onPressed: () async {
                final app = FutbolManagerApp.of(context);
                await app.continueAsGuest();
                if (!context.mounted) return;
                // C1-FIX: si ya existe una partida guardada, reanudarla
                // directamente; si no, ir a la selección de equipo.
                if (app.hasTeamSelected) {
                  Navigator.of(context).popUntil((route) => route.isFirst);
                } else {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const CountryTeamSelectionScreen(),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
                side: BorderSide.none,
              ),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text(
                'Continuar como invitado',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _controlWidth(
            OutlinedButton.icon(
              onPressed: () {
                // GEN-12-FIX: sin integración real de Google, NO se crea una
                // sesión local falsa (antes signInWithGoogle() creaba un
                // AuthSession.google sin autenticar → parecía logueado sin
                // serlo). Solo se avisa del pendiente.
                _toast(
                  'Pendiente: integrar Google Sign-In. Usa "Continuar como invitado".',
                );
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: textP,
                side: BorderSide.none,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                backgroundColor: Colors.transparent,
              ),
              icon: Icon(Icons.login_rounded, color: textS),
              label: const Text(
                'Continuar con Google',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Text(
              'Tip: como invitado puedes empezar y luego cambiar de cuenta en Ajustes > Cuenta.',
              style: TextStyle(fontSize: 12, color: textS),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.background(context);
    final surf = AppColors.surface(context);
    final surf2 = AppColors.surface2(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    return Scaffold(
      backgroundColor: bg,
      body: Stack(
        children: [
          _background(context),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxWidth = constraints.maxWidth >= 520
                    ? 520.0
                    : double.infinity;

                const padding = EdgeInsets.fromLTRB(16, 14, 16, 12);

                final viewportMinHeight =
                    (constraints.maxHeight - padding.vertical)
                        .clamp(0.0, double.infinity)
                        .toDouble();
                final contentBottomPad =
                    (constraints.maxHeight * 0.06).clamp(16.0, 48.0).toDouble();

                return Padding(
                  padding: padding,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxWidth),
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: viewportMinHeight,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _header(context),
                                  const SizedBox(height: 28),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    child: _heroSection(context),
                                  ),
                                  const SizedBox(height: 24),
                                ],
                              ),
                              Padding(
                                padding: EdgeInsets.only(
                                  bottom: contentBottomPad,
                                ),
                                child: _content(
                                  context: context,
                                  surf: surf,
                                  surf2: surf2,
                                  border: border,
                                  textP: textP,
                                  textS: textS,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
