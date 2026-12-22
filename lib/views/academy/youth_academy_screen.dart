import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/navigation/fm_main_nav.dart';
import '../../core/ui/fm_bottom_nav_bar.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../../core/services/youth_academy_manager.dart';
import '../../core/utils/facility_limits.dart';

class YouthAcademyScreen extends StatefulWidget {
  const YouthAcademyScreen({super.key});

  @override
  State<YouthAcademyScreen> createState() => _YouthAcademyScreenState();
}

class _YouthAcademyScreenState extends State<YouthAcademyScreen> {
  bool _scouting = false;
  // F3-02-FIX: guard anti doble-tap del upgrade de academia
  bool _upgradingAcademy = false;
  // F3-14-FIX: guard anti doble-tap de la aceptación de oferta de cantera
  bool _acceptingOffer = false;
  // TRAINING-GUARD-FIX: guard anti reentrancia del entrenamiento de
  // prospectos. Era el único flujo monetario de la pantalla sin flag: dos
  // sesiones concurrentes cobraban 2×€1M y escribían progreso desde el MISMO
  // snapshot (pagabas dos, recibías una).
  bool _trainingInProgress = false;
  int _academyLevel = 1;
  String _teamId = '';
  String _academyFacilityId = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
  }

  Future<void> _loadData() async {
    final dataManager = DataManagerProvider.of(context);
    final gameState = await dataManager.gameStateRepository.getGameState();
    if (!mounted) return;

    _teamId = gameState?.teamId ?? '';
    if (_teamId.isEmpty) return;

    final teamName = gameState?.teamName ?? '';

    // Obtener o crear instalación de cantera
    final facilities = await dataManager.facilitiesRepository.getFacilities(
      _teamId,
    );
    final academy = facilities
        .where((f) => f.facilityType == 'youth_academy')
        .firstOrNull;

    // Si no existe, crear facility de cantera por defecto
    if (academy == null) {
      // Determinar nivel inicial basado en el prestigio del club
      final initialLevel = _getInitialAcademyLevel(teamName);

      final newId = await dataManager.facilitiesRepository.createFacility(
        facilityType: 'youth_academy',
        name: 'Academia Juvenil',
        level: initialLevel,
        nextLevelBenefit: 'Mejora calidad de prospectos',
        upgradeCostMillions: 5,
        sync: false,
      );

      if (mounted) {
        setState(() {
          _academyLevel = initialLevel;
          _academyFacilityId = newId;
        });
      }
    } else {
      if (mounted) {
        setState(() {
          _academyLevel = academy.level;
          _academyFacilityId = academy.id;
        });
      }
    }
  }

  /// Determina el nivel inicial de cantera según el prestigio del club
  int _getInitialAcademyLevel(String teamName) {
    final name = teamName.toLowerCase();

    // Nivel 5 - Clubes con las mejores canteras del mundo
    if (name.contains('barcelona') ||
        name.contains('real madrid') ||
        name.contains('ajax')) {
      return 5;
    }

    // Nivel 4 - Clubes grandes con buena tradición de cantera
    if (name.contains('atlético') ||
        name.contains('athletic') ||
        name.contains('sevilla') ||
        name.contains('benfica') ||
        name.contains('sporting') ||
        name.contains('lyon')) {
      return 4;
    }

    // Nivel 3 - Clubes con cantera reconocida
    if (name.contains('real sociedad') ||
        name.contains('villarreal') ||
        name.contains('valencia') ||
        name.contains('betis') ||
        name.contains('celta')) {
      return 3;
    }

    // Nivel 2 - Clubes medianos
    if (name.contains('espanyol') ||
        name.contains('getafe') ||
        name.contains('rayo') ||
        name.contains('mallorca') ||
        name.contains('osasuna')) {
      return 2;
    }

    // Nivel 1 - Clubes pequeños o nuevos en división
    return 1;
  }

  Future<void> _upgradeAcademy(BuildContext ctx) async {
    // F3-02-FIX: guard anti doble-tap (antes, dos flujos con snapshot viejo
    // pagaban UNA vez y subían DOS niveles).
    if (_academyLevel >= 5 || _upgradingAcademy) return;
    _upgradingAcademy = true;
    try {
      await _doUpgradeAcademy(ctx);
    } finally {
      _upgradingAcademy = false;
    }
  }

  Future<void> _doUpgradeAcademy(BuildContext ctx) async {
    if (_academyLevel >= FacilityLimits.academyMaxLevel) return;

    // BUG24-FIX: tabla compartida con Infraestructura (misma fuente).
    final costMillions = FacilityLimits.academyNextCost(_academyLevel);
    if (costMillions == null) return;
    final nextLevel = _academyLevel + 1;

    final dataManager = DataManagerProvider.of(ctx);
    final gameState = await dataManager.gameStateRepository.getGameState();
    if (!ctx.mounted) return;

    if (gameState == null) return;

    if (gameState.fundsMillions < costMillions) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        SnackBar(
          content: Text(
            '❌ Fondos insuficientes. Se necesitan €${costMillions}M (Tienes: €${gameState.fundsMillions}M)',
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: ctx,
      builder: (dCtx) => AlertDialog(
        title: const Text('Mejorar Academia'),
        content: Text(
          '¿Subir la academia al nivel $nextLevel?\n\nCosto: €${costMillions}M\n(Tienes: €${gameState.fundsMillions}M)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    if (!ctx.mounted) return;

    // ACADEMY-ID-GUARD: sin facilityId no hay nada que mejorar — abortar
    // ANTES del cobro. Antes se cobraba y luego `if (_academyFacilityId
    // .isNotEmpty)` saltaba el update → dinero perdido sin subida de nivel.
    if (_academyFacilityId.isEmpty) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
          content: Text(
            '❌ No se encontró la instalación de la academia. Reinicia la pantalla e inténtalo de nuevo.',
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // F3-02-FIX: releer el estado fresco tras el diálogo (patrón C7) y
    // revalidar fondos contra el valor actual.
    final freshGs = await dataManager.gameStateRepository.getGameState();
    if (!ctx.mounted || freshGs == null) return;
    if (freshGs.fundsMillions < costMillions) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        SnackBar(
          content: Text(
            '❌ Fondos insuficientes. Se necesitan €${costMillions}M (Tienes: €${freshGs.fundsMillions}M)',
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // FIX-AUDIT-A2d: delta atómico bajo lock (antes saveGameState con
    // absoluto desde snapshot → lost update frente a operaciones concurrentes).
    await dataManager.gameStateRepository.adjustFunds(-costMillions);

    try {
      await dataManager.transactionRepository.createTransaction(
        type: 'expense',
        category: 'youth_academy',
        amount: costMillions.toDouble(),
        description: 'Mejora de Academia Juvenil a Nivel $nextLevel',
      );

      await dataManager.facilitiesRepository.updateFacility(
        _academyFacilityId,
        level: nextLevel,
      );
    } catch (e) {
      // ACADEMY-REFUND-FIX: reembolso con asiento compensatorio si la
      // escritura falla después del cobro (patrón LEDGER-REFUND-FIX).
      try {
        await dataManager.gameStateRepository.adjustFunds(costMillions);
        await dataManager.transactionRepository.createTransaction(
          type: 'income',
          category: 'youth_academy',
          amount: costMillions.toDouble(),
          description: 'Reembolso: fallo al mejorar la Academia Juvenil',
        );
      } catch (_) {}
      if (!ctx.mounted) return;
      ScaffoldMessenger.of(ctx).showSnackBar(
        SnackBar(
          content: Text('❌ Error al mejorar la academia: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!ctx.mounted) return;
    setState(() => _academyLevel = nextLevel);

    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        content: Text(
          '🏆 ¡Academia mejorada al nivel $nextLevel! (-€${costMillions}M)',
        ),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _performScouting() async {
    // F3-05-FIX: activar el flag ANTES del primer await (antes, el doble-tap
    // pasaba el guard durante la lectura de gameState → dos misiones de
    // scouting con un solo coste).
    if (_scouting) return;
    setState(() => _scouting = true);

    // Obtener fondos actuales
    final dataManager = DataManagerProvider.of(context);
    final gameState = await dataManager.gameStateRepository.getGameState();

    if (gameState == null) {
      // SCOUT-FLAG-FIX: resetear el flag ANTES de salir (los returns tempranos
      // previos al try/finally no lo tocaban: el botón quedaba en "Buscando..."
      // deshabilitado PARA SIEMPRE hasta reentrar a la pantalla).
      if (mounted) setState(() => _scouting = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('❌ Error: No se pudo obtener el estado del juego'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Calcular costo según nivel de cantera
    final academyLevel = _academyLevel;
    final scoutingCosts = {
      1: 1, // $1M
      2: 1, // $1M
      3: 1, // $1M
      4: 2, // $2M
      5: 2, // $2M
    };
    final costMillions = scoutingCosts[academyLevel] ?? 1;

    // Verificar fondos suficientes
    if (gameState.fundsMillions < costMillions) {
      // SCOUT-FLAG-FIX: igual que arriba — resetear antes de salir.
      if (mounted) setState(() => _scouting = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '❌ Fondos insuficientes. Se necesitan €${costMillions}M '
            '(Tienes: €${gameState.fundsMillions}M)',
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _scouting = true);

    try {
      final manager = YouthAcademyManager(
        prospectsRepo: dataManager.youthProspectsRepository,
        playerRepo: dataManager.playerRepository,
        facilitiesRepo: dataManager.facilitiesRepository,
        gameStateRepo: dataManager.gameStateRepository,
      );

      // SCOUT-CHARGE-FIRST-FIX: cobrar ANTES de crear prospectos. Antes el
      // orden era scoutNewTalents (INSERTA en BD) → releer fondos → si no
      // alcanzaban, return SIN cobrar: ojeo gratis con talentos ya creados.
      // Ahora: cobro atómico primero; si el scouting falla o no encuentra
      // nada, se REEMBOLSA con asiento compensatorio (patrón
      // LEDGER-REFUND-FIX de infraestructura).
      final expectedCost = scoutingCosts[academyLevel] ?? 1;
      await dataManager.gameStateRepository.adjustFunds(-expectedCost);

      List<String> prospectIds;
      try {
        final result = await manager.scoutNewTalents(
          _teamId,
          gameState.fundsMillions,
        );
        prospectIds = result['prospectIds'] as List<String>;
        if (prospectIds.isEmpty) {
          await dataManager.gameStateRepository.adjustFunds(expectedCost);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'La misión no encontró talento y fue reembolsada.',
              ),
              backgroundColor: AppColors.primary,
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
      } catch (e) {
        // Reembolso por fallo del scouting.
        await dataManager.gameStateRepository.adjustFunds(expectedCost);
        rethrow;
      }

      final cost = expectedCost;

      // Registrar transacción de ojeo
      await dataManager.transactionRepository.createTransaction(
        type: 'expense',
        category: 'scouting',
        amount: cost.toDouble(),
        description: 'Misión de ojeo de jóvenes talentos',
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '✅ ${prospectIds.length} talento(s) encontrado(s) '
            '(-€${cost}M)',
          ),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ Error: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _scouting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dataManager = DataManagerProvider.of(context);

    final Color primary = AppColors.primary;

    final Color bg = AppColors.background(context);
    final Color surf = AppColors.surface(context);
    final Color textP = AppColors.textP(context);
    final Color textS = AppColors.textS(context);
    final Color borderCol = AppColors.div(context);
    final Color chipBg = AppColors.surface2(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            FmTopBar(
              title: 'CANTERA',
              onBack: () => Navigator.pop(context),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Scout button
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    child: ElevatedButton.icon(
                      onPressed: _scouting ? null : _performScouting,
                      icon: _scouting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation(
                                  Colors.white,
                                ),
                              ),
                            )
                          : const Icon(Icons.search, size: 18),
                      label: Text(
                        _scouting
                            ? 'Buscando...'
                            : _academyLevel <= 3
                            ? 'Scout (€1M)'
                            : 'Scout (€2M)',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Summary card
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: StreamBuilder<List<db.YouthProspect>>(
                stream: dataManager.youthProspectsRepository
                    .watchYouthProspects(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'Error: ${snapshot.error}',
                        style: TextStyle(color: Colors.red),
                      ),
                    );
                  }
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final prospects = snapshot.data ?? [];
                  return _buildSummaryCard(
                    context,
                    surf,
                    borderCol,
                    textS,
                    textP,
                    primary,
                    prospects.length,
                    _academyLevel,
                  );
                },
              ),
            ),
            // Player list from database
            Expanded(
              child: StreamBuilder<List<db.YouthProspect>>(
                stream: dataManager.youthProspectsRepository
                    .watchYouthProspects(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Center(
                      child: CircularProgressIndicator(color: primary),
                    );
                  }

                  final prospects = snapshot.data ?? [];

                  if (prospects.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.school_rounded,
                            size: 64,
                            color: textS.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No hay prospectos en la cantera',
                            style: TextStyle(fontSize: 16, color: textS),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                    itemCount: prospects.length,
                    itemBuilder: (context, index) {
                      final prospect = prospects[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: FutureBuilder<db.Player?>(
                          future: dataManager.playerRepository.getPlayer(
                            prospect.playerId,
                          ),
                          builder: (context, playerSnapshot) {
                            if (playerSnapshot.hasError) {
                              return const SizedBox.shrink();
                            }

                            final player = playerSnapshot.data;
                            if (player == null) return const SizedBox.shrink();
                            return _buildProspectCard(
                              context,
                              prospect,
                              player,
                              surf,
                              borderCol,
                              textS,
                              textP,
                              chipBg,
                              primary,
                            );
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),

            FmBottomNavBar(
              currentIndex: FmMainNav.home,
              onTabSelected: (i) => FmMainNav.onTabSelected(context, i),
              onCenterTap: () => FmMainNav.onCenterTap(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProspectCard(
    BuildContext context,
    db.YouthProspect prospect,
    db.Player player,
    Color surf,
    Color borderCol,
    Color textS,
    Color textP,
    Color chipBg,
    Color primary,
  ) {
    final canPromote = prospect.promotionReadyPct >= 80;
    final growthPotential = prospect.potentialRating - prospect.currentRating;
    final growthColor = growthPotential > 20
        ? Colors.green
        : growthPotential > 10
        ? Colors.amber
        : Colors.orange;

    return InkWell(
      onTap: () => _showProspectDetails(context, prospect, player),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: surf,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: canPromote ? Colors.green.withValues(alpha: 0.5) : borderCol,
            width: canPromote ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            // Header con degradado sutil
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    primary.withValues(alpha: 0.08),
                    primary.withValues(alpha: 0.02),
                  ],
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                ),
              ),
              child: Row(
                children: [
                  // Avatar mejorado
                  Stack(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: primary, width: 3),
                          color: const Color(0xFFE5E7EB),
                          boxShadow: [
                            BoxShadow(
                              color: primary.withValues(alpha: 0.3),
                              blurRadius: 8,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: (player.imagePath?.isNotEmpty ?? false)
                              ? Image.network(
                                  player.imagePath!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.person,
                                    color: Colors.grey,
                                    size: 32,
                                  ),
                                )
                              : const Icon(
                                  Icons.person,
                                  color: Colors.grey,
                                  size: 32,
                                ),
                        ),
                      ),
                      // Badge de progreso
                      if (canPromote)
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.green,
                              shape: BoxShape.circle,
                              border: Border.all(color: surf, width: 2),
                            ),
                            child: const Icon(
                              Icons.check,
                              color: Colors.white,
                              size: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  // Info principal
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                player.name,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: textP,
                                  letterSpacing: -0.3,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            // Badge de crecimiento
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: growthColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.trending_up,
                                    size: 12,
                                    color: growthColor,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    '+$growthPotential',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: growthColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            // Edad
                            Icon(Icons.cake, size: 13, color: textS),
                            const SizedBox(width: 3),
                            Text(
                              '${player.age} años',
                              style: TextStyle(fontSize: 12, color: textS),
                            ),
                            const SizedBox(width: 10),
                            // Posición
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: chipBg,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                player.position,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: textP,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            // Scout rating
                            Icon(Icons.search, size: 12, color: Colors.amber),
                            const SizedBox(width: 3),
                            Text(
                              '${prospect.scoutRating ?? 60}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: textS,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Ratings grandes
                  Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${prospect.currentRating}',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: primary,
                                height: 1,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'OVR',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                                color: textS,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'POT ${prospect.potentialRating}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Sección de progreso
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Título de progreso
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.show_chart, size: 14, color: textS),
                          const SizedBox(width: 4),
                          Text(
                            'Progreso de Desarrollo',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: textS,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${prospect.promotionReadyPct}%',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: canPromote ? Colors.green : textP,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Barra de progreso mejorada
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: prospect.promotionReadyPct.toDouble() / 100,
                          backgroundColor: chipBg,
                          valueColor: AlwaysStoppedAnimation(
                            canPromote ? Colors.green : primary,
                          ),
                          minHeight: 10,
                        ),
                      ),
                      // Marcador del 80%.
                      // FIX-AUDIT-B9: posición relativa al ancho REAL de la
                      // barra (LayoutBuilder). Antes: screenWidth*0.8-60, que
                      // en pantallas anchas dejaba la marca fuera de la barra.
                      Positioned.fill(
                        child: LayoutBuilder(
                          builder: (ctx, constraints) => Stack(
                            children: [
                              Positioned(
                                left: constraints.maxWidth * 0.8,
                                top: 0,
                                bottom: 0,
                                child: Container(
                                  width: 2,
                                  color: Colors.white.withValues(alpha: 0.3),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Estadísticas rápidas
                  Row(
                    children: [
                      _buildQuickStat(
                        Icons.speed,
                        'Desarrollo',
                        prospect.developmentSpeed != null
                            ? '${prospect.developmentSpeed}x'
                            : 'Normal',
                        AppColors.blue,
                      ),
                      const SizedBox(width: 12),
                      _buildQuickStat(
                        Icons.access_time,
                        'Tiempo',
                        '${prospect.yearsInAcademy} años',
                        AppColors.accent,
                      ),
                      const Spacer(),
                      if (canPromote)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: Colors.green.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.check_circle,
                                color: Colors.green,
                                size: 14,
                              ),
                              const SizedBox(width: 4),
                              const Text(
                                'LISTO',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.green,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Botones de acción
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: canPromote
                              ? () =>
                                    _promoteProspect(context, prospect, player)
                              : null,
                          icon: Icon(
                            canPromote ? Icons.arrow_upward : Icons.lock,
                            size: 16,
                          ),
                          label: Text(canPromote ? 'Promocionar' : 'No listo'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: canPromote ? Colors.green : chipBg,
                            foregroundColor: canPromote ? Colors.white : textS,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                            elevation: canPromote ? 2 : 0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              _showProspectActions(context, prospect, player),
                          icon: const Icon(Icons.settings, size: 16),
                          label: const Text('Opciones'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: textP,
                            side: BorderSide(color: borderCol),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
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

  Widget _buildQuickStat(
    IconData icon,
    String label,
    String value,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 9, color: AppColors.textS(context)),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _promoteProspect(
    BuildContext context,
    db.YouthProspect prospect,
    db.Player player,
  ) async {
    debugPrint('🔍 _promoteProspect llamado para: ${player.name}');

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Promocionar a primer equipo'),
        content: Text(
          '¿Promocionar a ${player.name} al primer equipo?\n\n'
          'Rating: ${prospect.currentRating}\n'
          'Potencial: ${prospect.potentialRating}\n\n'
          'Se le asignará salario y valor de mercado.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              debugPrint('❌ Promoción cancelada');
              Navigator.pop(context, false);
            },
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              debugPrint('✅ Promoción confirmada');
              Navigator.pop(context, true);
            },
            child: const Text('Promocionar'),
          ),
        ],
      ),
    );

    debugPrint(
      '📝 Resultado confirmación: $confirm, mounted: ${context.mounted}',
    );

    if (confirm != true || !context.mounted) return;

    try {
      debugPrint('⬆️ Procesando promoción...');
      final dataManager = DataManagerProvider.of(context);
      final manager = YouthAcademyManager(
        prospectsRepo: dataManager.youthProspectsRepository,
        playerRepo: dataManager.playerRepository,
        facilitiesRepo: dataManager.facilitiesRepository,
        gameStateRepo: dataManager.gameStateRepository,
      );

      await manager.promoteToFirstTeam(prospect.id);
      debugPrint('✅ Prospecto promocionado al primer equipo');

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ ${player.name} promocionado al primer equipo'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      debugPrint('✅ Promoción completada exitosamente');
    } catch (e, stack) {
      debugPrint('❌ Error en promoción: $e');
      debugPrint('📚 Stack: $stack');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _showProspectActions(
    BuildContext context,
    db.YouthProspect prospect,
    db.Player player,
  ) async {
    // Capturamos el context de la pantalla ANTES del builder de la sheet,
    // ya que el parámetro (sheetCtx) sombrearía el context externo y
    // quedaría unmounted al cerrar la sheet.
    final screenCtx = context;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 8, bottom: 16),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.div(sheetCtx),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline, color: AppColors.blue),
              title: const Text('Ver Detalles'),
              subtitle: const Text('Estadísticas completas'),
              onTap: () async {
                Navigator.pop(sheetCtx);
                await Future.delayed(const Duration(milliseconds: 100));
                if (screenCtx.mounted) {
                  _showProspectDetails(screenCtx, prospect, player);
                }
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.fitness_center,
                color: AppColors.primary,
              ),
              title: const Text('Entrenar'),
              subtitle: const Text('Mejorar habilidades específicas'),
              onTap: () async {
                Navigator.pop(sheetCtx);
                await Future.delayed(const Duration(milliseconds: 100));
                if (screenCtx.mounted) {
                  _showTrainingOptions(screenCtx, prospect, player);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.attach_money, color: Colors.amber),
              title: const Text('Vender'),
              subtitle: const Text('Obtener transferencia'),
              onTap: () async {
                Navigator.pop(sheetCtx);
                await Future.delayed(const Duration(milliseconds: 100));
                if (screenCtx.mounted) {
                  _sellProspect(screenCtx, prospect, player);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('Liberar'),
              subtitle: const Text('Sin compensación'),
              onTap: () async {
                Navigator.pop(sheetCtx);
                await Future.delayed(const Duration(milliseconds: 100));
                if (screenCtx.mounted) {
                  _releaseProspect(screenCtx, prospect, player);
                }
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _showProspectDetails(
    BuildContext context,
    db.YouthProspect prospect,
    db.Player player,
  ) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, controller) => Container(
          decoration: BoxDecoration(
            color: AppColors.surface(context),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.all(20),
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.div(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // Header
              Row(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.primary, width: 3),
                      color: const Color(0xFFE5E7EB),
                    ),
                    child: ClipOval(
                      child: (player.imagePath?.isNotEmpty ?? false)
                          ? Image.network(
                              player.imagePath!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.person,
                                size: 40,
                                color: Colors.grey,
                              ),
                            )
                          : const Icon(
                              Icons.person,
                              size: 40,
                              color: Colors.grey,
                            ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          player.name,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textP(context),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            _buildInfoChip(
                              '${player.age} años',
                              Icons.cake,
                              AppColors.blue,
                            ),
                            const SizedBox(width: 8),
                            _buildInfoChip(
                              player.position,
                              Icons.sports_soccer,
                              AppColors.primary,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              // Rating cards
              Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      'ACTUAL',
                      '${prospect.currentRating}',
                      AppColors.primary,
                      Icons.stars,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildStatCard(
                      'POTENCIAL',
                      '${prospect.potentialRating}',
                      AppColors.accent,
                      Icons.trending_up,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildStatCard(
                      'SCOUT',
                      '${prospect.scoutRating ?? 60}',
                      Colors.amber,
                      Icons.search,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              // Progress
              _buildSectionTitle('Progreso de Desarrollo', Icons.show_chart),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.background(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.div(context)),
                ),
                child: Column(
                  children: [
                    _buildProgressRow(
                      'Listo para Promoción',
                      prospect.promotionReadyPct,
                      Colors.green,
                    ),
                    const SizedBox(height: 12),
                    _buildProgressRow(
                      'Desarrollo Físico',
                      ((prospect.currentRating / prospect.potentialRating) *
                              100)
                          .round(),
                      AppColors.blue,
                    ),
                    const SizedBox(height: 12),
                    _buildProgressRow(
                      'Adaptación Táctica',
                      (60 + (prospect.currentRating - 50) * 2).clamp(0, 100).toInt(),
                      AppColors.primary,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Attributes
              _buildSectionTitle('Atributos del Jugador', Icons.person),
              const SizedBox(height: 12),
              _buildAttributesGrid(player),
              const SizedBox(height: 24),
              // Development Info
              _buildSectionTitle(
                'Información de Desarrollo',
                Icons.info_outline,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.background(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.div(context)),
                ),
                child: Column(
                  children: [
                    _buildInfoRow('Edad de ingreso', '${player.age - 2} años'),
                    const Divider(height: 16),
                    _buildInfoRow(
                      'Tiempo en cantera',
                      '${(prospect.promotionReadyPct / 20).ceil()} meses',
                    ),
                    const Divider(height: 16),
                    _buildInfoRow(
                      'Mejora total',
                      '+${(prospect.currentRating - (prospect.potentialRating * 0.65).round()).clamp(0, 99)} pts',
                    ),
                    const Divider(height: 16),
                    _buildInfoRow(
                      'Estado',
                      prospect.promotionReadyPct >= 80
                          ? 'Listo para promoción'
                          : 'En desarrollo',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Action buttons
              Row(
                children: [
                  if (prospect.promotionReadyPct >= 80)
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          final parentCtx = context;
                          Navigator.pop(context);
                          _promoteProspect(parentCtx, prospect, player);
                        },
                        icon: const Icon(Icons.arrow_upward),
                        label: const Text('Promocionar'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoChip(String label, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    String label,
    String value,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppColors.textS(context),
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primary, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textP(context),
          ),
        ),
      ],
    );
  }

  Widget _buildProgressRow(String label, int value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 12, color: AppColors.textS(context)),
            ),
            Text(
              '$value%',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textP(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: value / 100,
            backgroundColor: AppColors.surface2(context),
            valueColor: AlwaysStoppedAnimation(color),
            minHeight: 8,
          ),
        ),
      ],
    );
  }

  Widget _buildAttributesGrid(db.Player player) {
    // Usar el rating como base para estimaciones
    final baseSkill = player.rating;
    final variance = 5;

    final attributes = [
      {
        'label': 'Ritmo',
        'value': baseSkill + (player.age < 20 ? variance : -variance),
      },
      {'label': 'Disparo', 'value': baseSkill - 2},
      {'label': 'Pase', 'value': baseSkill + 1},
      {'label': 'Regate', 'value': baseSkill},
      {'label': 'Defensa', 'value': baseSkill - 3},
      {'label': 'Físico', 'value': baseSkill - 1},
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: attributes.length,
      itemBuilder: (context, index) {
        final attr = attributes[index];
        final value = attr['value'] as int;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.background(context),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.div(context)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                attr['label'] as String,
                style: TextStyle(fontSize: 12, color: AppColors.textS(context)),
              ),
              Text(
                '$value',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 13, color: AppColors.textS(context)),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textP(context),
          ),
        ),
      ],
    );
  }

  Future<void> _showTrainingOptions(
    BuildContext context,
    db.YouthProspect prospect,
    db.Player player,
  ) async {
    final trainingTypes = [
      {
        'name': 'Entrenamiento Físico',
        'icon': Icons.fitness_center,
        'color': AppColors.blue,
        'description': 'Mejora velocidad y resistencia',
        'focus': 'physical',
      },
      {
        'name': 'Técnica Individual',
        'icon': Icons.sports_soccer,
        'color': AppColors.primary,
        'description': 'Mejora regate y control',
        'focus': 'technical',
      },
      {
        'name': 'Táctica',
        'icon': Icons.psychology,
        'color': AppColors.accent,
        'description': 'Mejora visión y posicionamiento',
        'focus': 'tactical',
      },
      {
        'name': 'Finalización',
        'icon': Icons.gps_fixed,
        'color': Colors.amber,
        'description': 'Mejora disparo y definición',
        'focus': 'finishing',
      },
    ];

    final screenCtx = context;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 8, bottom: 16),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.div(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Entrenamiento para ${player.name}',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textP(context),
                ),
              ),
            ),
            const SizedBox(height: 16),
            ...trainingTypes.map((type) {
              return ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: (type['color'] as Color).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    type['icon'] as IconData,
                    color: type['color'] as Color,
                  ),
                ),
                title: Text(type['name'] as String),
                subtitle: Text(type['description'] as String),
                onTap: () async {
                  Navigator.pop(context);
                  await Future.delayed(const Duration(milliseconds: 100));
                  if (screenCtx.mounted) {
                    _applyTraining(
                      screenCtx,
                      prospect,
                      player,
                      type['focus'] as String,
                      type['name'] as String,
                    );
                  }
                },
              );
            }),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _applyTraining(
    BuildContext context,
    db.YouthProspect prospect,
    db.Player player,
    String focus,
    String trainingName,
  ) async {
    // TRAINING-GUARD-FIX: reentrancia bloqueada ANTES del primer await.
    if (_trainingInProgress) return;
    _trainingInProgress = true;
    try {
      await _applyTrainingInner(context, prospect, player, focus, trainingName);
    } finally {
      _trainingInProgress = false;
    }
  }

  Future<void> _applyTrainingInner(
    BuildContext context,
    db.YouthProspect prospect,
    db.Player player,
    String focus,
    String trainingName,
  ) async {
    debugPrint('🎯 _applyTraining llamado: $trainingName para ${player.name}');

    // STALE-SNAPSHOT-FIX: releer el prospecto de BD. El objeto capturado en
    // el builder puede estar desfasado; dos sesiones seguidas partían del
    // mismo base y la segunda pisaba el progreso de la primera.
    final dmForFresh = DataManagerProvider.of(context);
    final freshProspect = await dmForFresh.youthProspectsRepository
        .getYouthProspect(prospect.id);
    if (freshProspect != null) prospect = freshProspect;

    final random = Random();

    // Bonus base según tipo de entrenamiento
    const baseBonuses = {
      'physical': 5,
      'technical': 7,
      'tactical': 6,
      'finishing': 8,
    };

    // Afinidad posición–entrenamiento: +3% si coincide
    const positionAffinities = {
      'GK': ['physical', 'tactical'],
      'CB': ['physical', 'tactical'],
      'LB': ['physical', 'technical'],
      'RB': ['physical', 'technical'],
      'LWB': ['physical', 'technical'],
      'RWB': ['physical', 'technical'],
      'CDM': ['physical', 'tactical'],
      'CM': ['technical', 'tactical'],
      'CAM': ['technical', 'finishing'],
      'LM': ['technical', 'finishing'],
      'RM': ['technical', 'finishing'],
      'LW': ['technical', 'finishing'],
      'RW': ['technical', 'finishing'],
      'ST': ['finishing', 'physical'],
      'CF': ['finishing', 'technical'],
    };

    final affinities = positionAffinities[player.position] ?? ['tactical'];
    final hasAffinity = affinities.contains(focus);
    final affinityBonus = hasAffinity ? 3 : 0;

    // Varianza aleatoria: -1 a +2
    final variance = random.nextInt(4) - 1;

    final totalProgressBonus =
        (baseBonuses[focus] ?? 5) + affinityBonus + variance;
    final newProgress = (prospect.promotionReadyPct + totalProgressBonus)
        .clamp(0, 100)
        .toInt();

    // Bonus de rating: entrenamiento técnico/finalización tiene chance de subir rating
    int ratingBoost = 0;
    if (focus == 'technical' && random.nextDouble() < 0.40) ratingBoost = 1;
    if (focus == 'finishing' && random.nextDouble() < 0.30) ratingBoost = 1;
    final newRating = (prospect.currentRating + ratingBoost)
        .clamp(0, prospect.potentialRating)
        .toInt();

    final affinityMsg = hasAffinity ? ' ¡Afinidad de posición! (+3%)' : '';
    final ratingMsg = ratingBoost > 0 ? ' · Rating +1' : '';

    debugPrint(
      '📈 Progreso: ${prospect.promotionReadyPct}% → $newProgress% | Rating: ${prospect.currentRating} → $newRating',
    );

    // CLU-10-FIX: entrenar prospectos cuesta €1M por sesión — antes era
    // GRATIS e ilimitado (spam de +4..+13% hasta el 100% y +1 de rating con
    // 30-40% de probabilidad → exploit de promoción instantánea).
    const trainingCostMillions = 1;
    final dataManager = dmForFresh;
    final gs = await dataManager.gameStateRepository.getGameState();
    if (!context.mounted) return;
    if (gs == null || gs.fundsMillions < trainingCostMillions) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Fondos insuficientes para entrenar (€1M por sesión).'),
          backgroundColor: AppColors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // TRAINING-PERSIST-FIRST-FIX + CHARGE-LAST: persistir PRIMERO y cobrar
    // AL FINAL. Antes el cargo iba antes de las escrituras sin reembolso:
    // si la persistencia fallaba, pagabas €1M sin efecto. Ahora, si falla
    // la escritura NO se cobra; si falla el cobro (atómico), la sesión salió
    // gratis — nunca pagar-sin-efecto.
    try {
      await dataManager.youthProspectsRepository.updateYouthProspect(
        prospect.id,
        promotionReadyPct: newProgress,
        currentRating: newRating,
      );
      if (ratingBoost > 0) {
        await dataManager.playerRepository.updatePlayer(
          prospect.playerId,
          rating: newRating,
        );
      }
      // FIX-AUDIT-A2e: delta atómico bajo lock.
      await dataManager.gameStateRepository.adjustFunds(-trainingCostMillions);
      debugPrint('✅ Entrenamiento aplicado exitosamente');

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '🎯 $trainingName: +$totalProgressBonus% progreso$affinityMsg$ratingMsg',
          ),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e, stack) {
      debugPrint('❌ Error actualizando progreso: $e');
      debugPrint('📚 Stack: $stack');
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '❌ El entrenamiento no pudo aplicarse: $e',
          ),
          backgroundColor: AppColors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _sellProspect(
    BuildContext context,
    db.YouthProspect prospect,
    db.Player player,
  ) async {
    final age = player.age;
    final developmentPct = prospect.promotionReadyPct;

    // Calcular valor de mercado base (misma lógica que el manager)
    final baseValue = prospect.potentialRating * 80000;
    final scoutBonus = (prospect.scoutRating ?? 60) / 60.0;
    double penaltyMultiplier = 1.0;
    if (developmentPct < 20) {
      penaltyMultiplier = age < 18 ? 0.04 : (age == 18 ? 0.07 : 0.10);
    } else if (developmentPct < 60) {
      penaltyMultiplier = 0.50 + (developmentPct - 20) / 100;
    } else if (developmentPct < 80) {
      penaltyMultiplier = 0.75 + (developmentPct - 60) / 80;
    }
    final marketValue = ((baseValue * scoutBonus) * penaltyMultiplier).round();

    if (marketValue < 100000) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '❌ Ningún club muestra interés. Desarrolla más al prospecto primero.',
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final offers = _generateClubOffers(developmentPct, marketValue);
    if (!context.mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _buildTransferOffersSheet(
        context,
        sheetCtx,
        prospect,
        player,
        offers,
        developmentPct,
      ),
    );
  }

  /// Genera 3 ofertas de clubes según el nivel de desarrollo.
  /// Cuanto más desarrollado, más grandes los clubes y mejores precios.
  List<Map<String, dynamic>> _generateClubOffers(
    int developmentPct,
    int marketValue,
  ) {
    const lowClubs = [
      {'name': 'SC Paderborn', 'league': '2. Bundesliga', 'flag': '🇩🇪'},
      {'name': 'Leganés', 'league': '2ª División', 'flag': '🇪🇸'},
      {
        'name': 'Luton Town',
        'league': 'Championship',
        'flag': '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
      },
      {'name': 'Cagliari', 'league': 'Serie A', 'flag': '🇮🇹'},
      {'name': 'Burgos CF', 'league': '2ª División', 'flag': '🇪🇸'},
      {'name': 'Almería', 'league': '2ª División', 'flag': '🇪🇸'},
      {'name': 'FC Groningen', 'league': 'Eredivisie', 'flag': '🇳🇱'},
    ];
    const midClubs = [
      {'name': 'Celta Vigo', 'league': 'La Liga', 'flag': '🇪🇸'},
      {'name': 'VfB Stuttgart', 'league': 'Bundesliga', 'flag': '🇩🇪'},
      {'name': 'FC Utrecht', 'league': 'Eredivisie', 'flag': '🇳🇱'},
      {'name': 'Osasuna', 'league': 'La Liga', 'flag': '🇪🇸'},
      {'name': 'FC St. Pauli', 'league': 'Bundesliga', 'flag': '🇩🇪'},
      {'name': 'Udinese', 'league': 'Serie A', 'flag': '🇮🇹'},
      {
        'name': 'Stoke City',
        'league': 'Championship',
        'flag': '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
      },
    ];
    const highClubs = [
      {'name': 'Real Betis', 'league': 'La Liga', 'flag': '🇪🇸'},
      {'name': 'Athletic Club', 'league': 'La Liga', 'flag': '🇪🇸'},
      {'name': 'SC Freiburg', 'league': 'Bundesliga', 'flag': '🇩🇪'},
      {
        'name': 'Brighton & Hove',
        'league': 'Premier League',
        'flag': '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
      },
      {'name': 'Real Sociedad', 'league': 'La Liga', 'flag': '🇪🇸'},
      {'name': 'Feyenoord', 'league': 'Eredivisie', 'flag': '🇳🇱'},
      {'name': 'Atalanta', 'league': 'Serie A', 'flag': '🇮🇹'},
    ];
    const eliteClubs = [
      {'name': 'Bayer Leverkusen', 'league': 'Bundesliga', 'flag': '🇩🇪'},
      {'name': 'Sevilla FC', 'league': 'La Liga', 'flag': '🇪🇸'},
      {
        'name': 'Aston Villa',
        'league': 'Premier League',
        'flag': '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
      },
      {'name': 'RB Leipzig', 'league': 'Bundesliga', 'flag': '🇩🇪'},
      {'name': 'AS Monaco', 'league': 'Ligue 1', 'flag': '🇫🇷'},
      {'name': 'Napoli', 'league': 'Serie A', 'flag': '🇮🇹'},
      {'name': 'PSV Eindhoven', 'league': 'Eredivisie', 'flag': '🇳🇱'},
    ];

    final List<Map<String, Object>> pool;
    if (developmentPct < 30) {
      pool = [...lowClubs];
    } else if (developmentPct < 60) {
      pool = [...lowClubs.take(3), ...midClubs];
    } else if (developmentPct < 80) {
      pool = [...midClubs.take(2), ...highClubs];
    } else {
      pool = [...highClubs.take(2), ...eliteClubs];
    }

    final random = Random();
    final shuffled = List.of(pool)..shuffle(random);
    final selected = shuffled.take(3).toList();

    // Tres niveles de oferta: baja, media y premium (asignados aleatoriamente)
    final multipliers = [
      0.78 + random.nextDouble() * 0.10, // 78–88%  (oferta baja)
      0.92 + random.nextDouble() * 0.10, // 92–102% (oferta media)
      1.06 + random.nextDouble() * 0.14, // 106–120% (oferta premium)
    ]..shuffle(random);

    final offers = <Map<String, dynamic>>[];
    for (var i = 0; i < selected.length; i++) {
      offers.add({
        'name': selected[i]['name'],
        'league': selected[i]['league'],
        'flag': selected[i]['flag'],
        'offer': (marketValue * multipliers[i]).round(),
      });
    }
    offers.sort((a, b) => (b['offer'] as int).compareTo(a['offer'] as int));
    return offers;
  }

  Widget _buildTransferOffersSheet(
    BuildContext screenCtx,
    BuildContext sheetCtx,
    db.YouthProspect prospect,
    db.Player player,
    List<Map<String, dynamic>> offers,
    int developmentPct,
  ) {
    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.45,
      maxChildSize: 0.88,
      builder: (_, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: AppColors.surface(screenCtx),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 20),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.div(screenCtx),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              'Ofertas por ${player.name}',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textP(screenCtx),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Desarrollo: $developmentPct%  ·  Potencial: ${prospect.potentialRating}  ·  ${player.age} años',
              style: TextStyle(fontSize: 13, color: AppColors.textS(screenCtx)),
            ),
            if (developmentPct < 50) ...[
              const SizedBox(height: 6),
              Text(
                '💡 Desarrolla más al prospecto para atraer clubes más grandes',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.amber.shade700,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            const SizedBox(height: 20),
            ...offers.asMap().entries.map((e) {
              final isBest = e.key == 0;
              final offerM = (e.value['offer'] as int) / 1000000;
              return _buildClubOfferTile(
                screenCtx,
                sheetCtx,
                prospect,
                player,
                e.value,
                offerM,
                isBest,
              );
            }),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.pop(sheetCtx),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textS(screenCtx),
                side: BorderSide(color: AppColors.div(screenCtx)),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('Rechazar todas las ofertas'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClubOfferTile(
    BuildContext screenCtx,
    BuildContext sheetCtx,
    db.YouthProspect prospect,
    db.Player player,
    Map<String, dynamic> club,
    double offerM,
    bool isBest,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.background(screenCtx),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isBest
              ? AppColors.primary.withValues(alpha: 0.6)
              : AppColors.div(screenCtx),
          width: isBest ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Text(club['flag'] as String, style: const TextStyle(fontSize: 30)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          club['name'] as String,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: AppColors.textP(screenCtx),
                          ),
                        ),
                      ),
                      if (isBest)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'MEJOR',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    club['league'] as String,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textS(screenCtx),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '€${offerM.toStringAsFixed(1)}M',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: isBest
                        ? AppColors.primary
                        : AppColors.textP(screenCtx),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 32,
                  child: ElevatedButton(
                    onPressed: () => _acceptClubOffer(
                      screenCtx,
                      sheetCtx,
                      prospect,
                      player,
                      club,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isBest
                          ? AppColors.primary
                          : Colors.grey.shade600,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    child: const Text('Aceptar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _acceptClubOffer(
    BuildContext screenCtx,
    BuildContext sheetCtx,
    db.YouthProspect prospect,
    db.Player player,
    Map<String, dynamic> club,
  ) async {
    // F3-14-FIX: sin este guard, un doble-tap en "Aceptar" ejecutaba la venta
    // DOS veces: doble ingreso de fondos, doble transacción y el segundo
    // sellProspect fallando con error. El flag se marca ANTES del primer
    // await para que el segundo tap se descarte.
    if (_acceptingOffer) return;
    _acceptingOffer = true;
    try {
      final offerAmount = club['offer'] as int;
      Navigator.pop(sheetCtx);
      if (!screenCtx.mounted) return;

      try {
        final dataManager = DataManagerProvider.of(screenCtx);
        final manager = YouthAcademyManager(
          prospectsRepo: dataManager.youthProspectsRepository,
          playerRepo: dataManager.playerRepository,
          facilitiesRepo: dataManager.facilitiesRepository,
          gameStateRepo: dataManager.gameStateRepository,
        );

        // FIN-02-FIX: la venta debe pagarla un club REAL. Antes se acreditaban
        // los fondos sin debitar el presupuesto de ningún club (las "ofertas"
        // eran nombres hardcodeados) → el usuario imprimía dinero infinito
        // (ojeo 1-2M → venta 3-11M a un club inexistente).
        final offerMillions = ((offerAmount + 999999) ~/ 1000000);
        final allTeams = await dataManager.teamRepository.getAllTeamsAsList();
        final userGs =
            await dataManager.gameStateRepository.getGameState();
        final userTeamId = userGs?.teamId;
        final solventTeams = allTeams
            .where(
              (t) =>
                  t.id != 'free_agent' &&
                  t.id != userTeamId &&
                  t.budgetMillions >= offerMillions,
            )
            .toList();
        if (solventTeams.isEmpty) {
          if (screenCtx.mounted) {
            ScaffoldMessenger.of(screenCtx).showSnackBar(
              SnackBar(
                content: Text(
                  'Ningún club tiene presupuesto suficiente para fichar a '
                  '${player.name} (${offerMillions}M).',
                ),
                backgroundColor: Colors.orange,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          return;
        }
        final buyer = solventTeams[Random().nextInt(solventTeams.length)];
        // BUYER-REFUND-FIX: si algo falla DESPUÉS de debitar al comprador
        // (sellProspect/acreditación), se reembolsa su presupuesto: antes el
        // club pagaba y la venta podía quedar a medias sin compensación.
        await dataManager.teamRepository.adjustTeamBudget(
          buyer.id,
          -offerMillions,
        );

        try {
          await manager.sellProspect(prospect.id, fixedPrice: offerAmount);

          final gameState =
              await dataManager.gameStateRepository.getGameState();
          if (gameState != null) {
            // H3-FIX: antes `offerAmount ~/ 1000000` truncaba: ventas de
            // canterano < €1M acreditaban +0 mientras la transacción registraba
            // el importe (log y fondos divergían). Se redondea hacia arriba al
            // millón para no perder dinero.
            final fundsToAdd = ((offerAmount + 999999) ~/ 1000000);
            // FIX-AUDIT-A2f: delta atómico bajo lock (antes absoluto desde un
            // snapshot re-leído tras varios awaits de venta → lost update).
            await dataManager.gameStateRepository.adjustFunds(fundsToAdd);

            // CLU-12-FIX: registrar el MISMO importe acreditado (fundsToAdd,
            // ceil al millón) — antes la transacción usaba el fraccionario
            // (0.8M) mientras el saldo subía 1M → histórico y fondos divergían.
            await dataManager.transactionRepository.createTransaction(
              type: 'income',
              category: 'transfer_income',
              amount: fundsToAdd.toDouble(),
              // BUYER-NAME-FIX: nombre del club REAL que paga, no el
              // placeholder hardcodeado de la tarjeta de oferta.
              description:
                  'Venta de canterano ${player.name} a ${buyer.name}',
            );
          }
        } catch (_) {
          // Reembolso al comprador: la venta no se completó.
          await dataManager.teamRepository.adjustTeamBudget(
            buyer.id,
            offerMillions,
          );
          rethrow;
        }

        if (screenCtx.mounted) {
          ScaffoldMessenger.of(screenCtx).showSnackBar(
            SnackBar(
              content: Text(
                // CLU-12-FIX + BUYER-NAME-FIX: importe real (ceil) y club real.
                '✅ ${player.name} vendido a ${buyer.name} por €${((offerAmount + 999999) ~/ 1000000)}M',
              ),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (screenCtx.mounted) {
          ScaffoldMessenger.of(screenCtx).showSnackBar(
            SnackBar(
              content: Text('❌ Error: $e'),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } finally {
      _acceptingOffer = false;
    }
  }

  Future<void> _releaseProspect(
    BuildContext context,
    db.YouthProspect prospect,
    db.Player player,
  ) async {
    debugPrint('🔍 _releaseProspect llamado para: ${player.name}');

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Liberar prospecto'),
        content: Text(
          '¿Liberar a ${player.name}?\n\n'
          'No recibirás compensación.\n'
          'Se eliminará de la cantera.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              debugPrint('❌ Liberación cancelada');
              Navigator.pop(context, false);
            },
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              debugPrint('✅ Liberación confirmada');
              Navigator.pop(context, true);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Liberar'),
          ),
        ],
      ),
    );

    debugPrint(
      '📝 Resultado confirmación: $confirm, mounted: ${context.mounted}',
    );

    if (confirm != true || !context.mounted) return;

    try {
      debugPrint('🗑️ Procesando liberación...');
      final dataManager = DataManagerProvider.of(context);
      final manager = YouthAcademyManager(
        prospectsRepo: dataManager.youthProspectsRepository,
        playerRepo: dataManager.playerRepository,
        facilitiesRepo: dataManager.facilitiesRepository,
        gameStateRepo: dataManager.gameStateRepository,
      );

      await manager.releaseProspect(prospect.id);
      debugPrint('✅ Prospecto liberado de la base de datos');

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${player.name} liberado'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      debugPrint('✅ Liberación completada exitosamente');
    } catch (e, stack) {
      debugPrint('❌ Error en liberación: $e');
      debugPrint('📚 Stack: $stack');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _buildSummaryCard(
    BuildContext context,
    Color surf,
    Color borderCol,
    Color textS,
    Color textP,
    Color primary,
    int prospectsCount,
    int academyLevel,
  ) {
    final capacityPct = (prospectsCount / 30 * 100).round();
    final capacityColor = capacityPct > 80
        ? Colors.red
        : capacityPct > 60
        ? Colors.amber
        : AppColors.green;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [surf, primary.withValues(alpha: 0.03)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primary.withValues(alpha: 0.3), width: 2),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: 0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Row(
            children: [
              // Icono de cantera destacado
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.blue,
                      AppColors.blue.withValues(alpha: 0.7),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.blue.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.school_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ACADEMIA JUVENIL',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: textS,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          '$prospectsCount',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: textP,
                            height: 1,
                          ),
                        ),
                        Text(
                          ' / 30',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: textS,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: capacityColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '$capacityPct%',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: capacityColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Prospectos activos',
                      style: TextStyle(fontSize: 11, color: textS),
                    ),
                  ],
                ),
              ),
              // Nivel de cantera con estrellas mejorado
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.military_tech,
                      color: Colors.amber,
                      size: 24,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'NIVEL',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: textS,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(5, (i) {
                        final filled = i < academyLevel;
                        return Icon(
                          filled ? Icons.star : Icons.star_border,
                          color: filled
                              ? Colors.amber
                              : textS.withValues(alpha: 0.3),
                          size: 14,
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Estadísticas adicionales
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.background(context).withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderCol.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _buildMiniStat(
                    Icons.trending_up,
                    'Nivel $academyLevel',
                    'Calidad',
                    Colors.amber,
                  ),
                ),
                Container(width: 1, height: 30, color: borderCol),
                Expanded(
                  child: _buildMiniStat(
                    Icons.group,
                    '$prospectsCount',
                    'Talentos',
                    AppColors.blue,
                  ),
                ),
                Container(width: 1, height: 30, color: borderCol),
                Expanded(
                  child: _buildMiniStat(
                    Icons.space_dashboard,
                    '${30 - prospectsCount}',
                    'Espacios',
                    capacityPct > 80 ? Colors.red : AppColors.green,
                  ),
                ),
              ],
            ),
          ),
          if (academyLevel < 5) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _upgradeAcademy(context),
                icon: const Icon(Icons.upgrade, size: 18),
                label: Text(
                  'Mejorar al nivel ${academyLevel + 1}  (€${[8, 15, 25, 40][academyLevel - 1]}M)',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.check_circle, size: 18, color: Colors.green),
                  const SizedBox(width: 8),
                  Text(
                    '¡Academia de élite mundial!',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.green,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMiniStat(
    IconData icon,
    String value,
    String label,
    Color color,
  ) {
    return Column(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: color,
            height: 1,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(fontSize: 10, color: AppColors.textS(context)),
        ),
      ],
    );
  }
}
