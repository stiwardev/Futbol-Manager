import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../core/ui/push_once.dart';
import '../../core/utils/responsive.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../match/live_match_screen.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

// ── Calendar item: either a match or a free training week ──────────────────
// NUEVO: Estructura para cada día del calendario
class _CalDayItem {
  final DateTime date;
  final db.Matche? match; // null = día libre

  _CalDayItem({required this.date, this.match});

  bool get isMatch => match != null;
}

class SeasonCalendarScreen extends StatefulWidget {
  final String? competitionFilter;
  final String? competitionId;

  const SeasonCalendarScreen({
    super.key,
    this.competitionFilter,
    this.competitionId,
  });

  @override
  State<SeasonCalendarScreen> createState() => _SeasonCalendarScreenState();
}

class _SeasonCalendarScreenState extends State<SeasonCalendarScreen> {
  String _teamId = '';
  bool _loading = true;
  String? _loadError;

  // DOUBLE-TAP-FIX: evita lanzar dos veces el partido (doble push/pop).
  bool _launchingMatch = false;

  DateTime _seasonStart = DateTime(2024, 8, 15);
  DateTime _currentGameDate = DateTime(2024, 8, 15); // Se recalcula en _load

  int _selectedMonthIdx = 0;
  int _currentGameweek = 1;
  List<DateTime> _availableMonths = [];
  Map<String, List<_CalDayItem>> _byMonth = {};
  Map<String, db.TrainingDay> _trainingDays = {}; // fecha ISO -> TrainingDay
  final _uuid = const Uuid();

  final ScrollController _pillsController = ScrollController();
  // Pill width is computed dynamically in build via Responsive — no hardcoded value needed.

  static const List<String> _monthNames = [
    '',
    'Ene',
    'Feb',
    'Mar',
    'Abr',
    'May',
    'Jun',
    'Jul',
    'Ago',
    'Sep',
    'Oct',
    'Nov',
    'Dic',
  ];
  static const List<String> _monthNamesFull = [
    '',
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _pillsController.dispose();
    super.dispose();
  }

