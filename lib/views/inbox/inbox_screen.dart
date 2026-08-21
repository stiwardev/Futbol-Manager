import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../market/incoming_offers_screen.dart';

class InboxScreen extends StatelessWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.background(context);
    final surf = AppColors.surface(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dataManager = DataManagerProvider.of(context);

    return Material(
      color: bg,
      child: SafeArea(
        child: Column(
          children: [
            FmTopBar(title: 'BUZÓN', trailing: const _MarkAllReadButton()),
            Expanded(
              child: StreamBuilder<List<db.Message>>(
                stream: dataManager.messagesRepository.watchMessages(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'Error: ${snapshot.error}',
                        style: TextStyle(color: textP),
                      ),
                    );
                  }

                  final messages = snapshot.data ?? [];

                  if (messages.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.inbox_rounded,
                            size: 64,
                            color: textS.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No hay mensajes',
                            style: TextStyle(fontSize: 16, color: textS),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                    itemCount: messages.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final msg = messages[index];
                      return _buildMessageCard(
                        context,
                        msg,
                        surf,
                        border,
                        textP,
                        textS,
                        isDark,
                        dataManager,
                      );
                    },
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

  Widget _buildMessageCard(
    BuildContext context,
    db.Message msg,
    Color surf,
    Color border,
    Color textP,
    Color textS,
    bool isDark,
    DataManager dataManager,
  ) {
    // Map priority from database (stored as int: 0=normal, 1=high, 2=urgent)
    final isUrgent = msg.priority >= 1;
    final primaryColor = isUrgent ? const Color(0xFFEF4444) : AppColors.primary;
    final accentBg = isUrgent
        ? (isDark
              ? const Color(0xFF450A0A).withValues(alpha: 0.3)
              : const Color(0xFFFEE2E2))
        : (isDark
              ? const Color(0xFF022C22).withValues(alpha: 0.3)
              : const Color(0xFFDCFCE7));

    // Map message type to icon
    final icon = _getIconForMessageType(msg.messageType);

    // Format time
    final timeAgo = _formatTimeAgo(msg.createdAt);

    return Container(
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: msg.isRead ? border : primaryColor.withValues(alpha: 0.5),
          width: msg.isRead ? 1.5 : 2.0,
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accentBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: primaryColor, size: 22),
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
                            msg.title,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: msg.isRead
                                  ? FontWeight.w600
                                  : FontWeight.w700,
                              color: textP,
                            ),
                          ),
                        ),
                        if (isUrgent)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'URGENTE',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        if (!msg.isRead)
                          Container(
                            margin: const EdgeInsets.only(left: 6),
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(timeAgo, style: TextStyle(fontSize: 11, color: textS)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1F2937).withValues(alpha: 0.5)
                  : const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border.withValues(alpha: 0.5)),
            ),
            child: Text(
              msg.body,
              style: TextStyle(fontSize: 12, color: textS, height: 1.4),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // FIX-AUDIT-BETA2b: el flujo "Responder" estaba OCULTO en beta.
              // Las 4 opciones solo cerraban el sheet y mostraban un SnackBar
              // sin escribir ninguna respuesta en BD: el usuario creía haber
              // respondido y la oferta/petición seguía igual. Se reactivará
              // cuando exista persistencia de respuestas.
              if (msg.requiresResponse)
                Expanded(
                  child: _buildActionButton(
                    label: 'Gestionar en Mercado',
                    color: Colors.white,
                    bgColor: primaryColor,
                    borderColor: primaryColor,
                    onTap: () => _openRelatedOffers(context, msg, dataManager),
                  ),
                )
              else if (msg.messageType == 'transfer_offer' &&
                  msg.relatedEntityId != null)
                Expanded(
                  child: _buildActionButton(
                    label: 'Ver Oferta',
                    color: Colors.white,
                    bgColor: AppColors.primary,
                    borderColor: AppColors.primary,
                    onTap: () async {
                      // Marcar como leído antes de navegar
                      if (!msg.isRead) {
                        await dataManager.messagesRepository.markAsRead(msg.id);
                      }
                      if (context.mounted) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const IncomingOffersScreen(),
                          ),
                        );
                      }
                    },
                  ),
                )
              else
                Expanded(
                  child: _buildActionButton(
                    label: 'Ver Detalles',
                    color: Colors.white,
                    bgColor: AppColors.primary,
                    borderColor: AppColors.primary,
                    onTap: () => _showDetailSheet(context, msg, dataManager),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _showDetailSheet(
    BuildContext context,
    db.Message msg,
    DataManager dataManager,
  ) async {
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final surf = AppColors.surface(context);
    final border = AppColors.div(context);

    // Marcar como leído al abrir los detalles
    if (!msg.isRead) {
      await dataManager.messagesRepository.markAsRead(msg.id);
    }

    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: surf,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        builder: (_, ctrl) => SingleChildScrollView(
          controller: ctrl,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                msg.title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: textP,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _formatTimeAgo(msg.createdAt),
                style: TextStyle(fontSize: 12, color: textS),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: border),
                ),
                child: Text(
                  msg.body,
                  style: TextStyle(fontSize: 14, color: textP, height: 1.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// FIX-AUDIT-BETA2b: sustituto funcional del antiguo "Responder". Abre la
  /// bandeja de ofertas entrantes, donde las ofertas SÍ se aceptan/rechazan
  /// con persistencia real.
  void _openRelatedOffers(
    BuildContext context,
    db.Message msg,
    DataManager dataManager,
  ) async {
    if (!msg.isRead) {
      await dataManager.messagesRepository.markAsRead(msg.id);
    }
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const IncomingOffersScreen()),
    );
  }

  // FIX-AUDIT-BETA2b: reservado — flujo de respuesta con persistencia real.
  // ignore: unused_element
  void _showReplySheet(
    BuildContext context,
    db.Message msg,
    DataManager dataManager,
  ) async {
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final surf = AppColors.surface(context);

    // Marcar como leído al abrir el sheet de respuesta
    if (!msg.isRead) {
      await dataManager.messagesRepository.markAsRead(msg.id);
    }

    final replies = [
      'Acepto la propuesta',
      'Rechazar la propuesta',
      'Necesito más tiempo',
      'Solicitar más información',
    ];

    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: surf,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Responder a:', style: TextStyle(fontSize: 12, color: textS)),
            const SizedBox(height: 4),
            Text(
              msg.title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: textP,
              ),
            ),
            const SizedBox(height: 16),
            ...replies.map(
              (reply) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.reply_rounded, color: AppColors.primary),
                title: Text(
                  reply,
                  style: TextStyle(fontSize: 14, color: textP),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Respondido: $reply'),
                        backgroundColor: AppColors.green,
                      ),
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getIconForMessageType(String messageType) {
    switch (messageType) {
      case 'transfer_offer':
        return Icons.monetization_on_rounded;
      case 'contract':
        return Icons.description_rounded;
      case 'board':
        return Icons.business_rounded;
      case 'player_complaint':
        return Icons.warning_rounded;
      case 'injury':
        return Icons.medical_services_rounded;
      case 'news':
        return Icons.article_rounded;
      case 'welcome':
        return Icons.waving_hand_rounded;
      case 'sale':
        return Icons.sell_rounded;
      default:
        return Icons.mail_rounded;
    }
  }

  String _formatTimeAgo(DateTime dateTime) {
    final duration = DateTime.now().difference(dateTime);

    if (duration.inMinutes < 1) {
      return 'Ahora mismo';
    } else if (duration.inMinutes < 60) {
      return 'Hace ${duration.inMinutes}m';
    } else if (duration.inHours < 24) {
      return 'Hace ${duration.inHours}h';
    } else if (duration.inDays == 1) {
      return 'Ayer';
    } else if (duration.inDays < 7) {
      return 'Hace ${duration.inDays}d';
    } else {
      return 'Hace ${duration.inDays ~/ 7}sem';
    }
  }

  Widget _buildActionButton({
    required String label,
    required Color color,
    required Color bgColor,
    required Color borderColor,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor, width: 1.5),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Mark-All-Read button shown in the top bar ─────────────────────────────────

class _MarkAllReadButton extends StatelessWidget {
  const _MarkAllReadButton();

  @override
  Widget build(BuildContext context) {
    final dataManager = DataManagerProvider.of(context);
    return IconButton(
      icon: Icon(Icons.done_all_rounded, color: AppColors.textS(context)),
      tooltip: 'Marcar todo como leído',
      onPressed: () async {
        await dataManager.messagesRepository.markAllAsRead();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Todos los mensajes marcados como leídos'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      },
    );
  }
}
