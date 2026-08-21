import 'package:flutter/material.dart';
import '../../core/services/game_clock.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/position_helper.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../../models/transfer_type.dart';
import 'transfer_negotiation_screen.dart';

/// Pantalla de detalle de jugador en el mercado
/// Muestra información completa y las opciones de contratación disponibles
class PlayerMarketDetailScreen extends StatefulWidget {
  final db.Player player;

  const PlayerMarketDetailScreen({super.key, required this.player});

  @override
  State<PlayerMarketDetailScreen> createState() =>
      _PlayerMarketDetailScreenState();
}

class _PlayerMarketDetailScreenState extends State<PlayerMarketDetailScreen> {
  bool _isLoading = false;
  String? _teamName;
  bool _teamNameLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_teamNameLoaded) {
      _teamNameLoaded = true;
      _loadTeamName();
    }
  }

  Future<void> _loadTeamName() async {
    final teamId = widget.player.teamId;
    if (teamId.isEmpty || teamId == 'free_agent') return;
    final dm = DataManagerProvider.of(context);
    final team = await dm.teamRepository.getTeam(teamId);
    if (mounted && team != null) {
      setState(() => _teamName = team.name);
    }
  }

  // Calcula el valor de mercado del jugador en MILLONES de euros
  int _calculateMarketValue() {
    // Usar el valor almacenado en la BD (en euros)
    final storedMv = widget.player.marketValue;
    if (storedMv > 0) {
      return (storedMv / 1000000).round().clamp(1, 999);
    }
    // Fallback basado en rating si no hay valor en BD
    final rating = widget.player.rating;
    final age = widget.player.age;
    if (rating >= 90) return 120;
    if (rating >= 87) return 90;
    if (rating >= 85) return 65;
    if (rating >= 82) return 45;
    if (rating >= 80) return 30;
    if (rating >= 77) return 18;
    if (rating >= 75) return 12;
    if (rating >= 72) return 7;
    if (rating >= 70) return 4;
    if (rating >= 65) return 2;
    if (age <= 21) return 1;
    return 1;
  }

  // Determina si el jugador es agente libre
  bool _isFreeAgent() {
    // MER-09-FIX: solo por teamId. El contrato expirado NO debe decidirse con
    // el reloj real (el juego avanza por temporadas simuladas): los vencidos
    // se convierten en 'free_agent' en el fin de temporada (processExpired-
    // Contracts, ENG-06). Antes, un jugador con endDate pasado según la fecha
    // REAL se mostraba con precio en la lista y GRATIS en el detalle.
    return widget.player.teamId == 'free_agent' ||
        widget.player.teamId.isEmpty;
  }

  // Determina si el club está dispuesto a prestar (basado en edad y rating)
  bool _isLoanAvailable() {
    if (_isFreeAgent()) return false;
    // Los clubes suelen prestar jugadores jóvenes o menos importantes
    return widget.player.age <= 24 || widget.player.rating <= 75;
  }

  // Determina si tiene cláusula de rescisión
  bool _hasReleaseClause() {
    if (_isFreeAgent()) return false;
    // Por simplicidad, asumimos que jugadores top tienen cláusula
    return widget.player.rating >= 80 && widget.player.age <= 28;
  }

  int? _getReleaseClauseAmount() {
    if (!_hasReleaseClause()) return null;
    // MER-10-FIX: usar la cláusula REAL de la BD si existe (el detalle de
    // plantilla la muestra); solo calcular el fallback (1.5×valor) si no hay.
    final stored = widget.player.releaseClause;
    if (stored != null && stored > 0) {
      return (stored / 1000000).round();
    }
    return (_calculateMarketValue() * 1.5).round();
  }

  // MER-02-FIX: misma regla de ventana que market_screen (verano GW 1-8,
  // invierno GW 22-26). Antes comprar/negociar/prestar desde el detalle
  // funcionaba con la ventana cerrada.
  bool _isTransferWindowOpen(int? currentGameweek) {
    if (currentGameweek == null) return false;
    return (currentGameweek >= 1 && currentGameweek <= 8) ||
        (currentGameweek >= 22 && currentGameweek <= 26);
  }

  void _showTransferWindowClosed() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('El mercado de transferencias está cerrado.'),
        backgroundColor: AppColors.red,
      ),
    );
  }

  // Navega a la pantalla de negociación
  Future<void> _navigateToNegotiation(TransferType type) async {
    // Compra directa y cláusula de rescisión = compra INSTANTÁNEA.
    // Antes creaban una oferta 'outgoing' con espera de 3-5 partidos,
    // igual que negociar: el precio fijo no se cobraba al instante.
    if (type == TransferType.directPurchase ||
        type == TransferType.releaseClause) {
      await _buyPlayerInstant(type);
      return;
    }

    // MER-02-FIX: respetar la ventana de transferencias en negociar/préstamo/
    // agente libre (antes solo se bloqueaba en market_screen).
    final dm = DataManagerProvider.of(context);
    final gs = await dm.gameStateRepository.getGameState();
    if (!mounted) return;
    if (!_isTransferWindowOpen(gs?.currentGameweek)) {
      _showTransferWindowClosed();
      return;
    }

    setState(() => _isLoading = true);

    // _calculateMarketValue retorna millones, multiplica por 1M para pasar en euros
    int basePrice = _calculateMarketValue() * 1000000;

    if (type == TransferType.releaseClause) {
      basePrice =
          (_getReleaseClauseAmount() ?? _calculateMarketValue()) * 1000000;
    } else if (type == TransferType.loan || type == TransferType.freeAgent) {
      basePrice = 0;
    }

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => TransferNegotiationScreen(
          player: widget.player,
          basePrice: basePrice, // en euros
          transferType: type,
        ),
      ),
    );

    if (mounted) {
      setState(() => _isLoading = false);

      if (result == true) {
        // Volver al mercado con mensaje de éxito
        Navigator.pop(context, true);
      }
    }
  }

  // Compra instantánea (Compra Directa o Cláusula de Rescisión)
  Future<void> _buyPlayerInstant(TransferType type) async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    final dm = DataManagerProvider.of(context);
    final gameState = await dm.gameStateRepository.getGameState();
    if (!mounted) return;
    if (gameState == null) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Error al obtener estado del juego')));
      return;
    }

    final userTeamId = gameState.teamId;
    if (userTeamId == null || userTeamId.isEmpty) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inicia una carrera antes de contratar')),
      );
      return;
    }

    // MER-02-FIX: respetar la ventana de transferencias en la compra
    // instantánea (compra directa y cláusula de rescisión).
    if (!_isTransferWindowOpen(gameState.currentGameweek)) {
      setState(() => _isLoading = false);
      _showTransferWindowClosed();
      return;
    }

    // Precio en millones
    final priceInMillions = type == TransferType.releaseClause
        ? (_getReleaseClauseAmount() ?? _calculateMarketValue())
        : _calculateMarketValue();

    final confirmed = await showDialog<bool>(
      // ignore: use_build_context_synchronously
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface(context),
        title: Text(
          type == TransferType.releaseClause
              ? 'Pagar cláusula de rescisión'
              : 'Compra directa',
          style: TextStyle(color: AppColors.textP(context)),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '¿Comprar a ${widget.player.name} por €${priceInMillions}M?',
              style: TextStyle(
                color: AppColors.textP(context),
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            _infoRow('Fondos actuales:', '€${gameState.fundsMillions}M'),
            _infoRow('Precio:', '€${priceInMillions}M'),
            _infoRow(
              'Fondos restantes:',
              '€${gameState.fundsMillions - priceInMillions}M',
            ),
            const SizedBox(height: 12),
            Text(
              type == TransferType.releaseClause
                  ? 'El club no puede rechazar la cláusula: el jugador se une a tu plantilla inmediatamente.'
                  : 'El jugador se unirá a tu plantilla inmediatamente.',
              style: TextStyle(
                color: AppColors.textS(context),
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            // MER-11-FIX: no permitir confirmar una compra imposible (antes
            // el botón seguía activo con "Fondos restantes" negativo).
            onPressed: gameState.fundsMillions >= priceInMillions
                ? () => Navigator.pop(context, true)
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.green,
              foregroundColor: Colors.white,
            ),
            child: const Text('Comprar'),
          ),
        ],
      ),
    );

    // FIX-AUDIT-C5: si el usuario cancela el diálogo había que liberar
    // _isLoading antes de salir. Antes el return temprano lo dejaba en true
    // para siempre y TODAS las opciones de la pantalla quedaban muertas
    // (onTap: _isLoading ? null : onTap). En la ruta confirmada NO se libera
    // aquí: sigue actuando de guard anti doble-tap hasta el finally final.
    if (confirmed != true) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }
    if (!mounted) return;

    // F3-01-FIX: releer el estado fresco tras el diálogo (patrón C7). El
    // snapshot inicial puede estar obsoleto → la compra pisaba operaciones
    // concurrentes o entraba "gratis" si los fondos bajaban.
    final freshGs = await dm.gameStateRepository.getGameState();
    if (!mounted) return;
    if (freshGs == null) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Error al obtener estado del juego')));
      return;
    }

    // FIX-AUDIT-A1: re-validar la propiedad del jugador con datos frescos.
    // Antes solo se re-leían los fondos: reabrir la ficha obsoleta de un
    // jugador ya comprado (el stream aún no había emitido) permitía
    // "recomprarlo" y descontar el precio otra vez → doble gasto.
    final freshPlayer = await dm.playerRepository.getPlayer(widget.player.id);
    if (!mounted) {
      return;
    }
    if (freshPlayer == null ||
        freshPlayer.teamId == freshGs.teamId ||
        freshPlayer.transferStatus == 'completed') {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('${widget.player.name} ya no está disponible en el mercado.'),
          backgroundColor: AppColors.red,
        ),
      );
      return;
    }

    // Verificar fondos suficientes (contra el valor fresco)
    if (priceInMillions > freshGs.fundsMillions) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Fondos insuficientes. Tienes €${freshGs.fundsMillions}M, necesitas €${priceInMillions}M.',
          ),
          backgroundColor: AppColors.red,
        ),
      );
      return;
    }

    // Verificar límite de plantilla (30 jugadores)
    final currentSquad = await dm.playerRepository.getPlayersByTeam(
      userTeamId,
    );
    if (!mounted) return;
    if (currentSquad.length >= 30) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '⚠️ Plantilla completa (${currentSquad.length}/30). Vende jugadores antes de contratar.',
          ),
          backgroundColor: AppColors.red,
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    try {
      // Mover jugador a tu equipo
      // PURCHASE-FIX: normalizar el contrato (fecha de fin, años, estado) y
      // crearlo en la tabla de contratos; antes la compra directa conservaba el
      // contrato del club anterior y podía quedar "por vencer" de inmediato.
      final contractEndDate = _buildDefaultContractEndDate(
        freshGs.currentSeason,
      );
      await dm.playerRepository.updatePlayer(
        widget.player.id,
        teamId: userTeamId,
        contractEndDate: contractEndDate,
        contractYearsRemaining: 4,
        yearsAtClub: 0,
        transferStatus: 'completed',
      );

      try {
        await dm.contractRepository.createContract(
          playerId: widget.player.id,
          salaryWeekly: widget.player.salary,
          durationYears: 4,
          // FIX-AUDIT-RELOJ: inicio de contrato = fecha del juego.
          startDate: GameClock.isoDate(
            currentSeason: freshGs.currentSeason,
            currentGameweek: freshGs.currentGameweek,
          ),
          endDate: contractEndDate ?? '',
        );
      } catch (e) {
        debugPrint('⚠️ No se pudo crear contrato de compra directa: $e');
      }

      // Actualizar fondos.
      // FIX-AUDIT-A2: delta atómico `adjustFunds` (lee y escribe bajo lock)
      // en vez de saveGameState con ~20 valores absolutos tomados del
      // snapshot: cualquier operación concurrente entre la lectura del
      // snapshot y esta escritura (nóminas semanales, otra venta) quedaba
      // SOBREESCRITA con los valores viejos. Mismo patrón DAT-13b que
      // market_screen._handleDirectPurchase.
      await dm.gameStateRepository.adjustFunds(-priceInMillions);

      // Registrar transacción
      await dm.transactionRepository.createTransaction(
        type: 'expense',
        category: 'transfer',
        amount: priceInMillions.toDouble(),
        description:
            'Compra de ${widget.player.name} (${widget.player.position})',
        relatedEntityId: widget.player.id,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${widget.player.name} contratado por €${priceInMillions}M',
          ),
          backgroundColor: AppColors.green,
        ),
      );
      // Volver al mercado con éxito
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      // FIX-AUDIT-VIS-4: no mostrar la excepción cruda al usuario.
      debugPrint('❌ Error en compra directa: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo completar la compra. Inténtalo de nuevo.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: AppColors.textS(context))),
          Text(
            value,
            style: TextStyle(
              color: AppColors.textP(context),
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final marketValue = _calculateMarketValue();
    final isFreeAgent = _isFreeAgent();
    final isLoanAvailable = _isLoanAvailable();
    final hasClause = _hasReleaseClause();
    final clauseAmount = _getReleaseClauseAmount();

    return Scaffold(
      backgroundColor: AppColors.background(context),
      body: Column(
        children: [
          // Header con foto y nombre del jugador
          _buildHeader(context),

          // Contenido scrolleable
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Información básica
                  _buildBasicInfo(context),
                  const SizedBox(height: 24),

                  // Estadísticas del jugador
                  _buildPlayerStats(context),
                  const SizedBox(height: 24),

                  // Estado del contrato
                  if (!isFreeAgent) _buildContractInfo(context),
                  if (!isFreeAgent) const SizedBox(height: 24),

                  // Valor de mercado
                  _buildMarketValue(context, marketValue),
                  const SizedBox(height: 32),

                  // Opciones de contratación disponibles
                  _buildTransferOptionsSection(
                    context,
                    isFreeAgent: isFreeAgent,
                    isLoanAvailable: isLoanAvailable,
                    hasClause: hasClause,
                    clauseAmount: clauseAmount,
                    marketValue: marketValue,
                  ),

                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primary.withValues(alpha: 0.8)],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Barra superior
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.share, color: Colors.white),
                    onPressed: () {
                      // Compartir jugador
                    },
                  ),
                ],
              ),
            ),

            // Foto del jugador
            Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                children: [
                  // Avatar grande
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 4),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.blue, AppColors.accent],
                      ),
                    ),
                    child: Center(
                      child: Text(
                        // Guard: nombre vacío → fallback
                        widget.player.name.isEmpty
                            ? '?'
                            : widget.player.name.substring(0, 1).toUpperCase(),
                        style: const TextStyle(
                          fontSize: 48,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Nombre
                  Text(
                    widget.player.name,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),

                  // Nacionalidad y equipo
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          widget.player.nationality ?? '',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '•',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _isFreeAgent()
                              ? 'Agente Libre'
                              : (_teamName ?? '...'),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Colored position badge
                  Builder(
                    builder: (_) {
                      final posColor = PositionHelper.getBestColor(
                        widget.player.position,
                        widget.player.positionDetail,
                      );
                      final posLabel = PositionHelper.getBestLabel(
                        widget.player.position,
                        widget.player.positionDetail,
                      );
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: posColor,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          posLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBasicInfo(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.div(context)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildInfoItem(
            context,
            'Posición',
            PositionHelper.getBestLabel(
              widget.player.position,
              widget.player.positionDetail,
            ),
            Icons.sports_soccer,
          ),
          _buildInfoItem(context, 'Edad', '${widget.player.age}', Icons.cake),
          _buildInfoItem(
            context,
            'Altura',
            widget.player.heightCm != null
                ? '${widget.player.heightCm}cm'
                : '-',
            Icons.height,
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem(
    BuildContext context,
    String label,
    String value,
    IconData icon,
  ) {
    return Column(
      children: [
        Icon(icon, color: AppColors.primary, size: 28),
        const SizedBox(height: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.textP(context),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: AppColors.textS(context)),
        ),
      ],
    );
  }

  Widget _buildPlayerStats(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.div(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Valoración',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.textP(context),
            ),
          ),
          const SizedBox(height: 16),

          // Rating y Potencial
          Row(
            children: [
              Expanded(
                child: _buildStatBar(
                  context,
                  'Rating',
                  widget.player.rating,
                  AppColors.blue,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildStatBar(
                  context,
                  'Potencial',
                  widget.player.potential ?? 0,
                  AppColors.green,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Atributos principales
          _buildAttributeRow(context, 'Velocidad', widget.player.speed ?? 50),
          _buildAttributeRow(context, 'Técnica', widget.player.technique ?? 50),
          _buildAttributeRow(context, 'Físico', widget.player.physical ?? 50),
          _buildAttributeRow(
            context,
            'Forma',
            (widget.player.currentForm * 10).round(),
          ),
        ],
      ),
    );
  }

  Widget _buildStatBar(
    BuildContext context,
    String label,
    int value,
    Color color,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textP(context),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                value.toString(),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: value / 100,
            minHeight: 8,
            backgroundColor: color.withValues(alpha: 0.2),
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }

  Widget _buildAttributeRow(BuildContext context, String label, int value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: AppColors.textS(context)),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: value / 100,
                minHeight: 6,
                backgroundColor: AppColors.div(context),
                valueColor: AlwaysStoppedAnimation(
                  value >= 80
                      ? AppColors.green
                      : value >= 60
                      ? AppColors.accent
                      : AppColors.textS(context),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 30,
            child: Text(
              value.toString(),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: AppColors.textP(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContractInfo(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.div(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.description, color: AppColors.primary, size: 24),
              const SizedBox(width: 8),
              Text(
                'Información del contrato',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textP(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          _buildContractRow(
            context,
            'Salario semanal',
            '€${widget.player.salary.toStringAsFixed(0)}',
          ),

          if ((widget.player.contractEndDate?.length ?? 0) >= 10) ...[
            _buildContractRow(
              context,
              'Contrato hasta',
              widget.player.contractEndDate!.substring(0, 10),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildContractRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 14, color: AppColors.textS(context)),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.textP(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMarketValue(BuildContext context, int marketValue) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.green.withValues(alpha: 0.2),
            AppColors.blue.withValues(alpha: 0.1),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.green.withValues(alpha: 0.3),
          width: 2,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.green,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.euro, color: Colors.white, size: 32),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Valor de mercado',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textS(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '€${marketValue}M',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: AppColors.green,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransferOptionsSection(
    BuildContext context, {
    required bool isFreeAgent,
    required bool isLoanAvailable,
    required bool hasClause,
    required int? clauseAmount,
    required int marketValue,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.business_center, color: AppColors.primary, size: 24),
            const SizedBox(width: 8),
            Text(
              'Opciones de contratación',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.textP(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Selecciona cómo quieres adquirir este jugador',
          style: TextStyle(fontSize: 13, color: AppColors.textS(context)),
        ),
        const SizedBox(height: 20),

        // Agente libre (si aplica)
        if (isFreeAgent)
          _buildTransferOption(
            context,
            title: 'Agente Libre',
            subtitle: 'Sin coste de traspaso • Solo negociar contrato',
            color: AppColors.green,
            onTap: () => _navigateToNegotiation(TransferType.freeAgent),
            badge: 'GRATIS',
          ),

        // Compra directa
        if (!isFreeAgent)
          _buildTransferOption(
            context,
            title: 'Compra Directa',
            subtitle: 'Pagar el precio pedido por el club',
            details: 'Precio: €${marketValue}M',
            color: AppColors.blue,
            onTap: () => _navigateToNegotiation(TransferType.directPurchase),
          ),

        const SizedBox(height: 12),

        // Negociación
        if (!isFreeAgent)
          _buildTransferOption(
            context,
            title: 'Negociar Traspaso',
            subtitle: 'Hacer una oferta y negociar el precio',
            details:
                'Rango: €${(marketValue * 0.5).round()}M - €${(marketValue * 1.5).round()}M',
            color: AppColors.accent,
            onTap: () => _navigateToNegotiation(TransferType.negotiation),
            badge: 'RECOMENDADO',
          ),

        const SizedBox(height: 12),

        // Préstamo
        if (isLoanAvailable)
          _buildTransferOption(
            context,
            title: 'Préstamo',
            subtitle: 'Solicitar cesión temporal por 1 temporada',
            details: 'Sin coste de traspaso • Pagas el salario',
            color: const Color(0xFF9C27B0),
            onTap: () => _navigateToNegotiation(TransferType.loan),
          ),

        const SizedBox(height: 12),

        // Cláusula de rescisión
        if (hasClause && clauseAmount != null)
          _buildTransferOption(
            context,
            title: 'Clausula de Rescision',
            subtitle: 'Pagar la cláusula y contratar inmediatamente',
            details: 'Precio fijo: €${clauseAmount}M',
            color: AppColors.red,
            onTap: () => _navigateToNegotiation(TransferType.releaseClause),
            badge: 'GARANTIZADO',
          ),
      ],
    );
  }

  Widget _buildTransferOption(
    BuildContext context, {
    required String title,
    required String subtitle,
    String? details,
    required Color color,
    required VoidCallback onTap,
    String? badge,
  }) {
    return GestureDetector(
      onTap: _isLoading ? null : onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.surface(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.3), width: 2),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.1),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Icono circular
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.arrow_forward, color: color, size: 24),
            ),
            const SizedBox(width: 16),

            // Información
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textP(context),
                          ),
                        ),
                      ),
                      if (badge != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            badge,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textS(context),
                    ),
                  ),
                  if (details != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.info_outline, size: 14, color: color),
                        const SizedBox(width: 4),
                        Text(
                          details,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// PURCHASE-FIX: construye la fecha de fin de contrato por defecto (4 años)
/// a partir de la temporada actual ("2024/2025" → "2028-06-30").
String? _buildDefaultContractEndDate(String? currentSeason, {int years = 4}) {
  if (currentSeason == null || currentSeason.isEmpty) return null;
  final split = currentSeason.split('/');
  if (split.length != 2) return null;
  final endYear = int.tryParse(split[1]);
  if (endYear == null) return null;
  final targetYear = endYear + years;
  return '$targetYear-06-30';
}
