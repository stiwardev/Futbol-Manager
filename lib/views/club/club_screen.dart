import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

// ─────────────────────────────────────────────────────────────────────────────
// Stadium section configs
// ─────────────────────────────────────────────────────────────────────────────

class _SectionCfg {
  final String facilityType;
  final String name;
  final String shortName;
  final int baseCapacity; // at level 1 (0 for non-seat sections)
  final int capacityPerLevel; // extra capacity added per level upgrade
  final int maxLevel;
  final List<int> upgradeCosts; // cost (M) for each upgrade: idx 0 = L1→L2
  final IconData icon;
  final Color baseColor; // fully-upgraded colour
  final String benefitTemplate; // e.g. "+3,000 asientos"

  const _SectionCfg({
    required this.facilityType,
    required this.name,
    required this.shortName,
    required this.baseCapacity,
    required this.capacityPerLevel,
    required this.maxLevel,
    required this.upgradeCosts,
    required this.icon,
    required this.baseColor,
    required this.benefitTemplate,
  });

  /// Upgrade cost from current level → next.  Returns null if maxLevel reached.
  int? costForLevel(int currentLevel) {
    final idx =
        currentLevel - 1; // upgrade from currentLevel costs upgradeCosts[idx]
    if (idx < 0 || idx >= upgradeCosts.length) return null;
    return upgradeCosts[idx];
  }

  /// Capacity at a given level (0 for infra sections).
  int capacityAt(int level) => baseCapacity + capacityPerLevel * (level - 1);

  /// Human-readable benefit string for current → next upgrade.
  String benefitAt(int currentLevel) {
    if (baseCapacity > 0) {
      final extra = capacityPerLevel;
      return '+${_fmt(extra)} asientos';
    }
    return benefitTemplate;
  }
}

String _fmt(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  // CLU-13-FIX: antes '${(n ~/ 1000)},000' truncaba las centenas (1100 → "1,000").
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
  return n.toString();
}

// ─────────────────────────────────────────────────────────────────────────────
// All 8 stadium sections
// ─────────────────────────────────────────────────────────────────────────────

final _kSections = <_SectionCfg>[
  _SectionCfg(
    facilityType: 'stadium_north',
    name: 'Tribuna Norte',
    shortName: 'Norte',
    baseCapacity: 8000,
    capacityPerLevel: 3000,
    maxLevel: 5,
    upgradeCosts: [5, 12, 22, 40],
    icon: Icons.north_rounded,
    baseColor: const Color(0xFF00BFA5),
    benefitTemplate: '+3,000 asientos',
  ),
  _SectionCfg(
    facilityType: 'stadium_south',
    name: 'Tribuna Sur',
    shortName: 'Sur',
    baseCapacity: 8000,
    capacityPerLevel: 3000,
    maxLevel: 5,
    upgradeCosts: [5, 12, 22, 40],
    icon: Icons.south_rounded,
    baseColor: const Color(0xFF00BFA5),
    benefitTemplate: '+3,000 asientos',
  ),
  _SectionCfg(
    facilityType: 'stadium_east',
    name: 'Tribuna Este',
    shortName: 'Este',
    baseCapacity: 5000,
    capacityPerLevel: 2000,
    maxLevel: 5,
    upgradeCosts: [4, 9, 18, 32],
    icon: Icons.east_rounded,
    baseColor: const Color(0xFF3B82F6),
    benefitTemplate: '+2,000 asientos',
  ),
  _SectionCfg(
    facilityType: 'stadium_west',
    name: 'Tribuna Oeste',
    shortName: 'Oeste',
    baseCapacity: 5000,
    capacityPerLevel: 2000,
    maxLevel: 5,
    upgradeCosts: [4, 9, 18, 32],
    icon: Icons.west_rounded,
    baseColor: const Color(0xFF3B82F6),
    benefitTemplate: '+2,000 asientos',
  ),
  _SectionCfg(
    facilityType: 'stadium_vip',
    name: 'Palcos VIP',
    shortName: 'VIP',
    baseCapacity: 500,
    capacityPerLevel: 200,
    maxLevel: 4,
    upgradeCosts: [8, 18, 35],
    icon: Icons.stars_rounded,
    baseColor: const Color(0xFFFFC107),
    benefitTemplate: '+200 palcos premium',
  ),
  _SectionCfg(
    facilityType: 'stadium_scoreboard',
    name: 'Marcador Digital',
    shortName: 'Marcador',
    baseCapacity: 0,
    capacityPerLevel: 0,
    maxLevel: 4,
    upgradeCosts: [3, 7, 15],
    icon: Icons.scoreboard_rounded,
    baseColor: const Color(0xFFEF4444),
    benefitTemplate: 'Mejor experiencia',
  ),
  _SectionCfg(
    facilityType: 'stadium_lighting',
    name: 'Iluminación LED',
    shortName: 'Luces',
    baseCapacity: 0,
    capacityPerLevel: 0,
    maxLevel: 4,
    upgradeCosts: [2, 6, 14],
    icon: Icons.lightbulb_rounded,
    baseColor: const Color(0xFFF59E0B),
    benefitTemplate: 'Juegos nocturnos',
  ),
  _SectionCfg(
    facilityType: 'stadium_locker',
    name: 'Vestuarios',
    shortName: 'Vestuarios',
    baseCapacity: 0,
    capacityPerLevel: 0,
    maxLevel: 4,
    upgradeCosts: [6, 14, 28],
    icon: Icons.sports_soccer_rounded,
    baseColor: const Color(0xFF9F7AEA),
    benefitTemplate: 'Motivación del equipo',
  ),
];

