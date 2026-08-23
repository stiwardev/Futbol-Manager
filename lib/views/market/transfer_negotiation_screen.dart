import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../data/data_manager.dart';
import '../../core/utils/transfer_windows.dart';
import '../../data/local/database.dart' as db;
import '../../models/transfer_type.dart';

/// Vista para negociar la transferencia de un jugador desde el mercado
/// Incluye negociación de precio de traspaso y términos del contrato
class TransferNegotiationScreen extends StatefulWidget {
  final db.Player player;
  final int basePrice;
  final TransferType transferType;

  const TransferNegotiationScreen({
    super.key,
    required this.player,
    required this.basePrice,
    required this.transferType,
  });

  @override
  State<TransferNegotiationScreen> createState() =>
      _TransferNegotiationScreenState();
}

class _TransferNegotiationScreenState extends State<TransferNegotiationScreen> {
  late double _transferFee;
  late double _weeklyWage;
  late int _contractYears;
  late int _signingBonus;

  bool _isSubmitting = false;

  // FUNDS-STREAM-CACHE-FIX: el StreamBuilder del resumen creaba
  // watchGameState() INLINE en build. Como los sliders hacen setState en cada
  // tick, cada movimiento recreaba el stream → resuscripción → snapshot sin
  // datos → "Fondos actuales €0M" y "restante" en rojo parpadeando mientras
  // se arrastra. Se cachea UNA instancia (StreamBuilder no se resuscribe si
  // la instancia no cambia).
  Stream<db.GameState?>? _gameStateStream;

  // Rangos de negociación
  late double _minTransferFee;
  late double _maxTransferFee;
  static const double _minWage = 20000;
  static const double _maxWage = 300000;

  @override
  void initState() {
    super.initState();
    _initializeValues();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _gameStateStream ??= DataManagerProvider.of(context)
        .gameStateRepository
        .watchGameState();
  }

  void _initializeValues() {
    // Inicializar precio de transferencia
    switch (widget.transferType) {
      case TransferType.negotiation:
        _transferFee = widget.basePrice * 0.85; // Empezar 15% por debajo
        _minTransferFee = widget.basePrice * 0.5;
        _maxTransferFee = widget.basePrice * 1.5;
        break;
      case TransferType.loan:
        _transferFee = 0; // Sin coste de traspaso en préstamo
        _minTransferFee = 0;
        _maxTransferFee = 0;
        break;
      case TransferType.freeAgent:
        _transferFee = 0; // Sin coste para agentes libres
        _minTransferFee = 0;
        _maxTransferFee = 0;
        break;
      default:
        _transferFee = widget.basePrice.toDouble();
        _minTransferFee = widget.basePrice.toDouble();
        _maxTransferFee = widget.basePrice.toDouble();
    }

    // Inicializar salario basado en rating
    _weeklyWage = _estimateWeeklySalary(widget.player.rating);

    // Años de contrato según tipo
    _contractYears = widget.transferType == TransferType.loan ? 1 : 4;

    // Bonus de contratación (10% del salario anual)
    _signingBonus = (_weeklyWage * 52 * 0.1).round();
  }

  double _estimateWeeklySalary(int rating) {
    if (rating >= 85) return 150000;
    if (rating >= 80) return 100000;
    if (rating >= 75) return 70000;
    if (rating >= 70) return 50000;
    if (rating >= 65) return 35000;
    return 25000;
  }

  // MER-02-FIX + TRANSFER-WINDOW-FIX: delega en el helper compartido
  // (única fuente de verdad para verano GW 1-8, invierno GW 22-26).
  bool _isTransferWindowOpen(int? currentGameweek) =>
      TransferWindows.isOpen(currentGameweek);

