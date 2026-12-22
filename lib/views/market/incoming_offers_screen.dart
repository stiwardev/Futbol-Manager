import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../data/data_manager.dart';
import '../../core/utils/transfer_windows.dart';
import '../../data/local/database.dart' as db;

/// Screen showing offers from AI teams to buy the user's players.
/// The user can Accept (sell the player) or Reject the offer.
class IncomingOffersScreen extends StatelessWidget {
  const IncomingOffersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dataManager = DataManagerProvider.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.background(context);
    final surf = AppColors.surface(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final borderCol = AppColors.div(context);
    final primary = AppColors.primary;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            FmTopBar(
              title: 'OFERTAS POR MIS JUGADORES',
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: StreamBuilder<List<db.TransferOffer>>(
                stream: dataManager.transferOfferRepository
                    .watchIncomingOffers(),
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
                            Icons.inbox_rounded,
                            size: 64,
                            color: textS.withValues(alpha: 0.4),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No hay ofertas por tus jugadores',
                            style: TextStyle(fontSize: 16, color: textS),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Los equipos rivales enviarán ofertas\ncada pocas jornadas.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: textS),
                          ),
                        ],
                      ),
                    );
                  }

                  final pending = offers
                      .where((o) => o.status == 'pending')
                      .toList();
                  final resolved = offers
                      .where(
                        (o) => o.status == 'accepted' || o.status == 'rejected',
                      )
                      .toList();

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                    children: [
                      if (pending.isNotEmpty) ...[
                        _sectionHeader(
                          '⏳ Pendientes de respuesta',
                          pending.length,
                          textP,
                          AppColors.accent,
                        ),
                        const SizedBox(height: 12),
                        ...pending.map(
                          (o) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _OfferCard(
                              offer: o,
                              dataManager: dataManager,
                              surf: surf,
                              borderCol: borderCol,
                              textP: textP,
                              textS: textS,
                              isDark: isDark,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],
                      if (resolved.isNotEmpty) ...[
                        _sectionHeader(
                          '📁 Historial',
                          resolved.length,
                          textP,
                          textS,
                        ),
                        const SizedBox(height: 12),
                        ...resolved.map(
                          (o) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _OfferCard(
                              offer: o,
                              dataManager: dataManager,
                              surf: surf,
                              borderCol: borderCol,
                              textP: textP,
                              textS: textS,
                              isDark: isDark,
                              resolved: true,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, int count, Color textP, Color accent) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            color: accent,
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
            color: accent.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            count.toString(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
        ),
      ],
    );
  }
}

// ── Individual offer card ─────────────────────────────────────────────────────

class _OfferCard extends StatefulWidget {
  final db.TransferOffer offer;
  final DataManager dataManager;
  final Color surf;
  final Color borderCol;
  final Color textP;
  final Color textS;
  final bool isDark;
  final bool resolved;

  const _OfferCard({
    required this.offer,
    required this.dataManager,
    required this.surf,
    required this.borderCol,
    required this.textP,
    required this.textS,
    required this.isDark,
    this.resolved = false,
  });

  @override
  State<_OfferCard> createState() => _OfferCardState();
}

class _OfferCardState extends State<_OfferCard> {
  // FUTURES-CACHE-FIX: el Future se creaba INLINE en build → cada emisión de
  // watchIncomingOffers recreaba N consultas a getPlayer, los nombres
  // parpadeaban a "Cargando..." y el botón Aceptar se deshabilitaba un
  // instante. Se crea UNA vez por tarjeta y se cachea en el State.
  late final Future<db.Player?> _playerFuture = widget.dataManager
      .playerRepository
      .getPlayer(widget.offer.playerId);

  Color get _borderColor {
    if (widget.offer.status == 'accepted') return AppColors.green;
    if (widget.offer.status == 'rejected') return AppColors.red;
    return AppColors.accent.withValues(alpha: 0.6);
  }

  // Accesos cómodos para los métodos auxiliares heredados del antiguo
  // StatelessWidget (_reject/_accept usaban los campos directamente).
  db.TransferOffer get offer => widget.offer;
  DataManager get dataManager => widget.dataManager;

  @override
  Widget build(BuildContext context) {
    // Locales que preservan el cuerpo original sin prefijos widget.*.
    final offer = widget.offer;
    final surf = widget.surf;
    final borderCol = widget.borderCol;
    final textP = widget.textP;
    final textS = widget.textS;
    final isDark = widget.isDark;
    final resolved = widget.resolved;

    return Container(
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderColor, width: 2),
        boxShadow: [
          BoxShadow(
            color: _borderColor.withValues(alpha: 0.08),
            blurRadius: 10,
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: FutureBuilder<db.Player?>(
        future: _playerFuture,
        builder: (context, snap) {
          final player = snap.data;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ──────────────────────────────────────────────────
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark
                          ? const Color(0xFF1F2937)
                          : const Color(0xFFE5E7EB),
                      border: Border.all(color: AppColors.primary, width: 2),
                    ),
                    child: const Icon(Icons.person, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          player?.name ?? 'Cargando...',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: textP,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${offer.fromClubName} quiere comprar este jugador',
                          style: TextStyle(fontSize: 12, color: textS),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  _StatusBadge(offer: offer),
                ],
              ),
              const SizedBox(height: 14),
              // ── Offer details ────────────────────────────────────────────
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
                    _statCol('OFERTA', '€${offer.transferFee}M', textS, textP),
                    Container(width: 1, height: 36, color: borderCol),
                    _statCol(
                      'SALARIO PROP.',
                      player != null
                          ? '€${_fmt(offer.proposedSalary ?? 0)}/sem'
                          : '—',
                      textS,
                      textP,
                    ),
                    Container(width: 1, height: 36, color: borderCol),
                    _statCol(
                      'RATING',
                      player != null ? '${player.rating}' : '—',
                      textS,
                      textP,
                    ),
                  ],
                ),
              ),
              // ── Actions ──────────────────────────────────────────────────
              if (!resolved) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _reject(context, player),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.red,
                          side: BorderSide(color: AppColors.red),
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
                        onPressed: player != null
                            ? () => _accept(context, player)
                            : null,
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
                          'Aceptar oferta',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _statCol(String label, String value, Color lc, Color vc) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: lc,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: vc,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  String _fmt(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(0)}K';
    return n.toString();
  }

  Future<void> _reject(BuildContext ctx, db.Player? player) async {
    final confirmed = await showDialog<bool>(
      context: ctx,
      builder: (d) => AlertDialog(
        title: const Text('Rechazar oferta'),
        content: Text(
          '¿Rechazar la oferta de ${offer.fromClubName} '
          'por ${player?.name ?? 'el jugador'}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text('Rechazar', style: TextStyle(color: AppColors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true || !ctx.mounted) return;

    await dataManager.transferOfferRepository.respondToIncomingOffer(
      offer.id,
      response: 'rejected',
    );

    if (ctx.mounted) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        SnackBar(
          content: Text('Oferta de ${offer.fromClubName} rechazada.'),
          backgroundColor: AppColors.red,
        ),
      );
    }
  }

  // MER-02-FIX + TRANSFER-WINDOW-FIX: delega en el helper compartido
  // (única fuente de verdad para verano GW 1-8, invierno GW 22-26).
  bool _isTransferWindowOpen(int? currentGameweek) =>
      TransferWindows.isOpen(currentGameweek);

  Future<void> _accept(BuildContext ctx, db.Player player) async {
    // MER-02-FIX: no se pueden aceptar ofertas (vender) con la ventana
    // cerrada, igual que la pestaña VENDER de market_screen.
    final gsWindow = await dataManager.gameStateRepository.getGameState();
    if (!_isTransferWindowOpen(gsWindow?.currentGameweek)) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          const SnackBar(
            content: Text('El mercado de transferencias está cerrado.'),
            backgroundColor: AppColors.red,
          ),
        );
      }
      return;
    }

    // F3-11-FIX: deshabilitar "Vender" tras el primer tap (el doble-tap hacía
    // doble pop: el segundo cerraba la pantalla y la venta se abortaba en
    // silencio dejando la oferta 'pending'). Se usa ValueNotifier para que el
    // botón se reconstruya deshabilitado (un ternario sobre una variable local
    // se evalúa una sola vez y nunca deshabilita nada).
    if (!ctx.mounted) return;
    final confirmed = await showDialog<bool>(
      context: ctx,
      builder: (d) {
        final venderPressed = ValueNotifier<bool>(false);
        return ValueListenableBuilder<bool>(
          valueListenable: venderPressed,
          builder: (context, pressed, _) => AlertDialog(
            title: const Text('Aceptar oferta'),
            content: Text(
              '¿Vender a ${player.name} a ${offer.fromClubName} '
              'por €${offer.transferFee}M?\n\n'
              'El jugador saldrá de tu plantilla.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                onPressed: pressed
                    ? null
                    : () {
                        venderPressed.value = true;
                        Navigator.pop(d, true);
                      },
                child: Text(
                  'Vender',
                  style: TextStyle(color: AppColors.green),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (confirmed != true || !ctx.mounted) return;

    // C6-FIX: verificar que el jugador sigue en la plantilla del usuario.
    // Antes se podían aceptar DOS ofertas del mismo jugador de clubes
    // distintos: se cobraban dos traspasos y el jugador acababa en el
    // último club (dinero infinito).
    final currentGs = await dataManager.gameStateRepository.getGameState();
    if (!ctx.mounted) return;
    final currentPlayer = await dataManager.playerRepository.getPlayer(
      player.id,
    );
    if (!ctx.mounted) return;
    if (currentGs == null ||
        currentPlayer == null ||
        currentPlayer.teamId != currentGs.teamId) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        SnackBar(
          content: Text('${player.name} ya no está en tu plantilla.'),
          backgroundColor: AppColors.red,
        ),
      );
      return;
    }

    // FIX-AUDIT-N1: no vender un jugador que está CEDIDO en otro club.
    // La venta manual sí lo bloquea (MER-04, market_screen) pero este flujo
    // no: aceptar la oferta cobraba el traspaso de un jugador que sigue
    // prestado, y al acabar la temporada returnLoansEndingInSeason lo
    // "devolvía" a tu plantilla → jugador vendido y recuperado gratis
    // (duplicado de valor) con el préstamo huérfano.
    try {
      final activeLoans = await dataManager.playerLoanRepository
          .getActiveLoansForPlayer(player.id);
      if (!ctx.mounted) return;
      if (activeLoans.isNotEmpty) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text(
              '${player.name} está cedido y no puede venderse hasta que vuelva.',
            ),
            backgroundColor: AppColors.red,
          ),
        );
        return;
      }
    } catch (e) {
      debugPrint('⚠️ No se pudo verificar el estado de cesión: $e');
    }

    try {
      // SALE-ATOMIC-FIX: toda la venta corre dentro de UNA transacción.
      // Antes eran 5 escrituras autocommit encadenadas (oferta aceptada →
      // hermanas rechazadas → fondos → asiento → movimiento del jugador):
      // un fallo a mitad dejaba estados permanentes inválidos — p. ej.
      // oferta "VENDIDO" + dinero cobrado pero jugador AÚN en plantilla
      // (dinero gratis + historial corrupto). Con la transacción, o se vende
      // entero o no se toca nada y el catch informa con la oferta pendiente.
      await dataManager.database.transaction(() async {
        // 1. Marcar oferta como aceptada
        await dataManager.transferOfferRepository.respondToIncomingOffer(
          offer.id,
          response: 'accepted',
        );

        // C6-FIX: invalidar el resto de ofertas pendientes por el mismo jugador
        try {
          await dataManager.transferOfferRepository.rejectPendingOffersForPlayer(
            offer.playerId,
            exceptOfferId: offer.id,
          );
        } catch (e) {
          // DAT-15-FIX: loguear el fallo (antes catch vacío → una venta doble
          // podía quedar silenciosa).
          debugPrint('⚠️ No se pudieron rechazar ofertas hermanas: $e');
        }

        // MER-17-FIX: acreditar fondos ANTES de mover al jugador (si el estado
        // fallara después, la venta no quedaría sin cobro).
        // FIX-AUDIT-A2b: delta atómico `adjustFunds` (lee y escribe bajo lock).
        // Antes se computaba un ABSOLUTO desde un snapshot leído fuera del
        // lock: una operación concurrente entre lectura y escritura quedaba
        // SOBREESCRITA con el valor viejo (lost update de dinero).
        await dataManager.gameStateRepository.adjustFunds(offer.transferFee);

        await dataManager.transactionRepository.createTransaction(
          type: 'income',
          category: 'transfer_income',
          amount: offer.transferFee.toDouble(),
          description: 'Venta de ${player.name} a ${offer.fromClubName}',
          relatedEntityId: player.id,
        );

        // 2. Transferir el jugador al equipo comprador
        await dataManager.playerRepository.updatePlayer(
          player.id,
          teamId: offer.fromClubId,
          transferStatus: 'completed',
        );
        final buyingTeam = await dataManager.teamRepository.getTeam(
          offer.fromClubId,
        );
        if (buyingTeam != null) {
          // F3-07-FIX: delta dentro del lock (antes valor absoluto con snapshot).
          await dataManager.teamRepository.adjustTeamBudget(
            buyingTeam.id,
            -offer.transferFee,
          );
        }
      });

      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text(
              '${player.name} vendido a ${offer.fromClubName} '
              'por €${offer.transferFee}M ✅',
            ),
            backgroundColor: AppColors.green,
          ),
        );
      }
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text('Error al procesar la venta: $e'),
            backgroundColor: AppColors.red,
          ),
        );
      }
    }
  }
}

// ── Status badge ──────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final db.TransferOffer offer;
  const _StatusBadge({required this.offer});

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    String label;
    switch (offer.status) {
      case 'accepted':
        bg = AppColors.green.withValues(alpha: 0.15);
        fg = AppColors.green;
        label = 'VENDIDO';
      case 'rejected':
        bg = AppColors.red.withValues(alpha: 0.15);
        fg = AppColors.red;
        label = 'RECHAZADA';
      default:
        bg = AppColors.accent.withValues(alpha: 0.15);
        fg = AppColors.accent;
        label = 'PENDIENTE';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: fg,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