  void _scrollToPill(int idx, {double pillWidth = 84.0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_pillsController.hasClients) return;
      final screenW = _pillsController.position.viewportDimension;
      final target = (idx * pillWidth) - (screenW / 2) + (pillWidth / 2);
      final maxScroll = _pillsController.position.maxScrollExtent;
      _pillsController.animateTo(
        target.clamp(0.0, maxScroll).toDouble(),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    });
  }

  String _monthKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  /// Extrae el número de gameweek de un matchDate ("GW01" -> 1)
  int? _extractGameweek(String matchDate) {
    final match = RegExp(r'GW(\d+)').firstMatch(matchDate);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    return null;
  }

  /// Calcula la fecha real del partido basándose en el gameweek
  DateTime _calculateMatchDate(int gameweek) {
    // Cada gameweek es 7 días después de la anterior
    return _seasonStart.add(Duration(days: (gameweek - 1) * 7));
  }

  /// Calcula a qué jornada pertenece una fecha dentro de la temporada.
  /// Usado para vincular planificación de entrenamiento del calendario
  /// con el `TrainingWeek` que aplica TimeManager.
  int _gameweekFromDate(DateTime date) {
    final days = date.difference(_seasonStart).inDays;
    if (days < 0) return 1;
    // Semana 0..6 => GW1, 7..13 => GW2, etc.
    return (days ~/ 7) + 1;
  }

  /// Obtiene el año de inicio de temporada desde strings como:
  /// - "2024/2025"
  /// - "2024/25"
  int _seasonStartYearFromString(String? season) {
    final raw = (season ?? '').trim();
    if (raw.isEmpty) return 2024;
    final parts = raw.split('/');
    if (parts.isEmpty) return 2024;
    final year = int.tryParse(parts.first);
    return year ?? 2024;
  }

  Future<void> _load() async {
    final dataManager = DataManagerProvider.of(context);

    // Determine the season window. Default matches the rest of the app (2024/2025).
    final gameStateForSeason = await dataManager.gameStateRepository
        .getGameState();
    if (!mounted) return;

    final seasonStartYear = _seasonStartYearFromString(
      gameStateForSeason?.currentSeason,
    );
    _seasonStart = DateTime(seasonStartYear, 8, 15);
    final seasonEnd = DateTime(seasonStartYear + 1, 5, 31);

    // Always build the month scaffolding so the UI doesn't look "wiped".
    final months = <DateTime>[];
    final byMonth = <String, List<_CalDayItem>>{};
    DateTime currentMonth = DateTime(seasonStartYear, 8, 1);
    while (currentMonth.isBefore(seasonEnd) ||
        (currentMonth.year == seasonEnd.year && currentMonth.month == 5)) {
      final key = _monthKey(currentMonth);
      months.add(currentMonth);
      byMonth[key] = [];

      final lastDayOfMonth = DateTime(
        currentMonth.year,
        currentMonth.month + 1,
        0,
      ).day;
      for (int day = 1; day <= lastDayOfMonth; day++) {
        final date = DateTime(currentMonth.year, currentMonth.month, day);
        byMonth[key]!.add(_CalDayItem(date: date));
      }

      currentMonth = DateTime(currentMonth.year, currentMonth.month + 1, 1);
    }

    try {
      final gameState = gameStateForSeason;

      _teamId = gameState?.teamId ?? '';
      final currentGameweek = gameState?.currentGameweek ?? 1;
      _currentGameweek = currentGameweek;
      _currentGameDate = _calculateMatchDate(currentGameweek);

      // Matches are optional for rendering the calendar.
      final matchByDate = <String, db.Matche>{};
      try {
        // TEM-05-FIX: filtrar por equipo en la query (antes getAllMatches()
        // sin filtro devolvía solo 100 de los 380 partidos de la liga → el
        // calendario del usuario salía incompleto).
        final allMatches = await dataManager.matchRepository.getAllMatches(
          limit: 500,
          teamId: _teamId,
        );
        final compId = widget.competitionId;

        for (final m in allMatches) {
          final myTeam = m.homeTeamId == _teamId || m.awayTeamId == _teamId;
          if (!myTeam) continue;

          if (compId != null && compId.isNotEmpty && m.competition != compId) {
            continue;
          }

          final gw = _extractGameweek(m.matchDate);
          if (gw == null) continue;
          final realDate = _calculateMatchDate(gw);
          final dateKey = realDate.toIso8601String().substring(0, 10);
          matchByDate[dateKey] = m;
        }
      } catch (e) {
        debugPrint('❌ Error loading matches for calendar: $e');
      }

      // Training days are optional too.
      try {
        await _loadTrainingDays();
      } catch (e) {
        debugPrint('❌ Error loading training days for calendar: $e');
      }

      // Merge matches into the prebuilt month grid.
      for (final entry in byMonth.entries) {
        final items = entry.value;
        for (int i = 0; i < items.length; i++) {
          final dateKey = items[i].date.toIso8601String().substring(0, 10);
          final match = matchByDate[dateKey];
          if (match != null) {
            items[i] = _CalDayItem(date: items[i].date, match: match);
          }
        }
      }

      int defaultIdx = 0;
      for (int i = 0; i < months.length; i++) {
        if (months[i].year == _currentGameDate.year &&
            months[i].month == _currentGameDate.month) {
          defaultIdx = i;
          break;
        }
      }

      if (!mounted) return;
      setState(() {
        _availableMonths = months;
        _byMonth = byMonth;
        _selectedMonthIdx = defaultIdx;
        _loadError = null;
        _loading = false;
      });
      _scrollToPill(defaultIdx);
    } catch (e, st) {
      debugPrint('❌ Error loading calendar: $e\n$st');
      if (!mounted) return;
      setState(() {
        _availableMonths = months;
        _byMonth = byMonth;
        _selectedMonthIdx = 0;
        _loadError = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.background(context);
    final textP = AppColors.textP(context);

    // Título dinámico según el filtro
    String title = 'CALENDARIO';
    if (widget.competitionFilter != null) {
      title = 'CALENDARIO · ${widget.competitionFilter!.toUpperCase()}';
    }

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            FmTopBar(title: title, onBack: () => Navigator.pop(context)),
            if (_loading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (_loadError != null)
              Expanded(
                child: Center(
                  child: Text(
                    'Error cargando calendario: $_loadError',
                    style: TextStyle(color: textP),
                  ),
                ),
              )
            else if (_availableMonths.isEmpty)
              Expanded(
                child: Center(
                  child: Text(
                    'Calendario no disponible.',
                    style: TextStyle(color: textP),
                  ),
                ),
              )
            else ...[
              _buildMonthSelector(),
              Expanded(child: _buildMonthView()),
            ],
          ],
        ),
      ),
    );
  }

  /// Cuenta partidos en un mes específico
  int _countMatchesInMonth(DateTime month) {
    final key = _monthKey(month);
    final items = _byMonth[key] ?? [];
    return items.where((item) => item.isMatch).length;
  }

  Widget _buildMonthSelector() {
    final bg = AppColors.background(context);
    final r = Responsive.of(context);
    final pillWidth = r.s(84);
    return Container(
      color: bg,
      padding: EdgeInsets.symmetric(vertical: r.s(10)),
      child: SingleChildScrollView(
        controller: _pillsController,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: r.s(16)),
        child: Row(
          children: List.generate(_availableMonths.length, (i) {
            final month = _availableMonths[i];
            final isSelected = i == _selectedMonthIdx;
            final matchCount = _countMatchesInMonth(month);

            return GestureDetector(
              onTap: () {
                setState(() => _selectedMonthIdx = i);
                _scrollToPill(i, pillWidth: pillWidth);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: pillWidth,
                margin: EdgeInsets.only(right: r.s(8)),
                padding: EdgeInsets.symmetric(
                  horizontal: r.s(10),
                  vertical: r.s(8),
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primary
                      : AppColors.surface(context),
                  borderRadius: BorderRadius.circular(r.s(20)),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.primary
                        : AppColors.div(context),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _monthNames[month.month],
                      style: TextStyle(
                        fontSize: r.sp(13),
                        fontWeight: FontWeight.w700,
                        color: isSelected
                            ? Colors.white
                            : AppColors.textP(context),
                      ),
                    ),
                    Text(
                      '${month.year}',
                      style: TextStyle(
                        fontSize: r.sp(10),
                        color: isSelected
                            ? Colors.white70
                            : AppColors.textS(context),
                      ),
                    ),
                    if (matchCount > 0)
                      Container(
                        margin: EdgeInsets.only(top: r.s(3)),
                        padding: EdgeInsets.symmetric(
                          horizontal: r.s(6),
                          vertical: r.s(2),
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.white.withValues(alpha: 0.2)
                              : AppColors.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(r.s(8)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.sports_soccer,
                              size: r.icon(10),
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.primary,
                            ),
                            SizedBox(width: r.s(2)),
                            Text(
                              '$matchCount',
                              style: TextStyle(
                                fontSize: r.sp(9),
                                fontWeight: FontWeight.bold,
                                color: isSelected
                                    ? Colors.white
                                    : AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildMonthView() {
    final month = _availableMonths[_selectedMonthIdx];
    final key = _monthKey(month);
    final items = _byMonth[key] ?? [];
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final matchCount = _countMatchesInMonth(month);
    final trainingDays = items.where((item) {
      if (item.isMatch) return false;
      final dk = item.date.toIso8601String().substring(0, 10);
      return _trainingDays.containsKey(dk);
    }).length;
    final weeks = <List<_CalDayItem>>[];
    List<_CalDayItem> currentWeek = [];
    for (final day in items) {
      if (currentWeek.isEmpty && day.date.weekday != DateTime.monday) {
        for (int i = 1; i < day.date.weekday; i++) {
          currentWeek.add(
            _CalDayItem(
              date: day.date.subtract(Duration(days: day.date.weekday - i)),
            ),
          );
        }
      }
      currentWeek.add(day);
      if (day.date.weekday == DateTime.sunday) {
        weeks.add(currentWeek);
        currentWeek = [];
      }
    }
    if (currentWeek.isNotEmpty) weeks.add(currentWeek);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8, top: 4),
          child: Text(
            '${_monthNamesFull[month.month]} ${month.year}',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: textP,
            ),
          ),
        ),
        // Resumen del mes
        Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surface(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.div(context)),
          ),
          child: Row(
            children: [
              _buildMonthStat(
                Icons.sports_soccer,
                '$matchCount',
                'Partidos',
                AppColors.primary,
                textP,
                textS,
              ),
              const SizedBox(width: 16),
              _buildMonthStat(
                Icons.fitness_center,
                '$trainingDays',
                'Entrenamientos',
                const Color(0xFF10B981),
                textP,
                textS,
              ),
            ],
          ),
        ),
        _buildDayHeader(textS),
        const SizedBox(height: 4),
        ...weeks.map((week) => _buildDayRow(week)),
      ],
    );
  }

  Widget _buildMonthStat(
    IconData icon,
    String value,
    String label,
    Color color,
    Color textP,
    Color textS,
  ) {
    return Expanded(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textP,
                  ),
                ),
                Text(label, style: TextStyle(fontSize: 11, color: textS)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayRow(List<_CalDayItem> week) {
    final textS = AppColors.textS(context);
    final textP = AppColors.textP(context);
    return Row(
      children: List.generate(7, (i) {
        if (i >= week.length) {
          return Expanded(child: Container());
        }
        final day = week[i];
        final isToday = _isSameDay(day.date, _currentGameDate);
        final isPast = day.date.isBefore(_currentGameDate) && !isToday;
        final isOutOfSeason = day.date.isBefore(
          _seasonStart,
        ); // Antes del inicio de temporada
        final isMatch = day.isMatch;
        final dateKey = day.date.toIso8601String().substring(0, 10);
        final training = _trainingDays[dateKey];
        final hasTraining = training != null;

        Color bgColor = Colors.transparent;
        Color borderColor = AppColors.div(context);
        IconData? icon;
        Color? iconColor;
        double opacity = 1.0;

        // Detect if this is the user's current-gameweek pending match
        final isUpcomingUserMatch =
            isMatch &&
            !isPast &&
            (day.match!.homeTeamId == _teamId ||
                day.match!.awayTeamId == _teamId) &&
            day.match!.status != 'finished' &&
            (_extractGameweek(day.match!.matchDate) ?? 0) == _currentGameweek;

        if (isOutOfSeason) {
          // Días fuera de temporada: muy apagados
          opacity = 0.2;
          bgColor = Colors.transparent;
          borderColor = AppColors.div(context).withValues(alpha: 0.3);
        } else if (isMatch) {
          if (isUpcomingUserMatch) {
            bgColor = AppColors.accent.withValues(alpha: 0.18);
            borderColor = AppColors.accent;
          } else {
            bgColor = AppColors.primary.withValues(alpha: isPast ? 0.06 : 0.12);
          }
          icon = Icons.sports_soccer_rounded;
          iconColor = isUpcomingUserMatch
              ? AppColors.accent
              : AppColors.primary.withValues(alpha: isPast ? 0.4 : 1.0);
          opacity = isPast ? 0.5 : 1.0;
        } else if (hasTraining) {
          // Mostrar ícono según tipo de entrenamiento
          final color = _getTrainingColor(training.focus ?? 'rest');
          bgColor = color.withValues(alpha: isPast ? 0.04 : 0.08);
          icon = _getTrainingIcon(training.focus ?? 'rest');
          iconColor = color.withValues(alpha: isPast ? 0.4 : 1.0);
          opacity = isPast ? 0.5 : 1.0;
        } else if (isPast) {
          opacity = 0.5;
        }

        return Expanded(
          child: Opacity(
            opacity: opacity,
            child: GestureDetector(
              // Taps: partido → ver/jugar, entrenamiento → planificar, fuera de temporada → nada
              // FIX-AUDIT-A6(cal): también bloqueamos los días PASADOS para
              // planificar entrenamiento. Antes solo isOutOfSeason bloqueaba:
              // se podía re-planificar el foco de semanas ya jugadas y
              // sobrescribir TrainingWeeks históricas retroactivamente.
              onTap: (isOutOfSeason || (isPast && !isMatch))
                  ? null
                  : (isMatch
                        ? () => _showMatchDialog(day.match!)
                        : () => _showTrainingDialog(day.date)),
              child: Container(
                margin: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isToday
                        ? AppColors.primary
                        : (isUpcomingUserMatch
                              ? AppColors.accent
                              : borderColor),
                    width: (isToday || isUpcomingUserMatch) ? 2 : 1,
                  ),
                ),
                height: 48,
                child: Stack(
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${day.date.day}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: isToday
                                ? AppColors.primary
                                : (isUpcomingUserMatch
                                      ? AppColors.accent
                                      : (isMatch || hasTraining
                                            ? textP
                                            : textS)),
                            decoration: (isPast && !isOutOfSeason)
                                ? TextDecoration.lineThrough
                                : null,
                            decorationThickness: 2,
                          ),
                        ),
                        if (icon != null)
                          Icon(icon, size: 14, color: iconColor),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Color _getTrainingColor(String focus) {
    switch (focus) {
      case 'attack':
        return const Color(0xFFDC2626);
      case 'defense':
        return const Color(0xFF2563EB);
      case 'physical':
        return const Color(0xFFF59E0B);
      case 'technique':
        return const Color(0xFF8B5CF6);
      case 'rest':
        return const Color(0xFF10B981);
      default:
        return const Color(0xFF6B7280);
    }
  }

  IconData _getTrainingIcon(String focus) {
    switch (focus) {
      case 'attack':
        return Icons.flash_on;
      case 'defense':
        return Icons.shield;
      case 'physical':
        return Icons.fitness_center;
      case 'technique':
        return Icons.star;
      case 'rest':
        return Icons.hotel;
      default:
        return Icons.fitness_center;
    }
  }

  Widget _buildDayHeader(Color textS) {
    const days = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
    return Row(
      children: days
          .map(
            (d) => Expanded(
              child: Center(
                child: Text(
                  d,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: textS,
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Carga los días de entrenamiento guardados
  Future<void> _loadTrainingDays() async {
    final dataManager = DataManagerProvider.of(context);
    final userId = dataManager.firebaseService.localUserId;
    if (userId == null) return;

    if (_teamId.isEmpty) return;

    final query = dataManager.database.select(dataManager.database.trainingDays)
      ..where((t) => t.userId.equals(userId) & t.teamId.equals(_teamId));

    final days = await query.get();

    if (!mounted) return;
    setState(() {
      _trainingDays = {
        for (var day in days) day.date.toIso8601String().substring(0, 10): day,
      };
    });
  }

  /// Muestra diálogo para seleccionar tipo de entrenamiento/descanso
  /// Muestra información del partido y permite jugarlo si es el próximo pendiente
  Future<void> _showMatchDialog(db.Matche match) async {
    final gw = _extractGameweek(match.matchDate) ?? 0;
    final isFinished = match.status == 'finished';
    final isCurrentGW = gw == _currentGameweek;
    final isMyTeam = match.homeTeamId == _teamId || match.awayTeamId == _teamId;
    final isHome = match.homeTeamId == _teamId;

    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final surf = AppColors.surface(context);
    final primary = AppColors.primary;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          backgroundColor: surf,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Column(
            children: [
              Icon(
                isFinished
                    ? Icons.check_circle_outline
                    : Icons.sports_soccer_rounded,
                size: 32,
                color: isFinished ? AppColors.green : primary,
              ),
              const SizedBox(height: 8),
              Text(
                isFinished ? 'RESULTADO' : 'PRÓXIMO PARTIDO',
                style: TextStyle(
                  fontSize: 14,
                  letterSpacing: 1.2,
                  color: textS,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: Text(
                      match.homeTeamName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: isMyTeam && isHome ? primary : textP,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      isFinished
                          ? '${match.homeScore ?? 0} - ${match.awayScore ?? 0}'
                          : 'VS',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: isFinished ? AppColors.green : primary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      match.awayTeamName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: isMyTeam && !isHome ? primary : textP,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Jornada $gw  ·  ${isHome ? 'Local' : 'Visitante'}',
                style: TextStyle(fontSize: 12, color: textS),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text('Cerrar', style: TextStyle(color: textS)),
            ),
            if (!isFinished && isCurrentGW && isMyTeam)
              ElevatedButton.icon(
                // DOUBLE-TAP-FIX: guard anti doble pop (patrón F3-11-FIX).
                // Antes un 2º toque rápido hacía pop del diálogo Y de la
                // pantalla debajo, abortando la navegación al partido.
                onPressed: () async {
                  if (_launchingMatch) return;
                  _launchingMatch = true;
                  try {
                    Navigator.pop(dialogCtx);
                    if (!mounted) return;
                    await pushScreenOnce(
                      context,
                      (_) => LiveMatchScreen(match: match),
                    );
                    if (mounted) await _load();
                  } finally {
                    _launchingMatch = false;
                  }
                },
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('JUGAR'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _showTrainingDialog(DateTime date) async {
    if (_teamId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Inicia una carrera antes de planificar entrenamientos',
          ),
        ),
      );
      return;
    }

    final dateKey = date.toIso8601String().substring(0, 10);
    final currentTraining = _trainingDays[dateKey];

    final result = await showDialog<String>(
      context: context,
      builder: (context) => _TrainingSelectionDialog(
        date: date,
        currentFocus: currentTraining?.focus,
      ),
    );

    if (result == null) return;

    if (result == 'remove') {
      // Eliminar entrenamiento
      await _removeTraining(date);
    } else {
      // Guardar entrenamiento
      await _saveTraining(date, result);
    }
  }

  /// Guarda un día de entrenamiento
  Future<void> _saveTraining(DateTime date, String focus) async {
    final dataManager = DataManagerProvider.of(context);
    final userId = dataManager.firebaseService.localUserId;
    if (userId == null) return;

    if (_teamId.isEmpty) return;

    // FIX-AUDIT-A6(cal): defensa en profundidad — rechazar fechas ANTERIORES
    // a la fecha de juego actual. El tap ya está bloqueado para días pasados,
    // pero si el calendario quedara desfasado respecto al GameState (o una
    // futura llamada omita el guard de UI), aquí evitamos sobrescribir
    // TrainingWeeks históricas ya aplicadas.
    final gameToday = _calculateMatchDate(_currentGameweek);
    if (_currentGameweek > 1 && date.isBefore(gameToday)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No puedes planificar entrenamiento en semanas pasadas.'),
            backgroundColor: AppColors.red,
          ),
        );
      }
      return;
    }

    final dateKey = date.toIso8601String().substring(0, 10);
    final existing = _trainingDays[dateKey];
    final now = DateTime.now();

    if (existing != null) {
      // Actualizar
      await (dataManager.database.update(
        dataManager.database.trainingDays,
      )..where((t) => t.id.equals(existing.id))).write(
        db.TrainingDaysCompanion(
          focus: drift.Value(focus),
          updatedAt: drift.Value(now),
        ),
      );
    } else {
      // Crear nuevo
      final id = _uuid.v4();
      await dataManager.database
          .into(dataManager.database.trainingDays)
          .insert(
            db.TrainingDaysCompanion(
              id: drift.Value(id),
              teamId: drift.Value(_teamId),
              userId: drift.Value(userId),
              date: drift.Value(date),
              focus: drift.Value(focus),
              applied: const drift.Value(false),
              createdAt: drift.Value(now),
              updatedAt: drift.Value(now),
            ),
          );
    }

    // Vincular con entrenamiento semanal (TimeManager lee TrainingWeek).
    // Regla simple: la última selección dentro de la semana define el foco.
    final gw = _gameweekFromDate(date);
    await dataManager.trainingWeekRepository.saveTrainingWeek(
      teamId: _teamId,
      gameweek: gw,
      trainingFocus: focus,
    );

    await _loadTrainingDays();
  }

  /// Elimina un día de entrenamiento
  Future<void> _removeTraining(DateTime date) async {
    final dataManager = DataManagerProvider.of(context);
    if (_teamId.isEmpty) return;

    final dateKey = date.toIso8601String().substring(0, 10);
    final existing = _trainingDays[dateKey];

    if (existing != null) {
      await (dataManager.database.delete(
        dataManager.database.trainingDays,
      )..where((t) => t.id.equals(existing.id))).go();

      // Refrescar primero para saber qué queda en esa semana.
      await _loadTrainingDays();

      // Mantener coherencia con TrainingWeek:
      // - Si aún hay otro día de entrenamiento en la misma semana, usamos su focus.
      // - Si no hay ninguno, eliminamos la TrainingWeek si no estaba aplicada.
      final gw = _gameweekFromDate(date);
      db.TrainingDay? remaining;
      for (final day in _trainingDays.values) {
        if (_gameweekFromDate(day.date) == gw) {
          remaining = day;
          break;
        }
      }

      if (remaining != null && (remaining.focus ?? '').isNotEmpty) {
        await dataManager.trainingWeekRepository.saveTrainingWeek(
          teamId: _teamId,
          gameweek: gw,
          trainingFocus: remaining.focus!,
        );
      } else {
        final week = await dataManager.trainingWeekRepository.getTrainingWeek(
          _teamId,
          gw,
        );
        if (week != null && !week.applied) {
          await dataManager.trainingWeekRepository.deleteTrainingWeek(week.id);
        }
      }
    }
  }
}

/// Diálogo para seleccionar tipo de entrenamiento
class _TrainingSelectionDialog extends StatelessWidget {
  final DateTime date;
  final String? currentFocus;

  const _TrainingSelectionDialog({required this.date, this.currentFocus});

  @override
  Widget build(BuildContext context) {
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    return AlertDialog(
      backgroundColor: AppColors.surface(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Column(
        children: [
          Icon(Icons.fitness_center, size: 32, color: AppColors.primary),
          const SizedBox(height: 8),
          Text(
            '${date.day} de ${_monthName(date.month)}',
            style: TextStyle(fontSize: 18, color: textP),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildOption(
              context,
              'attack',
              '⚔️ Ataque',
              'Mejora técnica y velocidad',
              const Color(0xFFDC2626),
              textP,
              textS,
            ),
            const SizedBox(height: 8),
            _buildOption(
              context,
              'defense',
              '🛡️ Defensa',
              'Mejora físico y táctica',
              const Color(0xFF2563EB),
              textP,
              textS,
            ),
            const SizedBox(height: 8),
            _buildOption(
              context,
              'physical',
              '💪 Físico',
              'Mejora resistencia',
              const Color(0xFFF59E0B),
              textP,
              textS,
            ),
            const SizedBox(height: 8),
            _buildOption(
              context,
              'technique',
              '🎯 Técnica',
              'Mejora habilidades',
              const Color(0xFF8B5CF6),
              textP,
              textS,
            ),
            const SizedBox(height: 8),
            _buildOption(
              context,
              'rest',
              '😴 Descanso',
              'Recupera forma',
              const Color(0xFF10B981),
              textP,
              textS,
            ),
            if (currentFocus != null) ...[
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => Navigator.pop(context, 'remove'),
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                label: const Text(
                  'Eliminar entrenamiento',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancelar', style: TextStyle(color: textS)),
        ),
      ],
    );
  }

  Widget _buildOption(
    BuildContext context,
    String value,
    String title,
    String description,
    Color color,
    Color textP,
    Color textS,
  ) {
    final isSelected = currentFocus == value;

    return InkWell(
      onTap: () => Navigator.pop(context, value),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? color : AppColors.div(context),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? color : textP,
                    ),
                  ),
                  Text(
                    description,
                    style: TextStyle(fontSize: 11, color: textS),
                  ),
                ],
              ),
            ),
            if (isSelected) Icon(Icons.check_circle, color: color, size: 20),
          ],
        ),
      ),
    );
  }

  String _monthName(int month) {
    const names = [
      '',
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
    return names[month];
  }
}
