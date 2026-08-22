import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

class ClubNewsFeedScreen extends StatefulWidget {
  const ClubNewsFeedScreen({super.key});

  @override
  State<ClubNewsFeedScreen> createState() => _ClubNewsFeedScreenState();
}

class _ClubNewsFeedScreenState extends State<ClubNewsFeedScreen> {
  // BETA2c-FIX: filtro por categoría real (antes el diálogo solo mostraba un
  // SnackBar sin filtrar nada).
  String _selectedCategory = 'all';

  static const Map<String, String> _categoryLabels = {
    'all': 'Todas',
    'mercado': 'Transferencias',
    'resultados': 'Resultados',
    'rumores': 'Rumores',
    'premios': 'Premios',
    'lesiones': 'Lesiones',
  };

  bool _matchesCategory(db.NewsItem news) {
    if (_selectedCategory == 'all') return true;
    if (_selectedCategory == 'mercado') {
      return news.category == 'mercado' || news.category == 'transfer';
    }
    return news.category == _selectedCategory;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dataManager = DataManagerProvider.of(context);

    final Color primary = AppColors.primary;

    final Color bg = AppColors.background(context);
    final Color surf = AppColors.surface(context);
    final Color textP = AppColors.textP(context);
    final Color textS = AppColors.textS(context);
    final Color borderCol = AppColors.div(context);
    final Color chipBg = AppColors.surface2(context);

    return Material(
      color: bg,
      child: SafeArea(
        child: Column(
          children: [
            FmTopBar(
              title: 'NOTICIAS',
              trailing: _FilterButton(
                isActive: _selectedCategory != 'all',
                onPressed: () => _showFilterDialog(context),
              ),
            ),

            // ── Content from database ──────────────────────────────────────
            Expanded(
              child: StreamBuilder<List<db.NewsItem>>(
                stream: dataManager.newsRepository.watchWorldNews(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Center(
                      child: CircularProgressIndicator(color: primary),
                    );
                  }

                  final allNews = snapshot.data ?? [];

                  if (allNews.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.newspaper_rounded,
                            size: 64,
                            color: textS.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No hay noticias',
                            style: TextStyle(fontSize: 16, color: textS),
                          ),
                        ],
                      ),
                    );
                  }

                  final newsList = allNews
                      .where(_matchesCategory)
                      .toList();

                  if (newsList.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.filter_alt_off_rounded,
                            size: 64,
                            color: textS.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Sin noticias en "${_categoryLabels[_selectedCategory]}"',
                            style: TextStyle(fontSize: 16, color: textS),
                          ),
                        ],
                      ),
                    );
                  }

                  // Group news by date
                  final Map<String, List<db.NewsItem>> groupedNews = {};
                  for (final news in newsList) {
                    final date = _formatDate(news.publishDate);
                    groupedNews.putIfAbsent(date, () => []).add(news);
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                    itemCount: groupedNews.length,
                    itemBuilder: (context, index) {
                      final dateKey = groupedNews.keys.elementAt(index);
                      final dateNews = groupedNews[dateKey]!;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _dateDivider(dateKey, chipBg, textS),
                          const SizedBox(height: 12),
                          ...dateNews.map((news) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _buildNewsCard(
                                news,
                                surf,
                                borderCol,
                                textP,
                                textS,
                                chipBg,
                                primary,
                                isDark,
                                () => dataManager.newsRepository.markAsRead(
                                  news.id,
                                ),
                              ),
                            );
                          }),
                          const SizedBox(height: 8),
                        ],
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

  String _formatDate(DateTime? dateInput) {
    if (dateInput == null) return 'Fecha desconocida';
    final date = dateInput;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final newsDate = DateTime(date.year, date.month, date.day);

    final diff = today.difference(newsDate).inDays;

    if (diff == 0) return 'Hoy, ${date.day} ${_getMonthName(date.month)}';
    if (diff == 1) return 'Ayer, ${date.day} ${_getMonthName(date.month)}';
    return '${date.day} ${_getMonthName(date.month)}';
  }

  String _getMonthName(int month) {
    const months = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    return months[month - 1];
  }

  // ── Date divider ────────────────────────────────────────────────────────
  Widget _dateDivider(String label, Color chipBg, Color textS) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: chipBg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: textS,
          ),
        ),
      ),
    );
  }

  // ── Build News Card from Database ───────────────────────────────────────
  Widget _buildNewsCard(
    db.NewsItem news,
    Color surf,
    Color borderCol,
    Color textP,
    Color textS,
    Color chipBg,
    Color primary,
    bool isDark,
    VoidCallback onMarkAsRead,
  ) {
    // Map news type to colors and icons
    final categoryConfig = _getCategoryConfig(
      news.newsType,
      news.category,
      isDark,
    );

    return GestureDetector(
      onTap: () {
        if (!news.isRead) onMarkAsRead();
      },
      child: Container(
        decoration: BoxDecoration(
          color: surf,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: news.isRead ? borderCol : primary.withValues(alpha: 0.4),
            width: news.isRead ? 1 : 2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
            ),
          ],
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: categoryConfig['bgColor'] as Color,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(
                    categoryConfig['icon'] as IconData,
                    color: categoryConfig['iconColor'] as Color,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        categoryConfig['label'] as String,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textP,
                        ),
                      ),
                      Text(
                        _getRelativeTime(news.createdAt),
                        style: TextStyle(fontSize: 11, color: textS),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: categoryConfig['chipBg'] as Color,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    news.category.toUpperCase(),
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: categoryConfig['chipText'] as Color,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                if (!news.isRead)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              news.title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: textP,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              news.body,
              style: TextStyle(fontSize: 13, color: textS, height: 1.5),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Map<String, dynamic> _getCategoryConfig(
    String newsType,
    String category,
    bool isDark,
  ) {
    // Default config
    final config = {
      'icon': Icons.info_rounded,
      'bgColor': const Color(0xFFDBEAFE),
      'iconColor': const Color(0xFF2563EB),
      'chipBg': isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE),
      'chipText': isDark ? const Color(0xFF93C5FD) : const Color(0xFF1E40AF),
      'label': 'Noticia',
    };

    // Customize based on type and category
    if (category == 'lesion' || category == 'injury') {
      config['icon'] = Icons.local_hospital_rounded;
      config['bgColor'] = const Color(0xFFFEE2E2);
      config['iconColor'] = const Color(0xFFEF4444);
      config['chipBg'] = isDark
          ? const Color(0xFF4B1C1C)
          : const Color(0xFFFEE2E2);
      config['chipText'] = isDark
          ? const Color(0xFFFCA5A5)
          : const Color(0xFFB91C1C);
      config['label'] = 'Reporte Médico';
    } else if (category == 'transfer' || category == 'oferta') {
      config['icon'] = Icons.swap_horiz_rounded;
      config['bgColor'] = const Color(0xFFF3E8FF);
      config['iconColor'] = const Color(0xFF9333EA);
      config['chipBg'] = isDark
          ? const Color(0xFF4C1D95)
          : const Color(0xFFF3E8FF);
      config['chipText'] = isDark
          ? const Color(0xFFE9D5FF)
          : const Color(0xFF6B21A8);
      config['label'] = 'Oferta de Transferencia';
    } else if (category == 'sponsor' || category == 'patrocinio') {
      config['icon'] = Icons.verified_rounded;
      config['bgColor'] = const Color(0xFFFEF9C3);
      config['iconColor'] = const Color(0xFFCA8A04);
      config['chipBg'] = isDark
          ? const Color(0xFF713F12)
          : const Color(0xFFFEF9C3);
      config['chipText'] = isDark
          ? const Color(0xFFFDE68A)
          : const Color(0xFF854D0E);
      config['label'] = 'Patrocinio';
    } else if (category == 'match' || category == 'partido') {
      config['icon'] = Icons.sports_soccer_rounded;
      config['bgColor'] = const Color(0xFFDCFCE7);
      config['iconColor'] = const Color(0xFF16A34A);
      config['chipBg'] = isDark
          ? const Color(0xFF14532D)
          : const Color(0xFFDCFCE7);
      config['chipText'] = isDark
          ? const Color(0xFF86EFAC)
          : const Color(0xFF15803D);
      config['label'] = 'Resultado de Partido';
    } else if (category == 'board' || category == 'directiva') {
      config['icon'] = Icons.business_rounded;
      config['bgColor'] = const Color(0xFFDBEAFE);
      config['iconColor'] = const Color(0xFF2563EB);
      config['chipBg'] = isDark
          ? const Color(0xFF1E3A8A)
          : const Color(0xFFDBEAFE);
      config['chipText'] = isDark
          ? const Color(0xFF93C5FD)
          : const Color(0xFF1E40AF);
      config['label'] = 'Directiva';
    }

    return config;
  }

  String _getRelativeTime(DateTime createdAt) {
    final now = DateTime.now();
    final diff = now.difference(createdAt);

    if (diff.inMinutes < 60) return 'Hace ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Hace ${diff.inHours} horas';
    if (diff.inDays == 1) return 'Ayer';
    return 'Hace ${diff.inDays} días';
  }

  void _showFilterDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surface(context),
          title: Text(
            'Filtrar noticias',
            style: TextStyle(color: AppColors.textP(context)),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mostrar por categoría:',
                  style:
                      TextStyle(color: AppColors.textS(context), fontSize: 14),
                ),
                const SizedBox(height: 16),
                _buildFilterOption(
                  dialogContext,
                  categoryKey: 'all',
                  icon: Icons.grid_view_rounded,
                ),
                _buildFilterOption(
                  dialogContext,
                  categoryKey: 'mercado',
                  icon: Icons.swap_horiz_rounded,
                ),
                _buildFilterOption(
                  dialogContext,
                  categoryKey: 'resultados',
                  icon: Icons.sports_soccer_rounded,
                ),
                _buildFilterOption(
                  dialogContext,
                  categoryKey: 'rumores',
                  icon: Icons.chat_bubble_outline_rounded,
                ),
                _buildFilterOption(
                  dialogContext,
                  categoryKey: 'premios',
                  icon: Icons.emoji_events_rounded,
                ),
                _buildFilterOption(
                  dialogContext,
                  categoryKey: 'lesiones',
                  icon: Icons.medical_services_rounded,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('CERRAR'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilterOption(
    BuildContext dialogContext, {
    required String categoryKey,
    required IconData icon,
  }) {
    final isSelected = _selectedCategory == categoryKey;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            setState(() => _selectedCategory = categoryKey);
            Navigator.pop(dialogContext);
          },
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.primary.withValues(alpha: 0.12)
                  : Colors.transparent,
              border: Border.all(
                color: isSelected
                    ? AppColors.primary
                    : AppColors.div(context),
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: isSelected ? AppColors.primary : AppColors.textS(context),
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _categoryLabels[categoryKey] ?? categoryKey,
                    style: TextStyle(
                      color: AppColors.textP(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isSelected)
                  Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Filter button for the top bar ─────────────────────────────────────────────

class _FilterButton extends StatelessWidget {
  final bool isActive;
  final VoidCallback onPressed;

  const _FilterButton({required this.isActive, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Badge(
        isLabelVisible: isActive,
        smallSize: 8,
        child: Icon(
          Icons.filter_list_rounded,
          color: isActive
              ? AppColors.primary
              : AppColors.textS(context),
        ),
      ),
      tooltip: 'Filtrar por categoría',
      onPressed: onPressed,
    );
  }
}