  Future<void> _submitOffer() async {
    if (_isSubmitting) return;

    setState(() => _isSubmitting = true);

    final dataManager = DataManagerProvider.of(context);
    final gameState = await dataManager.gameStateRepository.getGameState();

    if (gameState == null) {
      if (!mounted) return;
      _showError('Error al obtener estado del juego');
      setState(() => _isSubmitting = false);
      return;
    }

    // MER-02-FIX: respetar la ventana de transferencias en la negociación
    // (antes solo se bloqueaba en market_screen: se podía ofertar/préstamo
    // con la ventana cerrada durante casi toda la temporada).
    if (!_isTransferWindowOpen(gameState.currentGameweek)) {
      if (!mounted) return;
      _showError('El mercado de transferencias está cerrado');
      setState(() => _isSubmitting = false);
      return;
    }

    // MER-03-FIX: respetar el límite de plantilla (30) al negociar/prestar/
    // firmar (antes solo la compra directa lo validaba → plantillas de 31+).
    final currentSquad = await dataManager.playerRepository.getPlayersByTeam(
      gameState.teamId ?? '',
    );
    if (currentSquad.length >= 30) {
      if (!mounted) return;
      _showError('Plantilla completa (máximo 30 jugadores)');
      setState(() => _isSubmitting = false);
      return;
    }

    // Validar fondos para el precio de traspaso
    final transferFeeInMillions = (_transferFee / 1000000).round();
    if (transferFeeInMillions > gameState.fundsMillions) {
      if (!mounted) return;
      _showError('Fondos insuficientes para esta oferta');
      setState(() => _isSubmitting = false);
      return;
    }

    try {
      final fallbackSellingClubName = () {
        final teamId = widget.player.teamId;
        if (widget.transferType == TransferType.freeAgent ||
            teamId.isEmpty ||
            teamId == 'free_agent') {
          return 'Agente libre';
        }
        return teamId;
      }();

      final sellingTeam = await dataManager.teamRepository.getTeam(
        widget.player.teamId,
      );
      final resolvedSellingClubName =
          sellingTeam?.name ?? fallbackSellingClubName;

      // Crear oferta de transferencia
      final offerId = await dataManager.transferOfferRepository
          .createTransferOffer(
            playerId: widget.player.id,
            fromClubId: widget.player.teamId,
            fromClubName: resolvedSellingClubName,
            toClubId: gameState.teamId ?? '',
            toClubName: gameState.teamName ?? '',
            offerType: widget.transferType == TransferType.loan
                ? 'loan'
                : 'outgoing',
            transferFee: transferFeeInMillions,
            proposedSalary: _weeklyWage.round(),
            bonuses: _signingBonus.toString(),
            status: 'pending',
          );

      // Crear mensaje en el buzón
      final messageBody = _buildOfferMessageBody(
        transferFeeInMillions,
        _weeklyWage.round(),
        _contractYears,
        resolvedSellingClubName,
      );

      await dataManager.messagesRepository.createMessage(
        messageType: 'transfer_offer',
        title: widget.transferType == TransferType.loan
            ? '📤 Solicitud de préstamo enviada'
            : '📤 Oferta de contratación enviada',
        body: messageBody,
        senderName: gameState.teamName ?? '',
        senderClubId: gameState.teamId,
        priority: 1,
        isRead: false,
        requiresResponse: false,
        relatedEntityId: offerId,
        amount: transferFeeInMillions > 0
            ? transferFeeInMillions.round()
            : null,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.transferType == TransferType.loan
                ? '📨 Solicitud de préstamo enviada'
                : '📨 Oferta de contratación enviada',
          ),
          backgroundColor: AppColors.green,
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      _showError('Error al enviar oferta: $e');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  String _buildOfferMessageBody(
    int transferFee,
    int weeklySalary,
    int years,
    String sellingClubName,
  ) {
    final transferType = widget.transferType;
    final playerName = widget.player.name;

    if (transferType == TransferType.loan) {
      return '✅ Tu solicitud de préstamo por $playerName ha sido enviada a $sellingClubName.\n\n'
          '📋 Términos de la oferta:\n'
          '• Duración: 1 temporada\n'
          '• Salario semanal: €${weeklySalary.toStringAsFixed(0)}\n'
          '• Sin coste de traspaso\n\n'
          '⏳ ¿Qué sucede ahora?\n'
          'La oferta está en camino. El club evaluará tu propuesta mientras juegas tus próximos partidos.\n\n'
          '📬 Te notificaremos en tu buzón cuando:\n'
          '• El club responda (después de 3-5 partidos)\n'
          '• El jugador decida (si el club acepta)\n\n'
          '💡 Mientras tanto, sigue jugando y la respuesta llegará pronto.';
    }

    if (transferType == TransferType.freeAgent) {
      return '✅ Has ofrecido un contrato a $playerName como agente libre.\n\n'
          '📋 Términos de la oferta:\n'
          '• Duración: $years ${years == 1 ? "año" : "años"}\n'
          '• Salario semanal: €${weeklySalary.toStringAsFixed(0)}\n'
          '• Prima de contratación: €$_signingBonus\n'
          '• Sin coste de traspaso\n\n'
          '⏳ ¿Qué sucede ahora?\n'
          'El jugador está evaluando tu oferta. Su decisión llegará mientras juegas tus próximos partidos.\n\n'
          '📬 Recibirás una notificación cuando responda.\n\n'
          '💡 Sigue jugando, ¡la respuesta llegará pronto!';
    }

    return '✅ Tu oferta por $playerName ha sido enviada a $sellingClubName.\n\n'
        '📋 Términos de la oferta:\n'
        '• Precio de traspaso: €${transferFee}M\n'
        '• Salario semanal: €${weeklySalary.toStringAsFixed(0)}\n'
        '• Duración del contrato: $years ${years == 1 ? "año" : "años"}\n'
        '• Prima de contratación: €$_signingBonus\n\n'
        '⏳ ¿Qué sucede ahora? (Sistema tipo FIFA)\n\n'
        '1️⃣ EVALUACIÓN DEL CLUB (3-5 partidos)\n'
        '   Mientras juegas tus partidos, el club analiza tu oferta.\n'
        '   Pueden: ✅ Aceptar | ❌ Rechazar | 🔄 Contraoferta\n\n'
        '2️⃣ DECISIÓN DEL JUGADOR (si club acepta)\n'
        '   Si el club acepta, el jugador evaluará el proyecto.\n'
        '   Responderá en 2-3 partidos más.\n\n'
        '📬 NOTIFICACIONES\n'
        '   Recibirás mensajes en tu buzón cuando:\n'
        '   • El club responda\n'
        '   • El jugador decida\n'
        '   • Haya contraofertas para negociar\n\n'
        '💡 Sigue jugando tus partidos. Las respuestas llegarán automáticamente mientras avanzas en la temporada. ¡Buena suerte!';
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.red),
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
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.only(bottom: 130),
              children: [
                FmTopBar(
                  title: widget.transferType == TransferType.loan
                      ? 'PRÉSTAMO'
                      : 'NEGOCIAR CONTRATACIÓN',
                  onBack: () => Navigator.pop(context),
                ),
                _buildPlayerHeader(surf, textP, textS),
                const SizedBox(height: 16),

                // Precio de transferencia (si aplica)
                if (widget.transferType == TransferType.negotiation) ...[
                  _buildTransferFeeSection(surf, surf2, border, textP, textS),
                  const SizedBox(height: 16),
                ],

                // Términos del contrato
                _buildContractTermsSection(surf, surf2, border, textP, textS),
                const SizedBox(height: 16),

                // Proceso de negociación (info)
                _buildNegotiationProcessInfo(surf, border, textP, textS),
                const SizedBox(height: 16),

                // Resumen
                _buildSummarySection(surf, border, textP, textS),
                const SizedBox(height: 8),
              ],
            ),

            // Bottom action bar
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildBottomActions(surf, border, textP),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerHeader(Color surf, Color textP, Color textS) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.15),
            AppColors.blue.withValues(alpha: 0.1),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          // Avatar
          Container(
            width: 90,
            height: 90,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [AppColors.primary, AppColors.accent],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            padding: const EdgeInsets.all(3),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.surface2(context),
              ),
              child: Center(
                child: Text(
                  '${widget.player.rating}',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Nombre
          Text(
            widget.player.name,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: textP,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),

          // Info
          Text(
            '${widget.player.position} • ${widget.player.age} años',
            style: TextStyle(fontSize: 14, color: textS),
          ),
          const SizedBox(height: 8),

          // Stats row
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _statBadge(
                'OVR',
                widget.player.rating.toString(),
                AppColors.blue,
              ),
              const SizedBox(width: 8),
              _statBadge(
                'POT',
                widget.player.potential.toString(),
                AppColors.green,
              ),
              const SizedBox(width: 8),
              _statBadge('Edad', widget.player.age.toString(), textS),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statBadge(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransferFeeSection(
    Color surf,
    Color surf2,
    Color border,
    Color textP,
    Color textS,
  ) {
    final transferFeeMillions = (_transferFee / 1000000);
    final basePriceMillions = (widget.basePrice / 1000000);
    final differencePercent =
        ((transferFeeMillions - basePriceMillions) / basePriceMillions * 100);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.attach_money_rounded,
                color: AppColors.green,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Precio de Transferencia',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: textP,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: surf2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Valor de mercado',
                      style: TextStyle(fontSize: 11, color: textS),
                    ),
                    Text(
                      '€${basePriceMillions.toStringAsFixed(1)}M',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: textP,
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Tu oferta',
                      style: TextStyle(fontSize: 11, color: textS),
                    ),
                    Row(
                      children: [
                        Text(
                          // MER-12-FIX: mostrar el MISMO importe que se
                          // ofertará (redondeado a M enteros); antes el
                          // slider mostraba '€5.4M' y la oferta se creaba con
                          // 5M → el usuario creía ofrecer otro importe.
                          '€${transferFeeMillions.round()}M',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: differencePercent < 0
                                ? AppColors.green
                                : differencePercent > 0
                                ? AppColors.red
                                : textP,
                          ),
                        ),
                        if (differencePercent != 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (differencePercent < 0
                                          ? AppColors.green
                                          : AppColors.red)
                                      .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '${differencePercent > 0 ? '+' : ''}${differencePercent.toStringAsFixed(0)}%',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: differencePercent < 0
                                    ? AppColors.green
                                    : AppColors.red,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Slider
          Row(
            children: [
              Text(
                '€${(_minTransferFee / 1000000).toStringAsFixed(0)}M',
                style: TextStyle(fontSize: 11, color: textS),
              ),
              Expanded(
                child: Slider(
                  value: _transferFee,
                  min: _minTransferFee,
                  max: _maxTransferFee,
                  divisions: 40,
                  activeColor: AppColors.blue,
                  inactiveColor: AppColors.div(context),
                  onChanged: (value) {
                    setState(() => _transferFee = value);
                  },
                ),
              ),
              Text(
                '€${(_maxTransferFee / 1000000).toStringAsFixed(0)}M',
                style: TextStyle(fontSize: 11, color: textS),
              ),
            ],
          ),

          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 14, color: AppColors.blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'El club puede aceptar, rechazar o hacer una contraoferta',
                    style: TextStyle(fontSize: 11, color: textS),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContractTermsSection(
    Color surf,
    Color surf2,
    Color border,
    Color textP,
    Color textS,
  ) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.description_outlined,
                color: AppColors.accent,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Términos del Contrato',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: textP,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Salario semanal
          Text(
            'Salario Semanal',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: textP,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: surf2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(Icons.euro_rounded, color: AppColors.accent, size: 18),
                Text(
                  '€${_weeklyWage.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: textP,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '€${_minWage.toStringAsFixed(0)}',
                style: TextStyle(fontSize: 11, color: textS),
              ),
              Expanded(
                child: Slider(
                  value: _weeklyWage,
                  min: _minWage,
                  max: _maxWage,
                  divisions: 56,
                  activeColor: AppColors.accent,
                  inactiveColor: AppColors.div(context),
                  onChanged: (value) {
                    setState(() {
                      _weeklyWage = value;
                      _signingBonus = (value * 52 * 0.1).round();
                    });
                  },
                ),
              ),
              Text(
                '€${_maxWage.toStringAsFixed(0)}',
                style: TextStyle(fontSize: 11, color: textS),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Duración del contrato
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Duración del Contrato',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: textP,
                ),
              ),
              if (widget.transferType != TransferType.loan)
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      color: textS,
                      iconSize: 20,
                      onPressed: _contractYears > 1
                          ? () => setState(() => _contractYears--)
                          : null,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: surf2,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$_contractYears ${_contractYears == 1 ? 'año' : 'años'}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: textP,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      color: textS,
                      iconSize: 20,
                      onPressed: _contractYears < 5
                          ? () => setState(() => _contractYears++)
                          : null,
                    ),
                  ],
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '1 temporada (préstamo)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.accent,
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 16),

          // Bonus de contratación
          if (widget.transferType != TransferType.loan) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bonus de Contratación',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: textP,
                      ),
                    ),
                    Text(
                      '10% del salario anual',
                      style: TextStyle(fontSize: 11, color: textS),
                    ),
                  ],
                ),
                Text(
                  '€${_signingBonus.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.green,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNegotiationProcessInfo(
    Color surf,
    Color border,
    Color textP,
    Color textS,
  ) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.blue.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.blue.withValues(alpha: 0.2),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded, color: AppColors.blue, size: 20),
              const SizedBox(width: 8),
              Text(
                'Proceso de Negociación',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: textP,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildProcessStep(
            '1',
            'Evaluación del Club',
            'El club propietario evaluará tu oferta en 3-5 partidos. Pueden aceptar, rechazar o hacer contraoferta.',
            textP,
            textS,
          ),
          const SizedBox(height: 10),
          _buildProcessStep(
            '2',
            'Decisión del Jugador',
            'Si el club acepta, el jugador considerará tu proyecto y salario. Su respuesta llegará en 2-3 partidos.',
            textP,
            textS,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.lightbulb_outline_rounded,
                  color: AppColors.accent,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ofertas generosas y salarios competitivos aumentan tus posibilidades de éxito.',
                    style: TextStyle(fontSize: 11, color: textS, height: 1.3),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProcessStep(
    String number,
    String title,
    String description,
    Color textP,
    Color textS,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              number,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: textP,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: TextStyle(fontSize: 11, color: textS, height: 1.3),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummarySection(
    Color surf,
    Color border,
    Color textP,
    Color textS,
  ) {
    final annualSalary = _weeklyWage * 52;
    final totalContractValue = annualSalary * _contractYears + _signingBonus;
    final transferFeeMillions = (_transferFee / 1000000).round();
    final totalCost =
        transferFeeMillions + (totalContractValue / 1000000).round();

    return StreamBuilder<db.GameState?>(
      // FUNDS-STREAM-CACHE-FIX: usar la instancia cacheada (ver clase).
      stream: _gameStateStream,
      builder: (context, snapshot) {
        final funds = snapshot.data?.fundsMillions ?? 0;
        final remainingFunds = funds - transferFeeMillions;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.primary.withValues(alpha: 0.1),
                AppColors.accent.withValues(alpha: 0.05),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.summarize_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Resumen de la Oferta',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: textP,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (widget.transferType == TransferType.negotiation) ...[
                _summaryRow(
                  'Precio de transferencia',
                  '€${transferFeeMillions}M',
                  textP,
                  textS,
                ),
                const SizedBox(height: 8),
              ],

              _summaryRow(
                'Salario semanal',
                '€${_weeklyWage.toStringAsFixed(0)}',
                textP,
                textS,
              ),
              const SizedBox(height: 8),

              _summaryRow(
                'Salario anual',
                '€${(annualSalary / 1000).toStringAsFixed(0)}K',
                textP,
                textS,
              ),
              const SizedBox(height: 8),

              _summaryRow(
                'Duración',
                '$_contractYears ${_contractYears == 1 ? 'año' : 'años'}',
                textP,
                textS,
              ),

              if (widget.transferType != TransferType.loan) ...[
                const SizedBox(height: 8),
                _summaryRow(
                  'Bonus de contratación',
                  '€${(_signingBonus / 1000).toStringAsFixed(0)}K',
                  textP,
                  textS,
                ),
              ],

              const Divider(height: 24),

              if (widget.transferType == TransferType.negotiation) ...[
                _summaryRow(
                  // MER-13-FIX: 'COSTE TOTAL' incluía traspaso + 4 años de
                  // contrato pero 'Fondos restantes' solo descuenta el
                  // traspaso → etiqueta engañosa. Se renombra.
                  'COSTE COMPROMETIDO (traspaso + contrato)',
                  '€${totalCost}M',
                  AppColors.primary,
                  textP,
                  isBold: true,
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: remainingFunds >= 0
                        ? AppColors.green.withValues(alpha: 0.1)
                        : AppColors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Fondos actuales',
                            style: TextStyle(fontSize: 12, color: textS),
                          ),
                          Text(
                            '€${funds}M',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: textP,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Fondos restantes',
                            style: TextStyle(fontSize: 12, color: textS),
                          ),
                          Text(
                            '€${remainingFunds}M',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: remainingFunds >= 0
                                  ? AppColors.green
                                  : AppColors.red,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ] else ...[
                _summaryRow(
                  'COSTE ANUAL',
                  '€${(annualSalary / 1000).toStringAsFixed(0)}K',
                  AppColors.primary,
                  textP,
                  isBold: true,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _summaryRow(
    String label,
    String value,
    Color valueColor,
    Color labelColor, {
    bool isBold = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isBold ? 14 : 13,
            fontWeight: isBold ? FontWeight.w800 : FontWeight.normal,
            color: labelColor,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 16 : 14,
            fontWeight: isBold ? FontWeight.w900 : FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  Widget _buildBottomActions(Color surf, Color border, Color textP) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: surf,
        border: Border(top: BorderSide(color: border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  side: BorderSide(color: border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'Cancelar',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: textP,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submitOffer,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            widget.transferType == TransferType.loan
                                ? 'Solicitar Préstamo'
                                : 'Enviar Oferta',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.send_rounded, size: 18),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