// ─────────────────────────────────────────────────────────────────────────────
// ClubScreen
// ─────────────────────────────────────────────────────────────────────────────

class ClubScreen extends StatefulWidget {
  const ClubScreen({super.key});

  @override
  State<ClubScreen> createState() => _ClubScreenState();
}

class _ClubScreenState extends State<ClubScreen> {
  bool _seeding = true;

  /// FIX-AUDIT-C7: guard anti doble-tap en `_upgrade`. Antes dos taps rápidos
  /// ejecutaban dos flujos en paralelo (el primer `await getGameState()` abre
  /// la ventana): se apilaban DOS diálogos, se pagaba el coste DOS veces
  /// (ambas escrituras partían del mismo snapshot de nivel) y se registraban
  /// dos transacciones por UN solo nivel ganado.
  bool _isUpgrading = false;
  // Map facilityType → facility row (null until loaded)
  Map<String, db.Facility> _facilities = {};

  static const Color _primary = Color(0xFF00BFA5);
  static const Color _lockedColor = Color(0xFF374151);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _seedAndLoad());
  }

  // ── Seed on first visit ────────────────────────────────────────────────────

  Future<void> _seedAndLoad() async {
    try {
      final dataManager = DataManagerProvider.of(context);
      final repo = dataManager.facilitiesRepository;

      for (final cfg in _kSections) {
        final existing = await repo.getFacilityByType(cfg.facilityType);
        if (existing == null) {
          // sync:false para no bloquear con llamadas de red durante el seed
          await repo.createFacility(
            facilityType: cfg.facilityType,
            name: cfg.name,
            level: 1,
            upgradeCostMillions: cfg.upgradeCosts.first,
            capacity: cfg.baseCapacity > 0 ? cfg.baseCapacity : null,
            nextLevelBenefit: cfg.benefitTemplate,
            status: 'operational',
            sync: false,
          );
        }
      }

      await _refreshFacilities();
    } catch (e) {
      await _refreshFacilities().catchError((_) {});
    } finally {
      if (mounted) setState(() => _seeding = false);
    }
  }

  // ── Refresh map from latest DB state ─────────────────────────────────────

  Future<void> _refreshFacilities() async {
    final dataManager = DataManagerProvider.of(context);
    final map = <String, db.Facility>{};
    for (final cfg in _kSections) {
      final f = await dataManager.facilitiesRepository.getFacilityByType(
        cfg.facilityType,
      );
      if (f != null) map[cfg.facilityType] = f;
    }
    if (mounted) setState(() => _facilities = map);
  }

  // ── Upgrade action ─────────────────────────────────────────────────────────

  Future<void> _upgrade(_SectionCfg cfg, db.Facility facility) async {
    // FIX-AUDIT-C7: marcado SINCRÓNICAMENTE antes del primer await.
    if (_isUpgrading) return;
    _isUpgrading = true;
    try {
      await _performUpgrade(cfg, facility);
    } finally {
      _isUpgrading = false;
    }
  }

  Future<void> _performUpgrade(_SectionCfg cfg, db.Facility facility) async {
    final cost = cfg.costForLevel(facility.level);
    if (cost == null) return; // already max level

    // Read real funds from DB
    final dataManager = DataManagerProvider.of(context);
    final gsNow = await dataManager.gameStateRepository.getGameState();
    final currentFunds = gsNow?.fundsMillions ?? 0;

    if (!mounted) return;

    if (currentFunds < cost) {
      _showSnack('Fondos insuficientes — necesitas €${cost}M', isError: true);
      return;
    }

    // Confirm dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.surface(dialogCtx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(cfg.icon, color: cfg.baseColor, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Mejorar ${cfg.name}',
                style: TextStyle(
                  color: AppColors.textP(dialogCtx),
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _dialogRow(dialogCtx, 'Nivel actual', 'Nivel ${facility.level}'),
            _dialogRow(
              dialogCtx,
              'Nuevo nivel',
              'Nivel ${facility.level + 1}',
              valueColor: cfg.baseColor,
            ),
            _dialogRow(dialogCtx, 'Beneficio', cfg.benefitAt(facility.level)),
            const Divider(height: 20),
            _dialogRow(
              dialogCtx,
              'Costo',
              '€${cost}M',
              valueColor: const Color(0xFFFFC107),
            ),
            _dialogRow(
              dialogCtx,
              'Saldo tras mejora',
              '€${currentFunds - cost}M',
              valueColor: (currentFunds - cost) < 20
                  ? AppColors.red
                  : AppColors.green,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('CANCELAR'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: cfg.baseColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('MEJORAR'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // Execute upgrade
    try {
      // Re-read fresh game state AFTER dialog to avoid race conditions
      final gsFresh = await dataManager.gameStateRepository.getGameState();
      if (!mounted) return;

      if (gsFresh == null) {
        _showSnack(
          'Error: no se pudo leer el estado del juego.',
          isError: true,
        );
        return;
      }

      // Re-validate funds in case they changed while dialog was open
      if (gsFresh.fundsMillions < cost) {
        _showSnack(
          'Fondos insuficientes — necesitas €${cost}M',
          isError: true,
        );
        return;
      }

      // 1. Deduct funds FIRST (prevents free upgrades if facility update fails)
      // FIX-AUDIT-C7b: delta atómico `adjustFunds` (lee y escribe bajo lock)
      // en vez de escribir un valor absoluto computado desde un snapshot: si
      // otra operación movía fondos entre nuestra lectura y esta escritura,
      // ese cambio se perdía (lost update). Si entre el check y aquí otro
      // flujo gastara dinero, adjustFunds acota por debajo a 0 (nunca negativo).
      final newLevel = facility.level + 1;
      await dataManager.gameStateRepository.adjustFunds(-cost);

      try {
        // Registrar gasto para que Finanzas refleje la mejora.
        await dataManager.transactionRepository.createTransaction(
          type: 'expense',
          category: 'club_upgrade',
          amount: cost.toDouble(),
          description: 'Mejora ${cfg.name} a Nivel $newLevel',
          relatedEntityId: facility.id,
        );

        // 2. Then upgrade the facility
        final newCapacity = cfg.baseCapacity > 0
            ? cfg.capacityAt(newLevel)
            : facility.capacity;
        final nextCost = cfg.costForLevel(newLevel);

        await dataManager.facilitiesRepository.updateFacility(
          facility.id,
          level: newLevel,
          status: 'operational',
          capacity: newCapacity,
          upgradeCostMillions: nextCost,
          nextLevelBenefit: nextCost != null
              ? cfg.benefitAt(newLevel)
              : 'Nivel máximo',
        );
      } catch (e) {
        // CLUB-REFUND-FIX: reembolso con asiento compensatorio si la mejora
        // falla DESPUÉS del cobro. Antes el catch exterior solo mostraba
        // snackbar: dinero descontado, gasto registrado y SIN mejora ni
        // reembolso (mismo patrón que Infraestructura ya resolvía).
        try {
          await dataManager.gameStateRepository.adjustFunds(cost);
          await dataManager.transactionRepository.createTransaction(
            type: 'income',
            category: 'club_upgrade',
            amount: cost.toDouble(),
            description: 'Reembolso: fallo al mejorar ${cfg.name}',
            relatedEntityId: facility.id,
          );
        } catch (_) {}
        rethrow;
      }

      // 3. Refresh UI
      await _refreshFacilities();

      if (mounted) {
        _showSnack('¡${cfg.name} mejorada a Nivel $newLevel!', isError: false);
      }
    } catch (e) {
      if (mounted) _showSnack('Error al mejorar: $e', isError: true);
    }
  }

  void _showSnack(String message, {required bool isError}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.red : _primary,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Widget _dialogRow(
    BuildContext ctx,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(color: AppColors.textS(ctx), fontSize: 13),
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? AppColors.textP(ctx),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  Color _sectionColor(_SectionCfg cfg, db.Facility? f) {
    if (f == null) return _lockedColor;
    // Interpolate between dark and base color based on level/maxLevel
    final t = (f.level - 1) / (cfg.maxLevel - 1).clamp(1, 99);
    return Color.lerp(_lockedColor.withValues(alpha: 0.8), cfg.baseColor, t)!;
  }

  int _totalCapacity() {
    int total = 0;
    for (final cfg in _kSections) {
      final f = _facilities[cfg.facilityType];
      if (f != null && cfg.baseCapacity > 0) {
        total += cfg.capacityAt(f.level);
      }
    }
    return total;
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark
        ? AppColors.backgroundDark
        : AppColors.backgroundLight;

    if (_seeding) {
      return Scaffold(
        backgroundColor: bgColor,
        body: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: _primary),
              SizedBox(height: 16),
              Text(
                'Preparando estadio...',
                style: TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
      );
    }

    final dataManager = DataManagerProvider.of(context);

    return StreamBuilder<db.GameState?>(
      stream: dataManager.gameStateRepository.watchGameState(),
      builder: (context, gsSnap) {
        // Mientras no haya dato del stream, evitamos mostrar $0M
        if (!gsSnap.hasData &&
            gsSnap.connectionState == ConnectionState.waiting) {
          return Scaffold(
            backgroundColor: bgColor,
            body: const Center(
              child: CircularProgressIndicator(color: _primary),
            ),
          );
        }
        final dbFunds = gsSnap.data?.fundsMillions ?? 0;

        return Scaffold(
          backgroundColor: bgColor,
          body: SafeArea(
            child: Column(
              children: [
                _buildHeader(context, dbFunds),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _refreshFacilities,
                    color: _primary,
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        _buildStadiumView(context),
                        const SizedBox(height: 20),
                        _buildCapacityRow(context),
                        const SizedBox(height: 20),
                        _buildSectionTitle(context, 'TRIBUNAS'),
                        const SizedBox(height: 8),
                        _buildSectionCard(context, _kSections[0], dbFunds),
                        const SizedBox(height: 8),
                        _buildSectionCard(context, _kSections[1], dbFunds),
                        const SizedBox(height: 8),
                        _buildSectionCard(context, _kSections[2], dbFunds),
                        const SizedBox(height: 8),
                        _buildSectionCard(context, _kSections[3], dbFunds),
                        const SizedBox(height: 20),
                        _buildSectionTitle(context, 'ZONAS PREMIUM'),
                        const SizedBox(height: 8),
                        _buildSectionCard(context, _kSections[4], dbFunds),
                        const SizedBox(height: 20),
                        _buildSectionTitle(context, 'INFRAESTRUCTURA'),
                        const SizedBox(height: 8),
                        _buildSectionCard(context, _kSections[5], dbFunds),
                        const SizedBox(height: 8),
                        _buildSectionCard(context, _kSections[6], dbFunds),
                        const SizedBox(height: 8),
                        _buildSectionCard(context, _kSections[7], dbFunds),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader(BuildContext ctx, int fundsMillions) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface(ctx),
        border: Border(bottom: BorderSide(color: AppColors.div(ctx))),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: AppColors.textP(ctx)),
            onPressed: () => Navigator.pop(ctx),
          ),
          Expanded(
            child: Text(
              'ESTADIO',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.textP(ctx),
                letterSpacing: 1.0,
                height: 1,
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.background(ctx).withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.monetization_on_rounded,
                  color: AppColors.accent,
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text(
                  '€${fundsMillions}M',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textP(ctx),
                    letterSpacing: 1,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Stadium visual ─────────────────────────────────────────────────────────

  Widget _buildStadiumView(BuildContext ctx) {
    return AspectRatio(
      aspectRatio: 1.55,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          color: const Color(0xFF0F1923),
          child: LayoutBuilder(
            builder: (_, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              const standW = 52.0;
              const standH = 46.0;

              final north = _facilities['stadium_north'];
              final south = _facilities['stadium_south'];
              final east = _facilities['stadium_east'];
              final west = _facilities['stadium_west'];
              final vip = _facilities['stadium_vip'];

              return Stack(
                alignment: Alignment.center,
                children: [
                  // ── Outer stadium ring ──
                  Container(
                    margin: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: const Color(0xFF1A2535),
                    ),
                  ),
                  // ── North stand ──
                  Positioned(
                    top: 10,
                    left: w * 0.18,
                    right: w * 0.18,
                    height: standH,
                    child: _StandWidget(
                      label: 'Norte',
                      level: north?.level ?? 1,
                      maxLevel: _kSections[0].maxLevel,
                      color: _sectionColor(_kSections[0], north),
                      onTap: north != null
                          ? () => _upgrade(_kSections[0], north)
                          : null,
                    ),
                  ),
                  // ── South stand ──
                  Positioned(
                    bottom: 10,
                    left: w * 0.18,
                    right: w * 0.18,
                    height: standH,
                    child: _StandWidget(
                      label: 'Sur',
                      level: south?.level ?? 1,
                      maxLevel: _kSections[1].maxLevel,
                      color: _sectionColor(_kSections[1], south),
                      onTap: south != null
                          ? () => _upgrade(_kSections[1], south)
                          : null,
                    ),
                  ),
                  // ── West stand ──
                  Positioned(
                    left: 10,
                    top: h * 0.22,
                    bottom: h * 0.22,
                    width: standW,
                    child: _StandWidget(
                      label: 'Oeste',
                      level: west?.level ?? 1,
                      maxLevel: _kSections[3].maxLevel,
                      color: _sectionColor(_kSections[3], west),
                      isVertical: true,
                      onTap: west != null
                          ? () => _upgrade(_kSections[3], west)
                          : null,
                    ),
                  ),
                  // ── East stand ──
                  Positioned(
                    right: 10,
                    top: h * 0.22,
                    bottom: h * 0.22,
                    width: standW,
                    child: _StandWidget(
                      label: 'Este',
                      level: east?.level ?? 1,
                      maxLevel: _kSections[2].maxLevel,
                      color: _sectionColor(_kSections[2], east),
                      isVertical: true,
                      onTap: east != null
                          ? () => _upgrade(_kSections[2], east)
                          : null,
                    ),
                  ),
                  // ── Football field ──
                  Positioned(
                    left: standW + 18,
                    right: standW + 18,
                    top: standH + 18,
                    bottom: standH + 18,
                    child: const _FootballField(),
                  ),
                  // ── VIP badge ──
                  Positioned(
                    top: standH + 18,
                    right: standW + 18,
                    child: GestureDetector(
                      onTap: vip != null
                          ? () => _upgrade(_kSections[4], vip)
                          : null,
                      child: Container(
                        width: 38,
                        height: 28,
                        decoration: BoxDecoration(
                          color: _sectionColor(
                            _kSections[4],
                            vip,
                          ).withValues(alpha: 0.85),
                          borderRadius: const BorderRadius.only(
                            topRight: Radius.circular(4),
                            bottomLeft: Radius.circular(8),
                          ),
                        ),
                        child: Center(
                          child: Text(
                            'VIP',
                            style: TextStyle(
                              color: vip != null
                                  ? Colors.white
                                  : Colors.white38,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ── Capacity summary row ───────────────────────────────────────────────────

  Widget _buildCapacityRow(BuildContext ctx) {
    final total = _totalCapacity();
    final vip = _facilities['stadium_vip'];
    final vipCap = vip != null
        ? _kSections[4].capacityAt(vip.level)
        : _kSections[4].baseCapacity;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface(ctx),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _capStat(ctx, Icons.stadium_rounded, 'Aforo total', _fmt(total)),
          _dividerV(),
          _capStat(
            ctx,
            Icons.stars_rounded,
            'Palcos VIP',
            _fmt(vipCap),
            color: const Color(0xFFFFC107),
          ),
          _dividerV(),
          _capStat(
            ctx,
            Icons.trending_up_rounded,
            'Nivel medio',
            _avgLevel().toStringAsFixed(1),
            color: _primary,
          ),
        ],
      ),
    );
  }

  double _avgLevel() {
    // Only count the 4 physical stands (capacity-bearing sections)
    final standTypes = [
      'stadium_north',
      'stadium_south',
      'stadium_east',
      'stadium_west',
    ];
    final stands = standTypes
        .map((t) => _facilities[t])
        .whereType<db.Facility>()
        .toList();
    if (stands.isEmpty) return 1.0;
    return stands.fold(0.0, (s, f) => s + f.level) / stands.length;
  }

  Widget _capStat(
    BuildContext ctx,
    IconData icon,
    String label,
    String value, {
    Color? color,
  }) {
    return Column(
      children: [
        Icon(icon, color: color ?? _primary, size: 18),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: color ?? AppColors.textP(ctx),
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(color: AppColors.textS(ctx), fontSize: 10),
        ),
      ],
    );
  }

  Widget _dividerV() => Container(
    height: 40,
    width: 1,
    color: AppColors.divider.withValues(alpha: 0.4),
  );

  // ── Section title ─────────────────────────────────────────────────────────

  Widget _buildSectionTitle(BuildContext ctx, String title) {
    return Row(
      children: [
        Container(
          width: 3,
          height: 16,
          decoration: BoxDecoration(
            color: _primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            color: AppColors.textS(ctx),
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
          ),
        ),
      ],
    );
  }

  // ── Section card ──────────────────────────────────────────────────────────

  Widget _buildSectionCard(
    BuildContext ctx,
    _SectionCfg cfg,
    int fundsMillions,
  ) {
    final facility = _facilities[cfg.facilityType];
    final level = facility?.level ?? 1;
    final isMaxLevel = level >= cfg.maxLevel;
    final cost = cfg.costForLevel(level);
    final sectionColor = _sectionColor(cfg, facility);
    final canAfford = cost != null && fundsMillions >= cost;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface(ctx),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isMaxLevel
              ? sectionColor.withValues(alpha: 0.5)
              : AppColors.divider.withValues(alpha: 0.25),
        ),
      ),
      child: InkWell(
        onTap: facility != null && !isMaxLevel
            ? () => _upgrade(cfg, facility)
            : null,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              // Icon
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: sectionColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(cfg.icon, color: sectionColor, size: 22),
              ),
              const SizedBox(width: 12),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          cfg.name,
                          style: TextStyle(
                            color: AppColors.textP(ctx),
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (isMaxLevel)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: sectionColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'MAX',
                              style: TextStyle(
                                color: sectionColor,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Level dots
                    Row(
                      children: List.generate(cfg.maxLevel, (i) {
                        return Container(
                          width: 10,
                          height: 6,
                          margin: const EdgeInsets.only(right: 3),
                          decoration: BoxDecoration(
                            color: i < level
                                ? sectionColor
                                : AppColors.divider.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      cfg.baseCapacity > 0
                          ? 'Capacidad: ${_fmt(cfg.capacityAt(level))} personas'
                          : (isMaxLevel
                                ? 'Nivel máximo alcanzado'
                                : 'Nivel actual: $level'),
                      style: TextStyle(
                        color: AppColors.textS(ctx),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Upgrade button / max badge
              if (!isMaxLevel && facility != null)
                Container(
                  // Tap handled by parent InkWell — no nested GestureDetector
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: canAfford ? sectionColor : AppColors.surface2(ctx),
                    borderRadius: BorderRadius.circular(10),
                    border: canAfford
                        ? null
                        : Border.all(
                            color: AppColors.divider.withValues(alpha: 0.4),
                          ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.arrow_upward_rounded,
                        color: canAfford ? Colors.white : Colors.white38,
                        size: 14,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '€${cost}M',
                        style: TextStyle(
                          color: canAfford ? Colors.white : Colors.white38,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                )
              else if (isMaxLevel)
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: sectionColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.verified_rounded,
                    color: sectionColor,
                    size: 22,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _StandWidget — coloured stand bar shown in the stadium view
// ─────────────────────────────────────────────────────────────────────────────

class _StandWidget extends StatelessWidget {
  final String label;
  final int level;
  final int maxLevel;
  final Color color;
  final bool isVertical;
  final VoidCallback? onTap;

  const _StandWidget({
    required this.label,
    required this.level,
    required this.maxLevel,
    required this.color,
    this.isVertical = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: isVertical
              ? RotatedBox(quarterTurns: 1, child: _label(context))
              : _label(context),
        ),
      ),
    );
  }

  Widget _label(BuildContext context) {
    return Text(
      '$label  Nv.$level',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 9,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.5,
      ),
      textAlign: TextAlign.center,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _FootballField — drawn with CustomPaint
// ─────────────────────────────────────────────────────────────────────────────

class _FootballField extends StatelessWidget {
  const _FootballField();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _FieldPainter());
  }
}

class _FieldPainter extends CustomPainter {
  static const Color _grass = Color(0xFF166534);
  static const Color _line = Color(0xFF22C55E);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Background
    final bg = Paint()..color = _grass;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, w, h),
        const Radius.circular(6),
      ),
      bg,
    );

    // Alternating grass stripes
    final stripe = Paint()..color = const Color(0xFF14532D);
    final stripeW = w / 8;
    for (int i = 0; i < 8; i += 2) {
      canvas.drawRect(Rect.fromLTWH(i * stripeW, 0, stripeW, h), stripe);
    }

    final line = Paint()
      ..color = _line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    // Outer boundary
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(4, 4, w - 4, h - 4),
        const Radius.circular(4),
      ),
      line,
    );

    // Centre line
    canvas.drawLine(Offset(w / 2, 4), Offset(w / 2, h - 4), line);

    // Centre circle
    canvas.drawCircle(Offset(w / 2, h / 2), h * 0.28, line);

    // Centre dot
    canvas.drawCircle(Offset(w / 2, h / 2), 2.5, Paint()..color = _line);

    // Left penalty area
    final paw = w * 0.14;
    final pah = h * 0.55;
    canvas.drawRect(Rect.fromLTWH(4, (h - pah) / 2, paw, pah), line);

    // Right penalty area
    canvas.drawRect(Rect.fromLTWH(w - 4 - paw, (h - pah) / 2, paw, pah), line);

    // Left goal
    final gah = h * 0.28;
    final gaw = 6.0;
    canvas.drawRect(
      Rect.fromLTWH(0, (h - gah) / 2, gaw, gah),
      Paint()
        ..color = _line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Right goal
    canvas.drawRect(
      Rect.fromLTWH(w - gaw, (h - gah) / 2, gaw, gah),
      Paint()
        ..color = _line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
