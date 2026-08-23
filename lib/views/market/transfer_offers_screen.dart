import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

class TransferOffersScreen extends StatelessWidget {
  const TransferOffersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dataManager = DataManagerProvider.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final Color bg = AppColors.background(context);
    final Color surf = AppColors.surface(context);
    final Color textP = AppColors.textP(context);
    final Color textS = AppColors.textS(context);
    final Color borderCol = AppColors.div(context);
    final Color primary = AppColors.primary;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            FmTopBar(
              title: 'OFERTAS DE TRANSFERENCIA',
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: StreamBuilder<List<db.TransferOffer>>(
                stream: dataManager.transferOfferRepository
                    .watchTransferOffers(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Center(
                      child: CircularProgressIndicator(color: primary),
                    );
                  }

                  final offers = snapshot.data ?? [];

                  if (offers.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.swap_horiz_rounded,
                            size: 64,
                            color: textS.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No hay ofertas de transferencia',
                            style: TextStyle(fontSize: 16, color: textS),
                          ),
                        ],
                      ),
                    );
                  }

                  // Categorizar ofertas por estado
                  final waitingClub = offers
                      .where(
                        (o) =>
                            o.status == 'pending' &&
                            (o.clubResponse == null ||
                                o.clubResponse == 'pending'),
                      )
                      .toList();

                  // MER-06-FIX: solo contraofertas ACTIVAS en la sección
                  // accionable (antes una contraoferta RECHAZADA conservaba
                  // clubResponse='countered' → aparecía aquí con botones y en
                  // el Histórico a la vez, y podía "resucitarse").
                  final countered = offers
                      .where(
                        (o) =>
                            o.clubResponse == 'countered' &&
                            o.status == 'pending',
                      )
                      .toList();

                  final waitingPlayer = offers
                      .where(
                        (o) =>
                            o.status == 'pending' &&
                            o.clubResponse == 'accepted' &&
                            (o.playerResponse == null ||
                                o.playerResponse == 'pending'),
                      )
                      .toList();

                  final completed = offers
                      .where(
                        (o) =>
                            o.status == 'accepted' ||
                            o.status == 'rejected' ||
                            o.clubResponse == 'rejected' ||
                            o.playerResponse == 'rejected',
                      )
                      .toList();

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                    children: [
                      // Ofertas esperando respuesta del club
                      if (waitingClub.isNotEmpty) ...[
                        _buildSectionHeader(
                          '⏳ Esperando respuesta del club',
                          waitingClub.length,
                          textP,
                          AppColors.accent,
                        ),
                        const SizedBox(height: 12),
                        ...waitingClub.map((offer) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _buildOfferCard(
                              offer,
                              dataManager,
                              surf,
                              borderCol,
                              textP,
                              textS,
                              primary,
                              isDark,
                              context,
                            ),
                          );
                        }),
                        const SizedBox(height: 24),
                      ],

                      // Contraofertas recibidas
                      if (countered.isNotEmpty) ...[
                        _buildSectionHeader(
                          '🔄 Contraofertas recibidas',
                          countered.length,
                          textP,
                          AppColors.accent,
                        ),
                        const SizedBox(height: 12),
                        ...countered.map((offer) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _buildOfferCard(
                              offer,
                              dataManager,
                              surf,
                              borderCol,
                              textP,
                              textS,
                              primary,
                              isDark,
                              context,
                            ),
                          );
                        }),
                        const SizedBox(height: 24),
                      ],

                      // Ofertas esperando jugador
                      if (waitingPlayer.isNotEmpty) ...[
                        _buildSectionHeader(
                          '🤔 Jugador decidiendo',
                          waitingPlayer.length,
                          textP,
                          AppColors.green,
                        ),
                        const SizedBox(height: 12),
                        ...waitingPlayer.map((offer) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _buildOfferCard(
                              offer,
                              dataManager,
                              surf,
                              borderCol,
                              textP,
                              textS,
                              primary,
                              isDark,
                              context,
                            ),
                          );
                        }),
                        const SizedBox(height: 24),
                      ],

                      // Completadas/Rechazadas
                      if (completed.isNotEmpty) ...[
                        _buildSectionHeader(
                          '📁 Histórico',
                          completed.length,
                          textP,
                          textS,
                        ),
                        const SizedBox(height: 12),
                        ...completed.map((offer) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _buildOfferCard(
                              offer,
                              dataManager,
                              surf,
                              borderCol,
                              textP,
                              textS,
                              primary,
                              isDark,
                              context,
                            ),
                          );
                        }),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      // ✅ Bottom Nav Bar ahora es global en MainNavigationScreen
    );
  }

  Widget _buildSectionHeader(
    String title,
    int count,
    Color textP,
    Color accentColor,
  ) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            color: accentColor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: textP,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            count.toString(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: accentColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOfferCard(
    db.TransferOffer offer,
    DataManager dataManager,
    Color surf,
    Color borderCol,
    Color textP,
    Color textS,
    Color primary,
    bool isDark,
    BuildContext context,
  ) {
    // Determinar el estado de la oferta para el borde
    Color getBorderColor() {
      if (offer.clubResponse == 'countered') return AppColors.accent;
      if (offer.clubResponse == 'accepted' &&
          offer.playerResponse == 'pending') {
        return AppColors.green;
      }
      if (offer.status == 'pending') return primary.withValues(alpha: 0.5);
      return borderCol;
    }

    return Container(
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: getBorderColor(), width: 2),
        boxShadow: [
          BoxShadow(
            color: getBorderColor().withValues(alpha: 0.1),
            blurRadius: 12,
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: FutureBuilder<db.Player?>(
        future: dataManager.playerRepository.getPlayer(offer.playerId),
        builder: (context, playerSnapshot) {
          final player = playerSnapshot.data;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header con jugador
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: primary, width: 2),
                      color: const Color(0xFFE5E7EB),
                    ),
                    child: ClipOval(
                      child:
                          player?.imagePath != null &&
                              (player!.imagePath?.isNotEmpty ?? false)
                          ? Image.network(
                              player.imagePath!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.person, size: 24),
                            )
                          : const Icon(Icons.person, size: 24),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          player?.name ?? 'Cargando...',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: textP,
                          ),
                        ),
                        Text(
                          '${offer.fromClubName} → ${offer.toClubName}',
                          style: TextStyle(fontSize: 12, color: textS),
                        ),
                      ],
                    ),
                  ),
                  _statusChip(offer, isDark, textP),
                ],
              ),
              const SizedBox(height: 16),

              // Detalles de la oferta
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.2)
                      : Colors.black.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderCol),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildStatColumn(
                      'OFERTA',
                      '€${offer.transferFee}M',
                      textS,
                      textP,
                    ),
                    Container(width: 1, height: 40, color: borderCol),
                    _buildStatColumn(
                      'SALARIO',
                      '€${_formatNumber(offer.proposedSalary ?? 0)}/sem',
                      textS,
                      textP,
                    ),
                    Container(width: 1, height: 40, color: borderCol),
                    _buildStatColumn(
                      'TIPO',
                      offer.offerType?.toUpperCase() ?? 'N/A',
                      textS,
                      textP,
                    ),
                  ],
                ),
              ),

              // Respuesta del club
              if (offer.clubResponse != null &&
                  offer.clubResponse != 'pending') ...[
                const SizedBox(height: 12),
                _buildResponseSection(
                  title: '🏟️ Respuesta del club',
                  response: offer.clubResponse!,
                  date: offer.clubResponseDate,
                  counterAmount: offer.counterOfferAmount,
                  isDark: isDark,
                  borderCol: borderCol,
                  textP: textP,
                  textS: textS,
                ),
              ],

              // Respuesta del jugador
              if (offer.playerResponse != null &&
                  offer.playerResponse != 'pending') ...[
                const SizedBox(height: 12),
                _buildResponseSection(
                  title: '👤 Respuesta del jugador',
                  response: offer.playerResponse!,
                  date: offer.playerResponseDate,
                  isDark: isDark,
                  borderCol: borderCol,
                  textP: textP,
                  textS: textS,
                ),
              ],

              // Información de tiempo restante
              if (offer.status == 'pending' &&
                  offer.clubResponse == 'pending') ...[
                const SizedBox(height: 12),
                _buildTimeInfo(
                  (offer.daysUntilResponse - offer.matchesProcessed).clamp(
                    0,
                    99,
                  ),
                  'partidos hasta respuesta del club',
                  textS,
                  borderCol,
                  isDark,
                ),
              ],

              // Acciones según el estado
              const SizedBox(height: 16),
              _buildActions(offer, context, dataManager, textP, player),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatColumn(
    String label,
    String value,
    Color labelColor,
    Color valueColor,
  ) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: labelColor,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: valueColor,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildResponseSection({
    required String title,
    required String response,
    String? date,
    int? counterAmount,
    required bool isDark,
    required Color borderCol,
    required Color textP,
    required Color textS,
  }) {
    Color getResponseColor() {
      if (response == 'accepted') return AppColors.green;
      if (response == 'rejected') return AppColors.red;
      if (response == 'countered') return AppColors.accent;
      return textS;
    }

    String getResponseText() {
      if (response == 'accepted') return '✅ Aceptada';
      if (response == 'rejected') return '❌ Rechazada';
      if (response == 'countered' && counterAmount != null) {
        return '🔄 Contraoferta: €${counterAmount}M';
      }
      return response;
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: getResponseColor().withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: getResponseColor().withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Icon(
            response == 'accepted'
                ? Icons.check_circle_rounded
                : response == 'rejected'
                ? Icons.cancel_rounded
                : Icons.loop_rounded,
            color: getResponseColor(),
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: textS,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  getResponseText(),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: getResponseColor(),
                  ),
                ),
                if (date != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    _formatDate(date),
                    style: TextStyle(fontSize: 10, color: textS),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeInfo(
    int daysLeft,
    String label,
    Color textS,
    Color borderCol,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.grey.shade900.withValues(alpha: 0.5)
            : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderCol),
      ),
      child: Row(
        children: [
          Icon(Icons.schedule_rounded, size: 16, color: textS),
          const SizedBox(width: 8),
          Text(
            '$daysLeft $label',
            style: TextStyle(
              fontSize: 11,
              color: textS,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActions(
    db.TransferOffer offer,
    BuildContext context,
    DataManager dataManager,
    Color textP,
    db.Player? player,
  ) {
    // Caso 1: Contraoferta recibida
    if (offer.clubResponse == 'countered') {
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () =>
                      _rejectCounterOffer(context, offer.id, dataManager),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.red,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text(
                    'Rechazar',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () =>
                      _acceptCounterOffer(context, offer, dataManager),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text(
                    'Aceptar contraoferta',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () =>
                  _negotiateCounterOffer(context, offer, dataManager, player),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.accent,
                side: BorderSide(color: AppColors.accent),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.edit_rounded, size: 18),
              label: const Text(
                'Mejorar oferta',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      );
    }

    // Caso 2: Esperando respuesta del jugador
    if (offer.clubResponse == 'accepted' &&
        (offer.playerResponse == null || offer.playerResponse == 'pending')) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.green.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.green.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              color: AppColors.green,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '¡El club aceptó! Esperando decisión del jugador...',
                style: TextStyle(
                  fontSize: 12,
                  color: textP,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Caso 3: Oferta pendiente (esperando club)
    if (offer.status == 'pending' &&
        (offer.clubResponse == null || offer.clubResponse == 'pending')) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _cancelOffer(context, offer.id, dataManager),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.red,
                side: BorderSide(color: AppColors.red),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text(
                'Cancelar oferta',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      );
    }

    // Caso 4: Oferta completada o rechazada
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () => _deleteOffer(context, offer.id, dataManager),
        style: OutlinedButton.styleFrom(
          foregroundColor: textP.withValues(alpha: 0.6),
          side: BorderSide(color: textP.withValues(alpha: 0.2)),
          padding: const EdgeInsets.symmetric(vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        icon: const Icon(Icons.archive_outlined, size: 16),
        label: const Text(
          'Archivar',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
        ),
      ),
    );
  }

  Widget _statusChip(db.TransferOffer offer, bool isDark, Color textP) {
    Color bgColor;
    Color textColor;
    String label;

    // Priorizar estados de respuesta sobre estado general
    if (offer.clubResponse == 'countered') {
      bgColor = AppColors.accent.withValues(alpha: 0.15);
      textColor = AppColors.accent;
      label = 'CONTRAOFERTA';
    } else if (offer.clubResponse == 'accepted' &&
        offer.playerResponse == 'accepted') {
      bgColor = AppColors.green.withValues(alpha: 0.15);
      textColor = AppColors.green;
      label = 'COMPLETADA';
    } else if (offer.clubResponse == 'accepted') {
      bgColor = AppColors.green.withValues(alpha: 0.15);
      textColor = AppColors.green;
      label = 'CLUB ACEPTÓ';
    } else if (offer.clubResponse == 'rejected' ||
        offer.playerResponse == 'rejected') {
      bgColor = AppColors.red.withValues(alpha: 0.15);
      textColor = AppColors.red;
      label = 'RECHAZADA';
    } else if (offer.status == 'pending') {
      bgColor = AppColors.accent.withValues(alpha: 0.15);
      textColor = AppColors.accent;
      label = 'PENDIENTE';
    } else {
      bgColor = isDark ? Colors.grey.shade800 : Colors.grey.shade200;
      textColor = isDark ? Colors.grey.shade400 : Colors.grey.shade600;
      label = offer.status.toUpperCase();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          color: textColor,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  String _formatNumber(int number) {
    if (number >= 1000000) {
      return '${(number / 1000000).toStringAsFixed(1)}M';
    } else if (number >= 1000) {
      return '${(number / 1000).toStringAsFixed(0)}K';
    }
    return number.toString();
  }

  String _formatDate(String isoDate) {
    try {
      final date = DateTime.parse(isoDate);
      return '${date.day}/${date.month}/${date.year}';
    } catch (e) {
      return isoDate;
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ACCIONES
  // ═══════════════════════════════════════════════════════════════════════════

  void _acceptCounterOffer(
    BuildContext context,
    db.TransferOffer offer,
    DataManager dataManager,
  ) async {
    // Actualizar la oferta con el monto de la contraoferta
    if (offer.counterOfferAmount == null) return;

    // Validar fondos antes de aceptar
    final gameState = await dataManager.gameStateRepository.getGameState();
    final funds = gameState?.fundsMillions ?? 0;
    if (offer.counterOfferAmount! > funds) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Fondos insuficientes para aceptar la contraoferta (€${offer.counterOfferAmount}M). Tienes €${funds}M.',
          ),
          backgroundColor: AppColors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    await dataManager.transferOfferRepository.updateTransferOffer(
      offer.id,
      transferFee: offer.counterOfferAmount,
      status: 'pending',
      matchesProcessed: 0, // TIMEOUT-FIX: resetear ventana de timeout al renegociar
    );

    // Actualizar la respuesta del club a aceptada
    await dataManager.transferOfferRepository.updateClubResponse(
      offer.id,
      response: 'accepted',
    );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('✅ Contraoferta aceptada. Esperando al jugador...'),
        backgroundColor: AppColors.green,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _rejectCounterOffer(
    BuildContext context,
    String offerId,
    DataManager dataManager,
  ) async {
    await dataManager.transferOfferRepository.rejectOffer(offerId);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('❌ Contraoferta rechazada'),
        backgroundColor: AppColors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _negotiateCounterOffer(
    BuildContext context,
    db.TransferOffer offer,
    DataManager dataManager,
    db.Player? player,
  ) {
    if (player == null) return;

    // Mostrar diálogo para mejorar la oferta
    showDialog(
      context: context,
      builder: (ctx) => _NegotiateDialog(
        offer: offer,
        player: player,
        dataManager: dataManager,
      ),
    );
  }

  void _cancelOffer(
    BuildContext context,
    String offerId,
    DataManager dataManager,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar oferta?'),
        content: const Text(
          '¿Estás seguro de que quieres cancelar esta oferta?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('No'),
          ),
          TextButton(
            // MER-18-FIX: esperar el borrado y manejar errores (antes no
            // había await → el snackbar de éxito salía aunque fallara y un
            // segundo tap lanzaba 'offer not found' sin capturar).
            onPressed: () async {
              try {
                await dataManager.transferOfferRepository.deleteTransferOffer(
                  offerId,
                );
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error al cancelar: $e'),
                      backgroundColor: AppColors.red,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
                return;
              }
              if (context.mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Oferta cancelada'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );
  }

  void _deleteOffer(
    BuildContext context,
    String offerId,
    DataManager dataManager,
  ) async {
    await dataManager.transferOfferRepository.deleteTransferOffer(offerId);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Oferta archivada'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// DIÁLOGO DE NEGOCIACIÓN
// ═══════════════════════════════════════════════════════════════════════════

class _NegotiateDialog extends StatefulWidget {
  final db.TransferOffer offer;
  final db.Player player;
  final DataManager dataManager;

  const _NegotiateDialog({
    required this.offer,
    required this.player,
    required this.dataManager,
  });

  @override
  State<_NegotiateDialog> createState() => _NegotiateDialogState();
}

class _NegotiateDialogState extends State<_NegotiateDialog> {
  late double _newOffer;
  late int _minOffer;
  late int _maxOffer;

  // SEND-GUARD-FIX: anti doble-tap + feedback de error. Antes el botón
  // disparaba dos awaits sin flag ni catch: doble tap duplicaba la
  // actualización y un fallo de BD dejaba el diálogo abierto sin aviso.
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    final counterAmount =
        widget.offer.counterOfferAmount ?? widget.offer.transferFee;
    // Guard: rangos mínimos válidos para el Slider (evita divisions <= 0)
    _minOffer = (counterAmount * 0.9).round(); // Puede ofrecer 10% menos
    _maxOffer = ((counterAmount * 1.3).round())
        .clamp(_minOffer + 1, 9999)
        .toInt();
    _newOffer = counterAmount
        .toDouble()
        .clamp(_minOffer.toDouble(), _maxOffer.toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final surf = AppColors.surface(context);

    return AlertDialog(
      backgroundColor: surf,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Mejorar oferta',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: textP,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.player.name,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: textS,
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'El club pide: €${widget.offer.counterOfferAmount}M',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Tu nueva oferta:',
            style: TextStyle(fontSize: 12, color: textS),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '€${_newOffer.round()}M',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: textP,
                ),
              ),
            ],
          ),
          Slider(
            value: _newOffer,
            min: _minOffer.toDouble(),
            max: _maxOffer.toDouble(),
            divisions: (_maxOffer - _minOffer).clamp(1, 100).toInt(),
            activeColor: AppColors.primary,
            onChanged: (value) => setState(() => _newOffer = value),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '€${_minOffer}M',
                style: TextStyle(fontSize: 11, color: textS),
              ),
              Text(
                '€${_maxOffer}M',
                style: TextStyle(fontSize: 11, color: textS),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: _isSending
              ? null
              : () async {
                  if (_isSending) return;
                  _isSending = true;
                  if (mounted) setState(() {});
                  try {
                    await widget.dataManager.transferOfferRepository
                        .updateTransferOffer(
                          widget.offer.id,
                          transferFee: _newOffer.round(),
                          status: 'pending',
                          matchesProcessed:
                              0, // TIMEOUT-FIX: resetear ventana de timeout
                        );

                    // Resetear respuesta del club para que vuelva a evaluar
                    await widget
                        .dataManager.transferOfferRepository
                        .updateClubResponse(
                          widget.offer.id,
                          response: 'pending',
                        );

                    if (!context.mounted) return;
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          '✅ Nueva oferta enviada: €${_newOffer.round()}M',
                        ),
                        backgroundColor: AppColors.green,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('❌ No se pudo enviar la oferta: $e'),
                        backgroundColor: AppColors.red,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  } finally {
                    _isSending = false;
                    if (mounted) setState(() {});
                  }
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
          ),
          child: const Text('Enviar oferta'),
        ),
      ],
    );
  }
}
