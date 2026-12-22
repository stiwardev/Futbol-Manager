import 'package:flutter/material.dart';

import '../../core/navigation/fm_main_nav.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_bottom_nav_bar.dart';
import '../../core/state/game_state.dart';
import '../../core/logging/app_logger.dart';
import '../../core/utils/facility_limits.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

class InfrastructureScreen extends StatefulWidget {
  const InfrastructureScreen({super.key});

  @override
  State<InfrastructureScreen> createState() => _InfrastructureScreenState();
}

class _InfrastructureScreenState extends State<InfrastructureScreen> {
  static const Color _primary = AppColors.primary;
  static const Color _accent = AppColors.secondary;

  // F3-03-FIX: guard anti doble-tap de construir/mejorar (antes, dos toques
  // en CONFIRMAR pagaban UNA vez y subían DOS niveles).
  bool _isBuilding = false;

  // ── Default facilities seeded on first visit ──────────────────────────────

  static const List<Map<String, dynamic>> _kDefaultFacilities = [
    {
      'facilityType': 'training',
      'name': 'Centro de Entrenamiento',
      'nextLevelBenefit': '+5% desarrollo de jugadores',
      'upgradeCostMillions': 10,
    },
    {
      'facilityType': 'medical',
      'name': 'Centro Médico',
      'nextLevelBenefit': '-20% tiempo de recuperación de lesiones',
      'upgradeCostMillions': 8,
    },
    {
      // CLU-04-FIX: unificado a 'youth_academy' (antes 'academy') — Cantera y
      // YouthAcademyManager buscan 'youth_academy', así que la mejora de la
      // academia en Infraestructura NO afectaba a la cantera (dos filas
      // independientes).
      'facilityType': 'youth_academy',
      'name': 'Academia Juvenil',
      'nextLevelBenefit': 'Mejora calidad de prospectos',
      // BUG24-FIX: coste inicial alineado con la tabla compartida
      // FacilityLimits.academyUpgradeCosts (subir del nivel 1 cuesta 8M).
      'upgradeCostMillions': 8,
    },
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _seedIfEmpty());
  }

  /// Crea las instalaciones básicas si todavía no existen.
  /// Esto permite acceder a Infraestructura sin haber visitado
  /// la pantalla de Club primero.
  Future<void> _seedIfEmpty() async {
    if (!mounted) return;
    final repo = DataManagerProvider.of(context).facilitiesRepository;
    try {
      // CLU-05-FIX: antes, si existía CUALQUIER instalación no-estadio
      // (p. ej. solo la academia creada por Cantera), el seed abortaba y
      // training/medical NUNCA se creaban (pantalla de infraestructura
      // incompleta según el orden de navegación). Ahora se crean los que
      // falten, tipo por tipo.
      for (final cfg in _kDefaultFacilities) {
        final alreadyExists = await repo.getFacilityByType(
          cfg['facilityType'] as String,
        );
        if (alreadyExists != null) continue;
        await repo.createFacility(
          facilityType: cfg['facilityType'] as String,
          name: cfg['name'] as String,
          level: 1,
          nextLevelBenefit: cfg['nextLevelBenefit'] as String,
          upgradeCostMillions: cfg['upgradeCostMillions'] as int,
          status: 'ready',
          sync: false,
        );
      }
    } catch (e) {
      // No interrumpir la pantalla si falla el seed
      AppLogger.warning(
        'infrastructure: seed de instalaciones falló (pantalla continúa): $e',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.backgroundDark : AppColors.backgroundLight;
    final card = isDark ? AppColors.cardDark : AppColors.cardLight;
    final surface = AppColors.surface2(context);
    final textPrimary = isDark
        ? AppColors.textPrimary
        : AppColors.textPrimaryLight;
    final border = AppColors.div(context);
    final dataManager = DataManagerProvider.of(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: StreamBuilder<List<db.Facility>>(
          stream: dataManager.facilitiesRepository.watchFacilities(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Center(child: CircularProgressIndicator(color: _primary));
            }

            final allFacilities = snapshot.data ?? [];
            // Filter out stadium sections — those are managed in the Estadio screen
            final facilities = allFacilities
                .where((f) => !f.facilityType.startsWith('stadium_'))
                .toList();

            if (facilities.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.business_rounded,
                      size: 64,
                      color: textPrimary.withValues(alpha: 0.3),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No hay instalaciones configuradas',
                      style: TextStyle(fontSize: 16, color: textPrimary),
                    ),
                  ],
                ),
              );
            }

            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _buildHeader(
                    context,
                    isDark,
                    bg,
                    border,
                    textPrimary,
                    facilities,
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: _buildSummaryCard(
                      isDark,
                      card,
                      surface,
                      border,
                      textPrimary,
                      facilities,
                    ),
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate((context, i) {
                    final facility = facilities[i];
                    final facilityData = _mapFacilityToUI(facility, isDark);

                    return Padding(
                      padding: EdgeInsets.fromLTRB(16, i == 0 ? 16 : 12, 16, 0),
                      child: _buildFacilityCard(
                        context,
                        facilityData,
                        isDark,
                        card,
                        surface,
                        border,
                        textPrimary,
                      ),
                    );
                  }, childCount: facilities.length),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: _buildBottomNav(context),
    );
  }

  _Facility _mapFacilityToUI(db.Facility facility, bool isDark) {
    // Map facility type to UI configuration
    Color accentColor;
    IconData iconData;
    Color iconBgLight;
    Color iconBgDark;

    switch (facility.facilityType) {
      case 'stadium':
        accentColor = _primary;
        iconData = Icons.stadium_rounded;
        iconBgLight = const Color(0xFFEFF6FF);
        iconBgDark = const Color(0xFF1E3A5F).withValues(alpha: 0.3);
        break;
      case 'training':
        accentColor = AppColors.green;
        iconData = Icons.fitness_center_rounded;
        iconBgLight = const Color(0xFFF0FDF4);
        iconBgDark = const Color(0xFF14532D).withValues(alpha: 0.2);
        break;
      case 'medical':
        accentColor = AppColors.red;
        iconData = Icons.medical_services_rounded;
        iconBgLight = const Color(0xFFFFF1F2);
        iconBgDark = const Color(0xFF450A0A).withValues(alpha: 0.2);
        break;
      // CLU-04-FIX: case unificado con el facilityType real ('youth_academy').
      case 'youth_academy':
        accentColor = AppColors.accent;
        iconData = Icons.school_rounded;
        iconBgLight = const Color(0xFFFFFBEB);
        iconBgDark = const Color(0xFF422006).withValues(alpha: 0.2);
        break;
      default:
        accentColor = _primary;
        iconData = Icons.business_rounded;
        iconBgLight = const Color(0xFFEFF6FF);
        iconBgDark = const Color(0xFF1E3A5F).withValues(alpha: 0.3);
    }

    // Map status to action
    _FacilityAction action;
    String actionLabel;

    switch (facility.status) {
      case 'ready':
        action = _FacilityAction.upgrade;
        actionLabel = 'Mejorar';
        break;
      case 'upgrading':
        action = _FacilityAction.inProgress;
        actionLabel = 'En Progreso';
        break;
      case 'locked':
        action = _FacilityAction.build;
        actionLabel = 'Construir';
        break;
      default:
        action = _FacilityAction.upgrade;
        actionLabel = 'Mejorar';
    }

    final subtitle = facility.capacity != null
        ? 'Capacidad: ${facility.capacity}'
        : (facility.efficiency != null
              ? 'Rendimiento: ${facility.efficiency!.toStringAsFixed(0)}%'
              : 'Estado óptimo');

    final timeLabel = (facility.upgradeTimeRemaining ?? 0) > 0
        ? '${facility.upgradeTimeRemaining} semanas restantes'
        : 'Listo para mejorar';

    return _Facility(
      accentColor: accentColor,
      iconData: iconData,
      iconBgLight: iconBgLight,
      iconBgDark: iconBgDark,
      iconColor: accentColor,
      name: facility.name,
      subtitle: subtitle,
      level: facility.level.toString().padLeft(2, '0'),
      progressLabel: facility.progressLabel ?? 'Estado',
      progressPct: (facility.progressPct ?? 0).toDouble(),
      progressColor: accentColor,
      progressTextColor: accentColor,
      progressInactive: facility.status == 'locked',
      timeLabel: timeLabel,
      // STATUS-FIX: el seed escribe 'operational' (club_screen), 'ready'
      // (infrastructure) y completeUpgrade deja 'operational': son el MISMO
      // estado semántico (instalación operativa y mejorable). Antes solo
      // 'ready' mostraba COSTO → instalaciones idénticas renderizaban
      // distinto según quién las hubiera creado.
      footerTopLabel: facility.status == 'upgrading' ? 'BENEFICIO' : 'COSTO',
      footerValue: facility.status == 'upgrading'
          ? (facility.nextLevelBenefit ?? '')
          : '€${facility.upgradeCostMillions ?? 0}M',
      footerValueColor: null,
      action: action,
      actionLabel: actionLabel,
      coinCost: null,
    );
  }

  // ─── Header ───────────────────────────────────────────────────────────────
  Widget _buildHeader(
    BuildContext context,
    bool isDark,
    Color bg,
    Color border,
    Color textPrimary,
    // CLU-11-FIX: nivel medio real de las instalaciones (antes 'NIVEL 4' fijo).
    List<db.Facility> facilities,
  ) {
    final game = GameStateScope.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF111827).withValues(alpha: 0.9)
            : bg.withValues(alpha: 0.9),
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: textPrimary),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Text(
              'INFRAESTRUCTURA',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: textPrimary,
                letterSpacing: 1.2,
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Fondos',
                style: TextStyle(
                  fontSize: 10,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade500,
                ),
              ),
              Text(
                game.fundsCurrencyLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _primary,
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
          IconButton(
            icon: Icon(Icons.menu_rounded, color: textPrimary),
            onPressed: () => _showInfrastructureMenu(context),
          ),
        ],
      ),
    );
  }

  // ─── Summary card ─────────────────────────────────────────────────────────
  Widget _buildSummaryCard(
    bool isDark,
    Color card,
    Color surface,
    Color border,
    Color textPrimary,
    // CLU-11-FIX: recibe la lista para calcular satisfacción real.
    List<db.Facility> facilities,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.07),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Resumen del Club',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF14532D).withValues(alpha: 0.3)
                      : const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  // CLU-11-FIX: nivel medio real (antes literal fijo).
                  facilities.isEmpty
                      ? 'NIVEL 1'
                      : 'NIVEL ${(facilities.fold<int>(0, (s, f) => s + f.level) / facilities.length).round()}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: isDark
                        ? const Color(0xFF4ADE80)
                        : const Color(0xFF15803D),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _summaryCell(
                  '${facilities.length}',
                  'Instalaciones',
                  _primary,
                  surface,
                  border,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _summaryCell(
                  // CLU-11-FIX: satisfacción = progreso medio real (antes '85%' fijo).
                  facilities.isEmpty
                      ? '0%'
                      : '${(facilities.fold<int>(0, (s, f) => s + (f.progressPct ?? 0)) / facilities.length).round()}%',
                  'Satisfacción',
                  _accent,
                  surface,
                  border,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryCell(
    String value,
    String label,
    Color valueColor,
    Color bg,
    Color border,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey.shade500,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Facility card ────────────────────────────────────────────────────────
  Widget _buildFacilityCard(
    BuildContext context,
    _Facility f,
    bool isDark,
    Color card,
    Color surface,
    Color border,
    Color textPrimary,
  ) {
    final subColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;
    final divColor = isDark ? const Color(0xFF374151) : const Color(0xFFF3F4F6);

    return Container(
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.07),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left accent bar
              Container(width: 4, color: f.accentColor),
              // Content
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Icon + name + level
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isDark ? f.iconBgDark : f.iconBgLight,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              f.iconData,
                              color: f.iconColor,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  f.name,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: textPrimary,
                                    height: 1.1,
                                  ),
                                ),
                                Text(
                                  f.subtitle,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: subColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'NIVEL',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.grey.shade500,
                                  letterSpacing: 1.0,
                                ),
                              ),
                              Text(
                                f.level,
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      // Progress
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            f.progressLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? Colors.grey.shade300
                                  : Colors.grey.shade600,
                            ),
                          ),
                          Text(
                            f.progressInactive
                                ? 'Inactivo'
                                : '${(f.progressPct * 100).round()}%',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: f.progressInactive
                                  ? Colors.grey.shade400
                                  : f.progressTextColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: f.progressPct,
                          minHeight: 8,
                          backgroundColor: isDark
                              ? const Color(0xFF374151)
                              : const Color(0xFFE5E7EB),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            f.progressInactive
                                ? (isDark
                                      ? const Color(0xFF6B7280)
                                      : const Color(0xFF9CA3AF))
                                : f.progressColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        f.timeLabel,
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey.shade500,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Divider(color: divColor, height: 1),
                      const SizedBox(height: 12),
                      // Footer
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                f.footerTopLabel,
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.grey.shade400,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  if (f.coinCost == true)
                                    const Padding(
                                      padding: EdgeInsets.only(right: 2),
                                      child: Icon(
                                        Icons.monetization_on_rounded,
                                        size: 14,
                                        color: Color(0xFFCA8A04),
                                      ),
                                    ),
                                  Text(
                                    f.footerValue,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: f.footerValueColor ?? textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          _buildActionButton(
                            context,
                            f,
                            f.action,
                            f.actionLabel,
                            isDark,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton(
    BuildContext context,
    _Facility facility,
    _FacilityAction action,
    String label,
    bool isDark,
  ) {
    switch (action) {
      case _FacilityAction.upgrade:
      case _FacilityAction.build:
        return ElevatedButton.icon(
          onPressed: () => _handleBuildOrUpgrade(context, facility, action),
          icon: Icon(
            action == _FacilityAction.build
                ? Icons.build_rounded
                : Icons.arrow_upward_rounded,
            size: 16,
          ),
          label: Text(
            label,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: _primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            elevation: 4,
            shadowColor: _primary.withValues(alpha: 0.35),
          ),
        );

      case _FacilityAction.inProgress:
        return ElevatedButton.icon(
          onPressed: null,
          icon: const Icon(Icons.lock_rounded, size: 16),
          label: Text(
            label,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: isDark
                ? const Color(0xFF374151)
                : const Color(0xFFE5E7EB),
            foregroundColor: isDark
                ? const Color(0xFF6B7280)
                : const Color(0xFF9CA3AF),
            disabledBackgroundColor: isDark
                ? const Color(0xFF374151)
                : const Color(0xFFE5E7EB),
            disabledForegroundColor: isDark
                ? const Color(0xFF6B7280)
                : const Color(0xFF9CA3AF),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            elevation: 0,
          ),
        );

      case _FacilityAction.accelerate:
        return ElevatedButton.icon(
          onPressed: () => _handleAccelerate(context, facility),
          icon: const Icon(Icons.flash_on_rounded, size: 16),
          label: Text(
            label,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFEAB308),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            elevation: 4,
            shadowColor: const Color(0xFFEAB308).withValues(alpha: 0.35),
          ),
        );
    }
  }

  // ─── Bottom nav ───────────────────────────────────────────────────────────
  Widget _buildBottomNav(BuildContext context) {
    return FmBottomNavBar(
      currentIndex: FmMainNav.home,
      onTabSelected: (i) => FmMainNav.onTabSelected(context, i),
      onCenterTap: () => FmMainNav.onCenterTap(context),
    );
  }

  // ─── Action Handlers ──────────────────────────────────────────────────────

  void _showInfrastructureMenu(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppColors.surface(context),
          title: Text(
            'Opciones de infraestructura',
            style: TextStyle(color: AppColors.textP(context)),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.info_outline, color: AppColors.primary),
                title: Text(
                  'Ver información',
                  style: TextStyle(color: AppColors.textP(context)),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _showInfoDialog(context);
                },
              ),
              ListTile(
                leading: Icon(Icons.history, color: AppColors.secondary),
                title: Text(
                  'Historial de mejoras',
                  style: TextStyle(color: AppColors.textP(context)),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _showMessage(
                    context,
                    'Próximamente',
                    'El historial de mejoras estará disponible en una futura actualización.',
                  );
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('CERRAR'),
            ),
          ],
        );
      },
    );
  }

  void _showInfoDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppColors.surface(context),
          title: Row(
            children: [
              Icon(Icons.info_outline, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                'Infraestructura',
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
                  'Las instalaciones mejoran tu club en diferentes aspectos:\n\n'
                  '🏟️ Estadio: Aumenta los ingresos por partido\n'
                  '💪 Centro de entrenamiento: Mejora más rápido a los jugadores\n'
                  '🏥 Centro médico: Reduce lesiones y acelera recuperación\n'
                  '👥 Cantera: Mejora la calidad de jóvenes talentos\n'
                  '🔬 Centro de exploración: Encuentra mejores jugadores\n\n'
                  'Cada mejora requiere tiempo y fondos. Puedes acelerar con monedas premium.',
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

  Future<void> _handleBuildOrUpgrade(
    BuildContext context,
    _Facility facility,
    _FacilityAction action,
  ) async {
    final actionText = action == _FacilityAction.build
        ? 'Construir'
        : 'Mejorar';
    final costText = facility.footerValue;

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppColors.surface(context),
          title: Text(
            '$actionText ${facility.name}',
            style: TextStyle(color: AppColors.textP(context)),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '¿Deseas $actionText esta instalación?',
                style: TextStyle(color: AppColors.textP(context)),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    Icons.monetization_on_rounded,
                    color: _primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Costo: $costText',
                    style: TextStyle(
                      color: AppColors.textP(context),
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.access_time_rounded,
                    color: AppColors.secondary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Tiempo: ${facility.timeLabel}',
                    style: TextStyle(color: AppColors.textS(context)),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('CANCELAR'),
            ),
            ElevatedButton(
              onPressed: () {
                // F3-03-FIX: guard anti doble-tap (un solo pop + una sola
                // ejecución; el flag se libera al terminar).
                if (_isBuilding) return;
                _isBuilding = true;
                Navigator.pop(context);
                // FIX-AUDIT-A1(infra): usar el contexto de la PANTALLA
                // (State.context) y NO el del diálogo. Antes se pasaba el
                // contexto del builder, que quedaba desmontado tras el pop:
                // DataManagerProvider.of() y _showMessage lanzaban
                // "deactivated widget's ancestor" → ni éxito ni errores se
                // mostraban (y el gasto sí ocurría).
                final dataManager = DataManagerProvider.of(this.context);
                _executeBuildOrUpgrade(
                  dataManager,
                  (title, message) {
                    if (!mounted) return;
                    _showMessage(this.context, title, message);
                  },
                  facility,
                  action,
                ).whenComplete(() => _isBuilding = false);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
              ),
              child: Text(actionText.toUpperCase()),
            ),
          ],
        );
      },
    );
  }

  Future<void> _executeBuildOrUpgrade(
    DataManager dataManager,
    void Function(String title, String message) showMessage,
    _Facility facility,
    _FacilityAction action,
  ) async {
    final gameState = await dataManager.gameStateRepository.getGameState();

    if (gameState == null) {
      showMessage('Error', 'No se pudo obtener el estado del juego.');
      return;
    }

    // CLU-01-FIX (defensa): solo se descuenta coste cuando la instalación
    // está 'ready' (footerValue = 'COSTO'). Una instalación 'locked' muestra
    // el BENEFICIO como footerValue y "Construir": parsear el beneficio como
    // coste cobraría de más (y antes, con el parse roto, salía gratis).
    if (facility.footerTopLabel != 'COSTO') {
      showMessage(
        'No disponible',
        'Esta instalación aún no está lista para construirse o mejorarse.',
      );
      return;
    }

    // N1-FIX: resolver la fila en BD ANTES de cobrar. Antes se descontaba el
    // dinero y recién después se buscaba la instalación; si el matching por
    // nombre fallaba, el usuario pagaba sin recibir la mejora.
    final facs = await dataManager.facilitiesRepository.getFacilities('');
    final matching = facs
        .where(
          (f) =>
              f.name.toLowerCase().contains(facility.name.toLowerCase()) ||
              facility.name.toLowerCase().contains(f.name.toLowerCase()),
        )
        .toList();
    if (matching.isEmpty) {
      showMessage(
        'Error',
        'No se encontró la instalación en la base de datos. No se cobró nada.',
      );
      return;
    }
    final currentFac = matching.first;

    // BUG24-FIX: la academia comparte el tope de nivel con Cantera (5).
    // Antes `level + 1` era incondicional y se podía pasar del máximo.
    final isAcademy = currentFac.facilityType == 'youth_academy';
    if (isAcademy &&
        currentFac.level >= FacilityLimits.academyMaxLevel) {
      showMessage(
        'Nivel máximo',
        'La cantera ya alcanzó el nivel máximo '
        '(${FacilityLimits.academyMaxLevel}).',
      );
      return;
    }

    // BUG24-FIX: coste unificado. Para la academia manda la tabla compartida
    // (misma que Cantera); para el resto, el coste almacenado en BD (la UI es
    // solo una etiqueta). El parse del footer queda como último fallback.
    final parsedCost =
        int.tryParse(facility.footerValue.replaceAll(RegExp(r'[^\d]'), '')) ??
            0;
    final int cost;
    if (isAcademy) {
      cost = FacilityLimits.academyNextCost(currentFac.level) ?? parsedCost;
    } else {
      cost = currentFac.upgradeCostMillions ?? parsedCost;
    }

    if (cost <= 0) {
      showMessage(
        'No disponible',
        'No se pudo determinar el coste de esta mejora.',
      );
      return;
    }

    if (gameState.fundsMillions < cost) {
      showMessage(
        'Fondos insuficientes',
        'Necesitas $cost M para ${action == _FacilityAction.build ? 'construir' : 'mejorar'} esta instalación.',
      );
      return;
    }

    // Deduct funds.
    // FIX-AUDIT-A2g: delta atómico `adjustFunds` bajo lock (antes
    // updateGameState con absoluto desde snapshot → lost update de dinero).
    await dataManager.gameStateRepository.adjustFunds(-cost);

    // Actualizar nivel de instalación en base de datos.
    // N1-FIX: si el update falla, se REEMBOLSA el dinero con su transacción
    // compensatoria (antes el catch tragaba el error: pago sin mejora).
    //
    // LEDGER-REFUND-FIX: el asiento contable se registra DENTRO del try,
    // después del update exitoso. Antes estaba ANTES del try: si
    // createTransaction fallaba tras ajustar fondos, el dinero se descontaba
    // sin mejora, sin asiento y SIN reembolso (el catch solo cubría el
    // update). Mismo orden que FIX-AUDIT-M14 del rollover: primero la
    // operación real, después su asiento.
    try {
      final nextCost = isAcademy
          ? FacilityLimits.academyNextCost(currentFac.level + 1)
          : ((currentFac.upgradeCostMillions ?? 10) *
                FacilityLimits.genericUpgradeGrowth)
              .round();
      await dataManager.facilitiesRepository.updateFacility(
        currentFac.id,
        level: currentFac.level + 1,
        upgradeCostMillions: nextCost ?? currentFac.upgradeCostMillions,
      );
      // Registrar transacción contable en Finanzas (tras el éxito).
      await dataManager.transactionRepository.createTransaction(
        type: 'expense',
        category: 'facilities',
        amount: cost.toDouble(),
        description:
            '${action == _FacilityAction.build ? 'Construcción' : 'Mejora'} de ${facility.name}',
      );
    } catch (e) {
      AppLogger.error(
        'Fallo aplicando mejora de instalación ${currentFac.id}',
        exception: e,
        code: 'FACILITY_UPDATE_FAILED',
      );
      try {
        await dataManager.gameStateRepository.adjustFunds(cost);
        await dataManager.transactionRepository.createTransaction(
          type: 'income',
          category: 'facilities',
          amount: cost.toDouble(),
          description: 'Reembolso: fallo al mejorar ${facility.name}',
        );
      } catch (refundError) {
        AppLogger.error(
          'Reembolso de mejora fallido (${currentFac.id})',
          exception: refundError,
          code: 'FACILITY_REFUND_FAILED',
        );
      }
      showMessage(
        'Error',
        'No se pudo aplicar la mejora. Se reembolsaron €${cost}M.',
      );
      return;
    }

    showMessage(
      '¡Éxito!',
      'Se ha completado ${action == _FacilityAction.build ? 'la construcción' : 'la mejora'} de ${facility.name}.\n'
          'Gasto registrado: €${cost}M.',
    );
  }

  Future<void> _handleAccelerate(
    BuildContext context,
    _Facility facility,
  ) async {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppColors.surface(context),
          title: Row(
            children: [
              Icon(Icons.flash_on_rounded, color: const Color(0xFFEAB308)),
              const SizedBox(width: 8),
              Text(
                'Acelerar construcción',
                style: TextStyle(color: AppColors.textP(context), fontSize: 16),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '¿Deseas acelerar la construcción de ${facility.name}?',
                style: TextStyle(color: AppColors.textP(context)),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    Icons.monetization_on_rounded,
                    color: const Color(0xFFCA8A04),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Costo: 50 Monedas',
                    style: TextStyle(
                      color: AppColors.textP(context),
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAB308).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xFFEAB308).withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  'La construcción se completará instantáneamente.',
                  style: TextStyle(
                    color: AppColors.textS(context),
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('CANCELAR'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                _showMessage(
                  context,
                  'Próximamente',
                  'La aceleración con monedas premium estará disponible en una futura actualización.',
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEAB308),
                foregroundColor: Colors.white,
              ),
              child: const Text('ACELERAR'),
            ),
          ],
        );
      },
    );
  }

  void _showMessage(BuildContext context, String title, String message) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppColors.surface(context),
          title: Text(title, style: TextStyle(color: AppColors.textP(context))),
          content: Text(
            message,
            style: TextStyle(color: AppColors.textS(context)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }
}

// ─── Models ──────────────────────────────────────────────────────────────────

enum _FacilityAction { upgrade, inProgress, build, accelerate }

class _Facility {
  final Color accentColor;
  final IconData iconData;
  final Color iconBgLight, iconBgDark, iconColor;
  final String name, subtitle, level;
  final String progressLabel;
  final double progressPct;
  final Color progressColor, progressTextColor;
  final bool progressInactive;
  final String timeLabel;
  final String footerTopLabel, footerValue;
  final Color? footerValueColor;
  final _FacilityAction action;
  final String actionLabel;
  final bool? coinCost;

  const _Facility({
    required this.accentColor,
    required this.iconData,
    required this.iconBgLight,
    required this.iconBgDark,
    required this.iconColor,
    required this.name,
    required this.subtitle,
    required this.level,
    required this.progressLabel,
    required this.progressPct,
    required this.progressColor,
    required this.progressTextColor,
    this.progressInactive = false,
    required this.timeLabel,
    required this.footerTopLabel,
    required this.footerValue,
    this.footerValueColor,
    required this.action,
    required this.actionLabel,
    this.coinCost,
  });
}
