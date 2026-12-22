import '../../data/repositories/transfer_ledger.dart';
import 'package:flutter/material.dart';
import '../../core/constants/game_constants.dart';
import '../../core/logging/app_logger.dart';
import '../../core/services/game_clock.dart';
import '../../core/theme/app_colors.dart';
import '../../core/navigation/fm_main_nav.dart';
import '../../core/ui/fm_bottom_nav_bar.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

// ─── Financial Summary Model ──────────────────────────────────────────────────

class _FinanceSummary {
  final List<db.Player> players;
  final List<db.Contract> contracts;
  late final ledger = TransferLedger(transactions);
  final List<db.Transaction> transactions;
  final List<db.Contract> expiringContracts;
  final db.League? leagueEntry;

  _FinanceSummary({
    required this.players,
    required this.contracts,
    required this.transactions,
    this.expiringContracts = const [],
    this.leagueEntry,
  });

  /// Total squad market value in millions (rounded)
  int get squadMarketValueM =>
      (players.fold(0, (s, p) => s + p.marketValue) / 1000000).round();

  /// Weeks the current budget can sustain wages (999 = practically unlimited)
  int budgetRunwayWeeks(int budgetM) {
    if (effectiveWeeklyWageBill <= 0) return 999;
    return ((budgetM * 1000000) / effectiveWeeklyWageBill).floor();
  }

  /// Projected season prize income based on league position (millions)
  int get projectedPrizeM {
    final pos = leagueEntry?.position;
    if (pos == null) return 0;
    if (pos == 1) return 15;
    if (pos <= 4) return 10;
    if (pos <= 8) return 5;
    if (pos <= 14) return 2;
    return -5; // relegation zone
  }

  /// Players in expiring contracts (matched by playerId)
  List<({db.Player player, db.Contract contract})> get expiringWithPlayers {
    final playerMap = {for (final p in players) p.id: p};
    return expiringContracts
        .where((c) => playerMap.containsKey(c.playerId))
        .map((c) => (player: playerMap[c.playerId]!, contract: c))
        .toList()
      ..sort(
        (a, b) =>
            (a.contract.endDate ?? '').compareTo(b.contract.endDate ?? ''),
      );
  }

  int get weeklyWageBillFromPlayers => players.fold(0, (s, p) => s + p.salary);
  int get weeklyWageBillFromContracts =>
      contracts.fold(0, (s, c) => s + c.salaryWeekly);
  int get effectiveWeeklyWageBill => contracts.isNotEmpty
      ? weeklyWageBillFromContracts
      : weeklyWageBillFromPlayers;
  int get annualWageBill => effectiveWeeklyWageBill * 52;
  int get monthlyWageBill => (effectiveWeeklyWageBill * 52 / 12).round();
  int get annualWageBillM => (annualWageBill / 1000000).round();

  List<db.Player> get topEarners {
    final sorted = List<db.Player>.from(players)
      ..sort((a, b) => b.salary.compareTo(a.salary));
    return sorted.take(5).toList();
  }

  Map<String, int> get salaryByPositionGroup {
    final map = <String, int>{};
    for (final p in players) {
      final group = _positionGroup(p.position);
      map[group] = (map[group] ?? 0) + p.salary;
    }
    return map;
  }

  static String _positionGroup(String pos) {
    switch (pos.toLowerCase()) {
      case 'portero':
      case 'gk':
        return 'Porteros';
      case 'defensa':
      case 'cb':
      case 'lb':
      case 'rb':
      case 'lwb':
      case 'rwb':
        return 'Defensas';
      case 'medio':
      case 'cdm':
      case 'cm':
      case 'cam':
      case 'lm':
      case 'rm':
        return 'Centrocampistas';
      default:
        return 'Delanteros';
    }
  }

  List<db.Transaction> get acceptedSignings => ledger.purchases;
  List<db.Transaction> get acceptedSales => ledger.sales;
  int get transferSpendingM => ledger.spent.round();
  int get transferIncomeM => ledger.earned.round();
  int get netTransferM => transferIncomeM - transferSpendingM;
}

// ─── Main Screen ──────────────────────────────────────────────────────────────

class FinancesScreen extends StatefulWidget {
  const FinancesScreen({super.key});

  @override
  State<FinancesScreen> createState() => _FinancesScreenState();
}

class _FinancesScreenState extends State<FinancesScreen> {
  // Cache para evitar recrear el Future en cada rebuild
  Future<_FinanceSummary>? _summaryFuture;
  String? _cachedTeamId;
  String? _cachedLeagueId;

  // Flag para prevenir actualizaciones después de dispose
  bool _isDisposed = false;

  // Filter state
  String _filterType = 'all'; // 'all', 'income', 'expense'
  String _filterCategory =
      'all'; // 'all' | clave de _categoryGroups (no categoría cruda)
  String _filterPeriod = 'all'; // 'all', 'season', 'month'

  // FIN-FIX: grupos de categorías REALES escritas en la tabla transactions.
  // Antes el diálogo ofrecía 'salary'/'sponsorship', categorías que nunca se
  // escriben → filtros siempre vacíos. Los salarios viven dentro de
  // 'weekly_balance' (FIN-08-FIX).
  static const Map<String, Set<String>> _categoryGroups = {
    'transfer': transferCategories,
    'weekly_balance': {'weekly_balance'},
    'prize': {'prize', 'objectives'},
    'club': {'club_upgrade', 'facilities', 'youth_academy', 'scouting'},
  };

  static const Map<String, String> _categoryGroupLabels = {
    'transfer': 'Transferencias',
    'weekly_balance': 'Balance semanal',
    'prize': 'Premios',
    'club': 'Club y cantera',
  };

  Future<_FinanceSummary> _loadFinanceSummary(
    DataManager dataManager,
    String? teamId,
    String? leagueId,
  ) async {
    // Sin equipo cargado (partida no inicializada): devolver resumen vacío.
    // Evita cargar toda la BD (y resultados incoherentes) en tests o estados iniciales.
    if (teamId == null || teamId.isEmpty) {
      return _FinanceSummary(
        players: [],
        contracts: [],
        transactions: [],
        expiringContracts: [],
        leagueEntry: null,
      );
    }

    // Cargar solo los jugadores del equipo del usuario, no toda la liga
    final players = await dataManager.playerRepository.getPlayersByTeam(teamId);

    // Parallel load of all finance data
    final results = await Future.wait([
      dataManager.contractRepository.getActiveContracts(),
      dataManager.transactionRepository.getAllTransactions(),
      dataManager.contractRepository.getExpiringContracts(6),
      if (leagueId != null && leagueId.isNotEmpty)
        dataManager.leagueRepository.getTeamLeagueEntry(leagueId, teamId)
      else
        Future.value(null),
    ]);

    final playerIds = players.map((p) => p.id).toSet();

    final activeContracts = (results[0] as List<db.Contract>)
        .where((c) => playerIds.contains(c.playerId))
        .toList();

    final expiringContracts = (results[2] as List<db.Contract>)
        .where((c) => playerIds.contains(c.playerId))
        .toList();

    return _FinanceSummary(
      players: players,
      contracts: activeContracts,
      transactions: results[1] as List<db.Transaction>,
      expiringContracts: expiringContracts,
      leagueEntry: results[3] as db.League?,
    );
  }

  List<db.Transaction> _applyFilters(
    List<db.Transaction> transactions,
    db.GameState? gameState,
  ) {
    var filtered = transactions;

    // Filter by type
    if (_filterType != 'all') {
      filtered = filtered.where((t) => t.type == _filterType).toList();
    }

    // FIN-FIX: filtrar por GRUPOS de categorías reales de la BD. Antes se
    // comparaba contra categorías que nunca se escriben ('salary',
    // 'sponsorship'), con lo que esos filtros devolvían siempre vacío.
    // Los salarios viven dentro de 'weekly_balance' (FIN-08-FIX).
    if (_filterCategory != 'all') {
      final group = _categoryGroups[_filterCategory];
      if (group != null && group.isNotEmpty) {
        filtered = filtered.where((t) => group.contains(t.category)).toList();
      }
    }

    final season = _filterPeriod == 'season';
    if ((season && gameState != null) || _filterPeriod == 'month') {
      final today = gameState == null
          ? DateTime.now()
          : GameClock.now(
              currentSeason: gameState.currentSeason,
              currentGameweek: gameState.currentGameweek,
            );
      final start = season
          ? GameClock.seasonStart(gameState?.currentSeason)
          : null;
      filtered = filtered
          .where(
            (t) =>
                inFinancePeriod(t.transactionDate, today, seasonStart: start),
          )
          .toList();
    }
    return filtered;
  }

  String _getFilterLabel() {
    if (_filterPeriod == 'season') return 'Esta temporada';
    if (_filterPeriod == 'month') return 'Este mes';
    if (_filterType == 'income') return 'Solo ingresos';
    if (_filterType == 'expense') return 'Solo gastos';
    if (_filterCategory != 'all') {
      return _categoryGroupLabels[_filterCategory] ?? 'Filtrado';
    }
    return 'Todas';
  }

  @override
  void dispose() {
    _isDisposed = true;
    _summaryFuture = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dataManager = DataManagerProvider.of(context);

    final Color primary = AppColors.primary;
    final Color success = AppColors.green;
    final Color danger = AppColors.red;
    final Color bg = AppColors.background(context);
    final Color surf = AppColors.surface(context);
    final Color textP = AppColors.textP(context);
    final Color textS = AppColors.textS(context);
    final Color borderCol = AppColors.div(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            FmTopBar(
              title: 'FINANZAS',
              onBack: () => Navigator.pop(context),
              trailing: IconButton(
                icon: Icon(Icons.tune_rounded, color: textP),
                onPressed: () => _showFilterDialog(context),
              ),
            ),

            Expanded(
              child: StreamBuilder<db.GameState?>(
                stream: dataManager.gameStateRepository.watchGameState(),
                builder: (context, gsSnapshot) {
                  final gameState = gsSnapshot.data;

                  return FutureBuilder<_FinanceSummary>(
                    future: () {
                      final teamId = gameState?.teamId;
                      final leagueId = gameState?.leagueId;
                      if (_summaryFuture == null ||
                          _cachedTeamId != teamId ||
                          _cachedLeagueId != leagueId) {
                        _summaryFuture = _loadFinanceSummary(
                          dataManager,
                          teamId,
                          leagueId,
                        );
                        _cachedTeamId = teamId;
                        _cachedLeagueId = leagueId;
                      }
                      return _summaryFuture!;
                    }(),
                    builder: (context, summarySnapshot) {
                      // Error handling
                      if (summarySnapshot.hasError) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'Error al cargar resumen financiero',
                              style: TextStyle(color: AppColors.textS(context)),
                            ),
                          ),
                        );
                      }

                      final summary = summarySnapshot.data;
                      final isLoading =
                          summarySnapshot.connectionState ==
                          ConnectionState.waiting;
                      final availableBudgetM = gameState?.fundsMillions ?? 0;
                      final filteredTransactions = _applyFilters(
                        summary?.transactions ?? [],
                        gameState,
                      );

                      return RefreshIndicator(
                        onRefresh: () async {
                          _summaryFuture = null;
                          _cachedTeamId = null;
                          _cachedLeagueId = null;
                          if (!_isDisposed && mounted) {
                            setState(() {});
                          }
                        },
                        color: primary,
                        child: SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.only(bottom: 100),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Season banner
                              if (gameState != null)
                                _buildSeasonBanner(gameState, primary),

                              // Budget Card
                              Padding(
                                padding: const EdgeInsets.all(20),
                                child: isLoading
                                    ? _buildLoadingCard(primary)
                                    : _buildBudgetCard(
                                        primary: primary,
                                        success: success,
                                        danger: danger,
                                        availableBudgetM: availableBudgetM,
                                        weeklyWageBill:
                                            summary?.effectiveWeeklyWageBill ??
                                            0,
                                        transferSpendingM:
                                            summary?.transferSpendingM ?? 0,
                                        transferIncomeM:
                                            summary?.transferIncomeM ?? 0,
                                        playerCount:
                                            summary?.players.length ?? 0,
                                        squadMarketValueM:
                                            summary?.squadMarketValueM ?? 0,
                                      ),
                              ),

                              // Financial Health
                              if (!isLoading)
                                _buildFinancialHealthSection(
                                  availableBudgetM: availableBudgetM,
                                  annualWageBillM:
                                      summary?.annualWageBillM ?? 0,
                                  netTransferM: summary?.netTransferM ?? 0,
                                  budgetRunwayWeeks:
                                      summary?.budgetRunwayWeeks(
                                        availableBudgetM,
                                      ) ??
                                      0,
                                  leagueEntry: summary?.leagueEntry,
                                  projectedPrizeM:
                                      summary?.projectedPrizeM ?? 0,
                                  surf: surf,
                                  borderCol: borderCol,
                                  textP: textP,
                                  textS: textS,
                                  primary: primary,
                                  success: success,
                                  danger: danger,
                                ),

                              // Transfer Activity
                              if (summary != null &&
                                  (summary.acceptedSignings.isNotEmpty ||
                                      summary.acceptedSales.isNotEmpty)) ...[
                                _buildSectionHeader(
                                  'Actividad de contrataciones',
                                  textP,
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    0,
                                    20,
                                    20,
                                  ),
                                  child: _buildTransferActivitySection(
                                    summary: summary,
                                    surf: surf,
                                    borderCol: borderCol,
                                    textP: textP,
                                    textS: textS,
                                    success: success,
                                    danger: danger,
                                  ),
                                ),
                              ],

                              // Salary Section
                              if (summary != null &&
                                  summary.players.isNotEmpty) ...[
                                _buildSectionHeader('Masa salarial', textP),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    0,
                                    20,
                                    20,
                                  ),
                                  child: _buildSalarySection(
                                    summary: summary,
                                    surf: surf,
                                    borderCol: borderCol,
                                    textP: textP,
                                    textS: textS,
                                    primary: primary,
                                    danger: danger,
                                  ),
                                ),
                              ],

                              // Expiring Contracts
                              if (summary != null &&
                                  summary.expiringWithPlayers.isNotEmpty) ...[
                                _buildSectionHeader(
                                  'Contratos por vencer',
                                  textP,
                                  badge: summary.expiringWithPlayers.length,
                                  badgeColor: Colors.orange,
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    0,
                                    20,
                                    20,
                                  ),
                                  child: _buildExpiringContractsSection(
                                    entries: summary.expiringWithPlayers,
                                    surf: surf,
                                    borderCol: borderCol,
                                    textP: textP,
                                    textS: textS,
                                    gameNow: GameClock.now(
                                      currentSeason: gameState?.currentSeason,
                                      currentGameweek:
                                          gameState?.currentGameweek ?? 1,
                                    ),
                                  ),
                                ),
                              ],

                              // Financial History Chart
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  0,
                                  20,
                                  20,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            'Historial financiero',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 20,
                                              fontWeight: FontWeight.w700,
                                              color: textP,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        _buildFilterChip(
                                          textS,
                                          borderCol,
                                          context,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Container(
                                      decoration: BoxDecoration(
                                        color: surf,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: borderCol),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: 0.04,
                                            ),
                                            blurRadius: 8,
                                          ),
                                        ],
                                      ),
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        16,
                                        12,
                                        8,
                                      ),
                                      child: SizedBox(
                                        height: 200,
                                        child: _FinanceChart(
                                          isDark: isDark,
                                          primary: primary,
                                          textS: textS,
                                          borderCol: borderCol,
                                          transactions: filteredTransactions,
                                          budgetM: availableBudgetM,
                                          // CLOCK-FIX: ventana del gráfico
                                          // anclada a la fecha de juego.
                                          referenceDate: GameClock.now(
                                            currentSeason:
                                                gameState?.currentSeason,
                                            currentGameweek:
                                                gameState?.currentGameweek ?? 1,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // Ingresos y Gastos
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  0,
                                  20,
                                  8,
                                ),
                                child: Text(
                                  'Ingresos y gastos',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: textP,
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  0,
                                  20,
                                  0,
                                ),
                                child: _buildCategoryList(
                                  filteredTransactions,
                                  summary,
                                  surf,
                                  borderCol,
                                  textP,
                                  textS,
                                  success,
                                  danger,
                                ),
                              ),
                              _buildIndividualTransactionsList(
                                filteredTransactions,
                                surf,
                                borderCol,
                                textP,
                                textS,
                                success,
                                danger,
                              ),
                            ],
                          ),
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

  // ── Season Banner ─────────────────────────────────────────────────────────

  Widget _buildSeasonBanner(db.GameState gs, Color primary) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: primary.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today, color: primary, size: 18),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Temporada ${gs.currentSeason} • Jornada ${gs.currentGameweek}/${GameConstants.totalGameweeks}',
                style: TextStyle(
                  color: primary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (gs.teamName != null) ...[
              const SizedBox(width: 8),
              // FIX-AUDIT-M5(fin): el nombre iba suelto tras un Spacer: con
              // nombres largos ("Real Sociedad de Fútbol B") la Row
              // desbordaba (rayas amarillas). Flexible+ellipsis.
              Flexible(
                child: Text(
                  gs.teamName!,
                  maxLines: 1,
                  style: TextStyle(
                    color: primary.withValues(alpha: 0.8),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingCard(Color primary) {
    return Container(
      height: 180,
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Center(
        child: CircularProgressIndicator(color: primary, strokeWidth: 2),
      ),
    );
  }

  // ── Budget Card ───────────────────────────────────────────────────────────

  Widget _buildBudgetCard({
    required Color primary,
    required Color success,
    required Color danger,
    required int availableBudgetM,
    required int weeklyWageBill,
    required int transferSpendingM,
    required int transferIncomeM,
    required int playerCount,
    required int squadMarketValueM,
  }) {
    final annualWageM = (weeklyWageBill * 52 / 1000000).toStringAsFixed(1);
    final weeklyFormatted = _formatCurrencyRaw(weeklyWageBill.toDouble());
    final netTransferM = transferIncomeM - transferSpendingM;

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1F2937), Color(0xFF111827)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF374151)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: Stack(
        children: [
          Positioned(
            top: -20,
            right: -20,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: primary.withValues(alpha: 0.12),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.account_balance_rounded,
                    color: Color(0xFF9CA3AF),
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  const Flexible(
                    child: Text(
                      'Presupuesto del Club',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF9CA3AF),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '€ ${availableBudgetM}M',
                style: const TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$playerCount jugadores en plantilla',
                style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _budgetMiniCard(
                      'Salario semanal',
                      weeklyFormatted,
                      false,
                      danger,
                      subtitle: '${annualWageM}M/año',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _budgetMiniCard(
                      'Balance contrataciones',
                      '${netTransferM >= 0 ? '+' : ''}${netTransferM}M',
                      netTransferM >= 0,
                      netTransferM >= 0 ? success : danger,
                      subtitle:
                          '${transferSpendingM}M gasto·${transferIncomeM}M ingreso',
                    ),
                  ),
                ],
              ),
              if (squadMarketValueM > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.diamond_outlined,
                        color: Color(0xFF9CA3AF),
                        size: 14,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Valor de mercado del plantel',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                      ),
                      Text(
                        '€ ${squadMarketValueM}M',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _budgetMiniCard(
    String label,
    String value,
    bool isPositive,
    Color color, {
    String? subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10, color: Color(0xFF9CA3AF)),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                isPositive
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
                color: color,
                size: 13,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 9, color: Color(0xFF6B7280)),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  // ── Financial Health Section ──────────────────────────────────────────────

  Widget _buildFinancialHealthSection({
    required int availableBudgetM,
    required int annualWageBillM,
    required int netTransferM,
    required int budgetRunwayWeeks,
    required int projectedPrizeM,
    required db.League? leagueEntry,
    required Color surf,
    required Color borderCol,
    required Color textP,
    required Color textS,
    required Color primary,
    required Color success,
    required Color danger,
  }) {
    final totalM = availableBudgetM + annualWageBillM;
    final freePct = totalM > 0
        ? (availableBudgetM / totalM).clamp(0.0, 1.0)
        : 1.0;
    final wageRatio = totalM > 0
        ? (annualWageBillM / totalM).clamp(0.0, 1.0)
        : 0.0;

    Color healthColor;
    String healthLabel;
    if (wageRatio > 0.7) {
      healthColor = danger;
      healthLabel = 'Alto riesgo';
    } else if (wageRatio > 0.45) {
      healthColor = Colors.orange;
      healthLabel = 'Moderado';
    } else {
      healthColor = success;
      healthLabel = 'Saludable';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: surf,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderCol),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'Salud financiera',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: textP,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: healthColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    healthLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: healthColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _statRow(
              Icons.account_balance_wallet_rounded,
              'Presupuesto disponible',
              '€ ${availableBudgetM}M',
              primary,
              textP,
              textS,
            ),
            const SizedBox(height: 10),
            _statRow(
              Icons.groups_rounded,
              'Coste salarial anual',
              '€ ${annualWageBillM}M',
              danger,
              textP,
              textS,
            ),
            if (netTransferM != 0) ...[
              const SizedBox(height: 10),
              _statRow(
                netTransferM >= 0
                    ? Icons.trending_up_rounded
                    : Icons.trending_down_rounded,
                'Balance neto de contrataciones',
                '${netTransferM >= 0 ? '+' : ''}€ ${netTransferM}M',
                netTransferM >= 0 ? success : danger,
                textP,
                textS,
              ),
            ],
            // Budget runway
            if (budgetRunwayWeeks < 999) ...[
              const SizedBox(height: 10),
              _statRow(
                Icons.hourglass_bottom_rounded,
                'Autonomía presupuestaria',
                budgetRunwayWeeks >= 52
                    ? '${(budgetRunwayWeeks / 52).toStringAsFixed(1)} años'
                    : '$budgetRunwayWeeks semanas',
                budgetRunwayWeeks < 8
                    ? danger
                    : budgetRunwayWeeks < 20
                    ? Colors.orange
                    : success,
                textP,
                textS,
              ),
            ],
            // League prize projection
            if (leagueEntry != null) ...[
              const SizedBox(height: 10),
              _statRow(
                Icons.emoji_events_rounded,
                'Pos. ${leagueEntry.position}ª · Premio proyectado',
                '${projectedPrizeM >= 0 ? '+' : ''}€ ${projectedPrizeM}M',
                projectedPrizeM >= 5
                    ? success
                    : projectedPrizeM >= 0
                    ? Colors.orange
                    : danger,
                textP,
                textS,
              ),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Presupuesto libre',
                  style: TextStyle(fontSize: 12, color: textS),
                ),
                Text(
                  '${(freePct * 100).toStringAsFixed(0)}%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: healthColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: freePct,
                minHeight: 8,
                backgroundColor: danger.withValues(alpha: 0.15),
                valueColor: AlwaysStoppedAnimation<Color>(healthColor),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'Libre: € ${availableBudgetM}M',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: success),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Salarios: € ${annualWageBillM}M/año',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 10, color: danger),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // ─── Panel de Riesgos y Evaluación de la Directiva ───────────
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color:
                    (availableBudgetM <= 0
                            ? danger
                            : availableBudgetM < 5
                            ? Colors.orange
                            : primary)
                        .withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color:
                      (availableBudgetM <= 0
                              ? danger
                              : availableBudgetM < 5
                              ? Colors.orange
                              : primary)
                          .withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        availableBudgetM <= 0
                            ? Icons.error_rounded
                            : availableBudgetM < 5
                            ? Icons.warning_amber_rounded
                            : Icons.gavel_rounded,
                        color: availableBudgetM <= 0
                            ? danger
                            : availableBudgetM < 5
                            ? Colors.orange
                            : primary,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          availableBudgetM <= 0
                              ? 'RIESGO CRÍTICO: BANCARROTA'
                              : availableBudgetM < 5
                              ? 'ADVERTENCIA DE LA DIRECTIVA'
                              : 'EVALUACIÓN DE LA DIRECTIVA',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: availableBudgetM <= 0
                                ? danger
                                : availableBudgetM < 5
                                ? Colors.orange
                                : textP,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (availableBudgetM <= 0) ...[
                    _buildRiskItem(
                      Icons.person_remove_rounded,
                      'Riesgo de Destitución:',
                      'La aprobación cae rápidamente cada semana.',
                      danger,
                      textS,
                    ),
                    const SizedBox(height: 4),
                    _buildRiskItem(
                      Icons.block_rounded,
                      'Embargo de Fichajes:',
                      'No se permiten nuevas contrataciones ni primas.',
                      danger,
                      textS,
                    ),
                    const SizedBox(height: 4),
                    _buildRiskItem(
                      Icons.trending_down_rounded,
                      'Ventas Forzosas & Recortes:',
                      'La directiva puede liquidar jugadores y recortar 5-15% salarios.',
                      danger,
                      textS,
                    ),
                  ] else if (availableBudgetM < 5 || budgetRunwayWeeks < 8) ...[
                    _buildRiskItem(
                      Icons.hourglass_empty_rounded,
                      'Margen Presupuestario Ajustado:',
                      'Autonomía menor a $budgetRunwayWeeks semanas.',
                      Colors.orange,
                      textS,
                    ),
                    const SizedBox(height: 4),
                    _buildRiskItem(
                      Icons.domain_disabled_rounded,
                      'Restricción en Obras:',
                      'Inversiones en estadio/cantera no recomendadas.',
                      Colors.orange,
                      textS,
                    ),
                  ] else ...[
                    _buildRiskItem(
                      Icons.check_circle_outline_rounded,
                      'Economía Saneada:',
                      'Presupuesto suficiente para fichajes, cantera e instalaciones.',
                      success,
                      textS,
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

  Widget _buildRiskItem(
    IconData icon,
    String title,
    String desc,
    Color iconColor,
    Color textS,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: iconColor),
        const SizedBox(width: 6),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: TextStyle(fontSize: 11, color: textS, height: 1.3),
              children: [
                TextSpan(
                  text: '$title ',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: iconColor,
                  ),
                ),
                TextSpan(text: desc),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _statRow(
    IconData icon,
    String label,
    String value,
    Color color,
    Color textP,
    Color textS,
  ) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 16),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label, style: TextStyle(fontSize: 13, color: textS)),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  // ── Transfer Activity ─────────────────────────────────────────────────────

  Widget _buildTransferActivitySection({
    required _FinanceSummary summary,
    required Color surf,
    required Color borderCol,
    required Color textP,
    required Color textS,
    required Color success,
    required Color danger,
  }) {
    final widgets = <Widget>[];

    // Summary row
    widgets.add(
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: surf,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderCol),
        ),
        child: Row(
          children: [
            Expanded(
              child: _transferStatItem(
                'Gasto contrataciones',
                '€ ${summary.transferSpendingM}M',
                danger,
                Icons.arrow_downward_rounded,
                textS,
              ),
            ),
            Container(width: 1, height: 44, color: borderCol),
            Expanded(
              child: _transferStatItem(
                'Ingresos ventas',
                '€ ${summary.transferIncomeM}M',
                success,
                Icons.arrow_upward_rounded,
                textS,
              ),
            ),
            Container(width: 1, height: 44, color: borderCol),
            Expanded(
              child: _transferStatItem(
                'Balance neto',
                '${summary.netTransferM >= 0 ? '+' : ''}€ ${summary.netTransferM}M',
                summary.netTransferM >= 0 ? success : danger,
                summary.netTransferM >= 0
                    ? Icons.trending_up_rounded
                    : Icons.trending_down_rounded,
                textS,
              ),
            ),
          ],
        ),
      ),
    );

    if (summary.acceptedSignings.isNotEmpty) {
      widgets.add(const SizedBox(height: 14));
      widgets.add(_subHeader('Contrataciones realizadas', danger, textP));
      widgets.add(const SizedBox(height: 8));
      for (final offer in summary.acceptedSignings.take(5)) {
        widgets.add(
          _transferRow(
            offer: offer,
            isExpense: true,
            surf: surf,
            borderCol: borderCol,
            textP: textP,
            textS: textS,
            amountColor: danger,
          ),
        );
        widgets.add(const SizedBox(height: 8));
      }
    }

    if (summary.acceptedSales.isNotEmpty) {
      widgets.add(const SizedBox(height: 6));
      widgets.add(_subHeader('Ventas de jugadores', success, textP));
      widgets.add(const SizedBox(height: 8));
      for (final offer in summary.acceptedSales.take(5)) {
        widgets.add(
          _transferRow(
            offer: offer,
            isExpense: false,
            surf: surf,
            borderCol: borderCol,
            textP: textP,
            textS: textS,
            amountColor: success,
          ),
        );
        widgets.add(const SizedBox(height: 8));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  Widget _transferStatItem(
    String label,
    String value,
    Color color,
    IconData icon,
    Color textS,
  ) {
    return Column(
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(fontSize: 10, color: textS),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: color,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _subHeader(String title, Color color, Color textP) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: textP,
          ),
        ),
      ],
    );
  }

  Widget _transferRow({
    required db.Transaction offer,
    required bool isExpense,
    required Color surf,
    required Color borderCol,
    required Color textP,
    required Color textS,
    required Color amountColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderCol),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: amountColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isExpense
                  ? Icons.person_add_rounded
                  : Icons.person_remove_rounded,
              color: amountColor,
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  offer.description ?? (isExpense ? 'Fichaje' : 'Venta'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: textP,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  offer.transactionDate.toIso8601String().substring(0, 10),
                  style: TextStyle(fontSize: 11, color: textS),
                ),
              ],
            ),
          ),
          Text(
            '${isExpense ? '-' : '+'}€ ${offer.amount.round()}M',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: amountColor,
            ),
          ),
        ],
      ),
    );
  }

  // ── Salary Section ────────────────────────────────────────────────────────

  Widget _buildSalarySection({
    required _FinanceSummary summary,
    required Color surf,
    required Color borderCol,
    required Color textP,
    required Color textS,
    required Color primary,
    required Color danger,
  }) {
    final topEarners = summary.topEarners;
    final weeklyBill = summary.effectiveWeeklyWageBill;

    return Column(
      children: [
        // Stats row
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: surf,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderCol),
          ),
          child: Row(
            children: [
              Expanded(
                child: _salaryStatCol(
                  'Semanal',
                  _formatCurrencyRaw(weeklyBill.toDouble()),
                  danger,
                  textP,
                  textS,
                ),
              ),
              Container(width: 1, height: 40, color: borderCol),
              Expanded(
                child: _salaryStatCol(
                  'Mensual',
                  _formatCurrencyRaw(summary.monthlyWageBill.toDouble()),
                  danger,
                  textP,
                  textS,
                ),
              ),
              Container(width: 1, height: 40, color: borderCol),
              Expanded(
                child: _salaryStatCol(
                  'Plantilla',
                  '${summary.players.length} jug.',
                  primary,
                  textP,
                  textS,
                ),
              ),
            ],
          ),
        ),

        // Salary by position
        if (summary.salaryByPositionGroup.isNotEmpty) ...[
          const SizedBox(height: 12),
          _subHeader('Por posición', danger, textP),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: surf,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderCol),
            ),
            child: Column(
              children: summary.salaryByPositionGroup.entries.map((e) {
                final pct = weeklyBill > 0 ? e.value / weeklyBill : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              e.key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: textP,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '${_formatCurrencyRaw(e.value.toDouble())}/sem  '
                              '(${(pct * 100).toStringAsFixed(0)}%)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: TextStyle(fontSize: 11, color: textS),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 5,
                          backgroundColor: danger.withValues(alpha: 0.1),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            danger.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],

        // Top earners
        if (topEarners.isNotEmpty) ...[
          const SizedBox(height: 12),
          _subHeader('Mayores sueldos', danger, textP),
          const SizedBox(height: 8),
          ...topEarners.asMap().entries.map((entry) {
            final rank = entry.key;
            final player = entry.value;
            final pct = weeklyBill > 0 ? player.salary / weeklyBill : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: surf,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderCol),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: rank == 0
                            ? const Color(0xFFFCD34D).withValues(alpha: 0.2)
                            : danger.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          '${rank + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: rank == 0 ? const Color(0xFFFCD34D) : danger,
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
                            player.name,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textP,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            player.position,
                            style: TextStyle(fontSize: 11, color: textS),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${_formatCurrencyRaw(player.salary.toDouble())}/sem',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: danger,
                          ),
                        ),
                        Text(
                          '${(pct * 100).toStringAsFixed(1)}% nómina',
                          style: TextStyle(fontSize: 10, color: textS),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _salaryStatCol(
    String label,
    String value,
    Color color,
    Color textP,
    Color textS,
  ) {
    return Column(
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: textS)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color,
          ),
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  // ── Section Header ────────────────────────────────────────────────────────

  Widget _buildSectionHeader(
    String title,
    Color textP, {
    int? badge,
    Color? badgeColor,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: textP,
            ),
          ),
          if (badge != null && badge > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: (badgeColor ?? Colors.orange).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$badge',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: badgeColor ?? Colors.orange,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Expiring Contracts Section ────────────────────────────────────────────

  Widget _buildExpiringContractsSection({
    required List<({db.Player player, db.Contract contract})> entries,
    required Color surf,
    required Color borderCol,
    required Color textP,
    required Color textS,
    required DateTime gameNow,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          // Header row
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.orange,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(
                  'Vencen en los próximos 6 meses',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.orange,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ...entries.map((e) {
            final endDate = e.contract.endDate;
            String expiryLabel = endDate ?? '—';
            Color urgencyColor = Colors.orange;
            if (endDate != null) {
              try {
                final exp = DateTime.parse(endDate);
                // CLOCK-FIX: días restantes contra la fecha de juego.
                final daysLeft = exp.difference(gameNow).inDays;
                if (daysLeft <= 30) {
                  urgencyColor = AppColors.red;
                  expiryLabel = 'Vence en $daysLeft días';
                } else if (daysLeft <= 90) {
                  urgencyColor = Colors.deepOrange;
                  expiryLabel = 'Vence en ${(daysLeft / 30).round()} meses';
                } else {
                  expiryLabel = endDate.substring(0, 7).replaceAll('-', '/');
                }
              } catch (e) {
                // FIX-LOG: fecha de expiración inválida en el contrato; la UI
                // muestra la etiqueta por defecto, pero conviene rastrearlo.
                AppLogger.warning(
                  'finances: endDate de contrato no parseable "$endDate": $e',
                );
              }
            }
            final monthlyK = (e.contract.salaryWeekly * 52 / 12 / 1000).round();
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: borderCol, width: 0.5),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: urgencyColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: Text(
                        e.player.name.isNotEmpty
                            ? e.player.name[0].toUpperCase()
                            : '?',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: urgencyColor,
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
                          e.player.name,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: textP,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${e.player.position} · €${monthlyK}K/mes',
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
                      color: urgencyColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      expiryLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: urgencyColor,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ── Filter Chip ───────────────────────────────────────────────────────────

  Widget _buildFilterChip(Color textS, Color borderCol, BuildContext context) {
    final isFiltered =
        _filterPeriod != 'all' ||
        _filterType != 'all' ||
        _filterCategory != 'all';
    return GestureDetector(
      onTap: () => _showFilterDialog(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          border: Border.all(color: borderCol),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Text(
              _getFilterLabel(),
              style: TextStyle(
                fontSize: 12,
                color: textS,
                fontWeight: isFiltered ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.expand_more_rounded, size: 14, color: textS),
          ],
        ),
      ),
    );
  }

  String _formatCurrencyRaw(double amount) {
    if (amount == 0) return '€ 0';
    final abs = amount.abs();
    final sign = amount < 0 ? '-' : '';
    if (abs >= 1000000) return '$sign€ ${(abs / 1000000).toStringAsFixed(1)}M';
    if (abs >= 1000) return '$sign€ ${(abs / 1000).toStringAsFixed(0)}K';
    return '$sign€ ${abs.toStringAsFixed(0)}';
  }

  Widget _buildCategoryList(
    List<db.Transaction> transactions,
    _FinanceSummary? summary,
    Color surf,
    Color borderCol,
    Color textP,
    Color textS,
    Color success,
    Color danger,
  ) {
    // Start from real transactions
    final categoryMap = <String, double>{};
    final counts = <String, int>{};
    for (final tx in transactions) {
      final category = transferCategories.contains(tx.category)
          ? (tx.type == 'income' ? 'transfer_income' : 'player_purchase')
          : tx.category;
      categoryMap[category] = (categoryMap[category] ?? 0.0) + signedEuros(tx);
      counts[category] = (counts[category] ?? 0) + 1;
    }

    // FIN-08-FIX: los salarios ya están incluidos en los balances semanales
    // ('weekly_balance'); sumarlos además como categoría computada los
    // duplicaba. Solo se añade la nómina estimada si NO existe ningún
    // balance semanal (p. ej. al empezar la partida).
    final hasWeeklyBalances = transactions.any(
      (t) => t.category == 'weekly_balance',
    );
    if (summary != null &&
        !categoryMap.containsKey('salaries') &&
        !categoryMap.containsKey('salary') &&
        !hasWeeklyBalances &&
        summary.effectiveWeeklyWageBill > 0) {
      categoryMap['salaries'] = -(summary.annualWageBill.toDouble());
    }

    final categoryData = {
      'sponsorship': {
        'icon': Icons.verified_rounded,
        'title': 'Patrocinios',
        'subtitle': 'Camiseta y estadio',
        'iconBg': const Color(0xFFDBEAFE),
        'iconColor': const Color(0xFF2563EB),
      },
      'salaries': {
        'icon': Icons.groups_rounded,
        'title': 'Sueldos',
        'subtitle': 'Nómina anual estimada',
        'iconBg': const Color(0xFFFEE2E2),
        'iconColor': const Color(0xFFDC2626),
      },
      'salary': {
        'icon': Icons.groups_rounded,
        'title': 'Sueldos',
        'subtitle': 'Nómina mensual',
        'iconBg': const Color(0xFFFEE2E2),
        'iconColor': const Color(0xFFDC2626),
      },
      'prizes': {
        'icon': Icons.emoji_events_rounded,
        'title': 'Premios',
        'subtitle': 'Liga y copa',
        'iconBg': const Color(0xFFFEF9C3),
        'iconColor': const Color(0xFFCA8A04),
      },
      'prize': {
        'icon': Icons.emoji_events_rounded,
        'title': 'Premios',
        'subtitle': 'Liga y final de temporada',
        'iconBg': const Color(0xFFFEF9C3),
        'iconColor': const Color(0xFFCA8A04),
      },
      'transfers': {
        'icon': Icons.swap_horiz_rounded,
        'title': 'Mercado',
        'subtitle': 'Ventas y compras (neto)',
        'iconBg': const Color(0xFFF3E8FF),
        'iconColor': const Color(0xFF9333EA),
      },
      'transfer': {
        'icon': Icons.swap_horiz_rounded,
        'title': 'Fichajes',
        'subtitle': 'Contratación de jugadores',
        'iconBg': const Color(0xFFF3E8FF),
        'iconColor': const Color(0xFF9333EA),
      },
      'transfer_income': {
        'icon': Icons.arrow_upward_rounded,
        'title': 'Ventas de Jugadores',
        'subtitle': 'Traspasos ingresados',
        'iconBg': const Color(0xFFDCFCE7),
        'iconColor': const Color(0xFF16A34A),
      },
      'player_purchase': {
        'icon': Icons.shopping_bag_rounded,
        'title': 'Compras de Jugadores',
        'subtitle': 'Traspasos pagados',
        'iconBg': const Color(0xFFF3E8FF),
        'iconColor': const Color(0xFF9333EA),
      },
      'facilities': {
        'icon': Icons.stadium_rounded,
        'title': 'Instalaciones',
        'subtitle': 'Estadio y club',
        'iconBg': const Color(0xFFFFEDD5),
        'iconColor': const Color(0xFFEA580C),
      },
      // FIN-13-FIX: las mejoras del club se registraban con esta categoría
      // pero no aparecían en el resumen por categorías.
      'club_upgrade': {
        'icon': Icons.construction_rounded,
        'title': 'Mejoras del Club',
        'subtitle': 'Infraestructura y estadio',
        'iconBg': const Color(0xFFFFF3C4),
        'iconColor': const Color(0xFFCA8A04),
      },
      'youth_academy': {
        'icon': Icons.school_rounded,
        'title': 'Cantera',
        'subtitle': 'Mejoras de academia',
        'iconBg': const Color(0xFFCCFBF1),
        'iconColor': const Color(0xFF0D9488),
      },
      'scouting': {
        'icon': Icons.search_rounded,
        'title': 'Ojeadores',
        'subtitle': 'Búsqueda de talentos',
        'iconBg': const Color(0xFFE0E7FF),
        'iconColor': const Color(0xFF4F46E5),
      },
      'weekly_balance': {
        'icon': Icons.account_balance_rounded,
        'title': 'Balance Semanal',
        'subtitle': 'Taquilla, TV y gastos semanales',
        'iconBg': const Color(0xFFE0F2FE),
        'iconColor': const Color(0xFF0284C7),
      },
      'ticket_revenue': {
        'icon': Icons.confirmation_number_rounded,
        'title': 'Taquilla',
        'subtitle': 'Entradas de partidos',
        'iconBg': const Color(0xFFDCFCE7),
        'iconColor': const Color(0xFF16A34A),
      },
      'tv_rights': {
        'icon': Icons.tv_rounded,
        'title': 'Derechos de TV',
        'subtitle': 'Retransmisiones de liga',
        'iconBg': const Color(0xFFCFFAFE),
        'iconColor': const Color(0xFF0891B2),
      },
    };

    final widgets = <Widget>[];
    for (final entry in categoryMap.entries) {
      final category = entry.key;
      final amount = entry.value;
      final metadata = categoryData[category];

      if (metadata == null) continue;

      if (widgets.isNotEmpty) {
        widgets.add(const SizedBox(height: 12));
      }

      final isPositive = amount >= 0;
      widgets.add(
        _buildRevenueRow(
          surf: surf,
          borderCol: borderCol,
          textP: textP,
          textS: textS,
          iconBg: metadata['iconBg'] as Color,
          iconColor: metadata['iconColor'] as Color,
          icon: metadata['icon'] as IconData,
          title: metadata['title'] as String,
          subtitle: metadata['subtitle'] as String,
          amount: '${isPositive ? '+' : ''} ${_formatCurrency(amount)}',
          amountPositive: isPositive,
          change:
              // FIN-14-FIX: condición duplicada (category==category || ...).
              '${counts[category] ?? 0} transacciones',
          changeColor: textS,
        ),
      );
    }

    // Placeholder if no data at all
    if (widgets.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Center(
          child: Column(
            children: [
              Icon(
                Icons.receipt_long_outlined,
                size: 48,
                color: textS.withValues(alpha: 0.4),
              ),
              const SizedBox(height: 12),
              Text(
                'No hay transacciones registradas',
                style: TextStyle(fontSize: 14, color: textS),
              ),
              const SizedBox(height: 4),
              Text(
                'Las transacciones aparecerán aquí\ncuando sucedan eventos en el juego',
                style: TextStyle(
                  fontSize: 12,
                  color: textS.withValues(alpha: 0.6),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Column(children: widgets);
  }

  Widget _buildIndividualTransactionsList(
    List<db.Transaction> transactions,
    Color surf,
    Color borderCol,
    Color textP,
    Color textS,
    Color success,
    Color danger,
  ) {
    if (transactions.isEmpty) return const SizedBox.shrink();

    final recent = transactions.take(15).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Historial de transacciones',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: textP,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: textS.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${transactions.length} registros',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: textS,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: recent.length,
            separatorBuilder: (context, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final tx = recent[index];
              final isIncome = tx.type == 'income';
              final dateStr = tx.transactionDate.toIso8601String().substring(
                0,
                10,
              );

              IconData iconData = Icons.receipt_rounded;
              Color iconBg = const Color(0xFFF3E8FF);
              Color iconColor = const Color(0xFF9333EA);

              if (transferCategories.contains(tx.category) &&
                  tx.type == 'expense') {
                iconData = Icons.person_add_alt_1_rounded;
                iconBg = const Color(0xFFFEE2E2);
                iconColor = danger;
              } else if (transferCategories.contains(tx.category)) {
                iconData = Icons.person_remove_rounded;
                iconBg = const Color(0xFFDCFCE7);
                iconColor = success;
              } else if (tx.category == 'facilities') {
                iconData = Icons.stadium_rounded;
                iconBg = const Color(0xFFFFEDD5);
                iconColor = Colors.orange;
              } else if (tx.category == 'youth_academy') {
                iconData = Icons.school_rounded;
                iconBg = const Color(0xFFCCFBF1);
                iconColor = Colors.teal;
              } else if (tx.category == 'scouting') {
                iconData = Icons.search_rounded;
                iconBg = const Color(0xFFE0E7FF);
                iconColor = Colors.indigo;
              } else if (tx.category == 'prize') {
                iconData = Icons.emoji_events_rounded;
                iconBg = const Color(0xFFFEF9C3);
                iconColor = const Color(0xFFCA8A04);
              } else if (tx.category == 'weekly_balance') {
                iconData = Icons.account_balance_rounded;
                iconBg = const Color(0xFFE0F2FE);
                iconColor = Colors.blue;
              }

              final displayAmount = tx.amount >= 1.0
                  ? '${tx.amount.toStringAsFixed(1)}M'
                  : '${(tx.amount * 1000).round()}K';

              final descText =
                  (tx.description != null && tx.description!.isNotEmpty)
                  ? tx.description!
                  : tx.category;

              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: surf,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderCol),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: iconBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(iconData, color: iconColor, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            descText,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textP,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            dateStr,
                            style: TextStyle(fontSize: 11, color: textS),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${isIncome ? '+' : '-'}€$displayAmount',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: isIncome ? success : danger,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  String _formatCurrency(num amount) {
    if (amount == 0) return '€ 0';
    final absAmount = amount.abs();
    final sign = amount < 0 ? '-' : '';

    if (absAmount >= 1000000) {
      return '$sign€ ${(absAmount / 1000000).toStringAsFixed(1)}M';
    } else if (absAmount >= 1000) {
      return '$sign€ ${(absAmount / 1000).toStringAsFixed(1)}K';
    } else {
      return '$sign€ $absAmount';
    }
  }

  Widget _buildRevenueRow({
    required Color surf,
    required Color borderCol,
    required Color textP,
    required Color textS,
    required Color iconBg,
    required Color iconColor,
    required IconData icon,
    required String title,
    required String subtitle,
    required String amount,
    required bool amountPositive,
    required String change,
    required Color changeColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 6),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: textP,
                  ),
                ),
                Text(subtitle, style: TextStyle(fontSize: 12, color: textS)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                amount,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: textP,
                ),
              ),
              Text(change, style: TextStyle(fontSize: 12, color: changeColor)),
            ],
          ),
        ],
      ),
    );
  }

  void _showFilterDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppColors.surface(context),
          title: Text(
            'Filtrar transacciones',
            style: TextStyle(color: AppColors.textP(context)),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Período:',
                  style: TextStyle(
                    color: AppColors.textS(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                _buildFilterOption(
                  label: 'Todas las fechas',
                  icon: Icons.calendar_month_rounded,
                  color: AppColors.primary,
                  isSelected: _filterPeriod == 'all',
                  onTap: () {
                    setState(() {
                      _filterPeriod = 'all';
                    });
                    Navigator.pop(context);
                  },
                ),
                _buildFilterOption(
                  label: 'Esta temporada',
                  icon: Icons.today_rounded,
                  color: const Color(0xFF8B5CF6),
                  isSelected: _filterPeriod == 'season',
                  onTap: () {
                    setState(() {
                      _filterPeriod = 'season';
                    });
                    Navigator.pop(context);
                  },
                ),
                _buildFilterOption(
                  label: 'Este mes',
                  icon: Icons.date_range_rounded,
                  color: const Color(0xFF3B82F6),
                  isSelected: _filterPeriod == 'month',
                  onTap: () {
                    setState(() {
                      _filterPeriod = 'month';
                    });
                    Navigator.pop(context);
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  'Tipo:',
                  style: TextStyle(
                    color: AppColors.textS(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                _buildFilterOption(
                  label: 'Todas',
                  icon: Icons.grid_view_rounded,
                  color: AppColors.primary,
                  isSelected: _filterType == 'all' && _filterCategory == 'all',
                  onTap: () {
                    setState(() {
                      _filterType = 'all';
                      _filterCategory = 'all';
                    });
                    Navigator.pop(context);
                  },
                ),
                _buildFilterOption(
                  label: 'Ingresos',
                  icon: Icons.arrow_upward_rounded,
                  color: AppColors.green,
                  isSelected: _filterType == 'income',
                  onTap: () {
                    setState(() {
                      _filterType = 'income';
                      _filterCategory = 'all';
                    });
                    Navigator.pop(context);
                  },
                ),
                _buildFilterOption(
                  label: 'Gastos',
                  icon: Icons.arrow_downward_rounded,
                  color: AppColors.red,
                  isSelected: _filterType == 'expense',
                  onTap: () {
                    setState(() {
                      _filterType = 'expense';
                      _filterCategory = 'all';
                    });
                    Navigator.pop(context);
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  'Categoría:',
                  style: TextStyle(
                    color: AppColors.textS(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                // FIN-FIX: solo grupos con categorías reales en la BD.
                _buildFilterOption(
                  label: 'Transferencias',
                  icon: Icons.swap_horiz_rounded,
                  color: AppColors.blue,
                  isSelected: _filterCategory == 'transfer',
                  onTap: () {
                    setState(() {
                      _filterType = 'all';
                      _filterCategory = 'transfer';
                    });
                    Navigator.pop(context);
                  },
                ),
                _buildFilterOption(
                  label: 'Balance semanal (salarios)',
                  icon: Icons.people_rounded,
                  color: const Color(0xFFF59E0B),
                  isSelected: _filterCategory == 'weekly_balance',
                  onTap: () {
                    setState(() {
                      _filterType = 'all';
                      _filterCategory = 'weekly_balance';
                    });
                    Navigator.pop(context);
                  },
                ),
                _buildFilterOption(
                  label: 'Premios y recompensas',
                  icon: Icons.emoji_events_rounded,
                  color: const Color(0xFFFCD34D),
                  isSelected: _filterCategory == 'prize',
                  onTap: () {
                    setState(() {
                      _filterType = 'all';
                      _filterCategory = 'prize';
                    });
                    Navigator.pop(context);
                  },
                ),
                _buildFilterOption(
                  label: 'Club y cantera',
                  icon: Icons.stadium_rounded,
                  color: AppColors.purple,
                  isSelected: _filterCategory == 'club',
                  onTap: () {
                    setState(() {
                      _filterType = 'all';
                      _filterCategory = 'club';
                    });
                    Navigator.pop(context);
                  },
                ),
              ],
            ),
          ),
          actions: [
            if (_filterType != 'all' ||
                _filterCategory != 'all' ||
                _filterPeriod != 'all')
              TextButton(
                onPressed: () {
                  setState(() {
                    _filterType = 'all';
                    _filterCategory = 'all';
                    _filterPeriod = 'all';
                  });
                  Navigator.pop(context);
                },
                child: const Text('LIMPIAR'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('CERRAR'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilterOption({
    required String label,
    required IconData icon,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isSelected
                  ? color.withValues(alpha: 0.15)
                  : Colors.transparent,
              border: Border.all(
                color: isSelected ? color : AppColors.div(context),
                width: isSelected ? 2 : 1,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(
                    color: AppColors.textP(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Custom Line Chart ────────────────────────────────────────────────────────
class _FinanceChart extends StatelessWidget {
  final bool isDark;
  final Color primary;
  final Color textS;
  final Color borderCol;
  final List<db.Transaction> transactions;
  final int budgetM;

  /// CLOCK-FIX: fecha de referencia del juego (temporada simulada +
  /// jornada) para la ventana de 6 "meses" del gráfico. Antes usaba el
  /// reloj real y con el ledger fechado en tiempo de juego el acumulado
  /// salía plano/vacío.
  final DateTime referenceDate;

  const _FinanceChart({
    required this.isDark,
    required this.primary,
    required this.textS,
    required this.borderCol,
    required this.transactions,
    required this.budgetM,
    required this.referenceDate,
  });

  List<double> _computeMonthlyBalances() {
    if (transactions.isEmpty) {
      // Show a flat line at the current budget level
      final b = budgetM.toDouble();
      return [b, b, b, b, b, b];
    }

    // Get last 6 months of data (CLOCK-FIX: sobre la fecha de juego)
    final now = referenceDate;
    final monthlyBalances = <double>[];

    for (int i = 5; i >= 0; i--) {
      final month = DateTime(now.year, now.month - i, 1);
      var balance = 0.0;

      for (final tx in transactions) {
        final txDate = tx.transactionDate;
        // Incluir transacciones de años anteriores  y del mes actual en el año actual
        final isBeforeOrInMonth =
            txDate.year < month.year ||
            (txDate.year == month.year && txDate.month <= month.month);
        if (isBeforeOrInMonth) {
          balance += tx.type == 'income' ? tx.amount : -tx.amount;
        }
      }

      // FIN-11-FIX: tx.amount ya está en millones; la división por 1e6
      // aplastaba el gráfico a ~0 (y el acumulado histórico lo hacía no
      // mensual). Se mantiene el acumulado, pero sin la división doble.
      monthlyBalances.add(balance);
    }

    return monthlyBalances;
  }

  List<String> _getMonthLabels() {
    final now = referenceDate;
    const monthNames = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final labels = <String>[];

    for (int i = 5; i >= 0; i--) {
      final month = DateTime(now.year, now.month - i, 1);
      labels.add(monthNames[month.month - 1]);
    }

    return labels;
  }

  @override
  Widget build(BuildContext context) {
    final data = _computeMonthlyBalances();
    final labels = _getMonthLabels();

    return CustomPaint(
      painter: _ChartPainter(
        data: data,
        labels: labels,
        isDark: isDark,
        primary: primary,
        textS: textS,
        gridColor: isDark ? const Color(0x1AFFFFFF) : const Color(0x0D000000),
        budgetM: budgetM,
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  final List<double> data;
  final List<String> labels;
  final bool isDark;
  final Color primary;
  final Color textS;
  final Color gridColor;
  final int budgetM;

  _ChartPainter({
    required this.data,
    required this.labels,
    required this.isDark,
    required this.primary,
    required this.textS,
    required this.gridColor,
    required this.budgetM,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double leftPad = 44;
    const double rightPad = 8;
    const double topPad = 8;
    const double bottomPad = 24;

    final double chartW = size.width - leftPad - rightPad;
    final double chartH = size.height - topPad - bottomPad;

    // Dynamic y-axis range based on actual data values
    final double dataMin = data.isEmpty
        ? 0
        : data.reduce((a, b) => a < b ? a : b);
    final double dataMax = data.isEmpty
        ? budgetM.toDouble()
        : data.reduce((a, b) => a > b ? a : b);
    final double pad = ((dataMax - dataMin) * 0.2).clamp(5.0, 50.0);
    final double minVal = (dataMin - pad).floorToDouble();
    final double maxVal = (dataMax + pad).ceilToDouble();
    final double range = (maxVal - minVal).clamp(1.0, double.infinity);

    // Build y-axis ticks (5 evenly spaced)
    final step = ((range / 4)).ceilToDouble();
    final yTicks = List.generate(5, (i) => minVal + step * i);
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    for (final tick in yTicks) {
      final y = topPad + chartH * (1 - (tick - minVal) / range);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(leftPad + chartW, y),
        gridPaint,
      );
      textPainter.text = TextSpan(
        text: '€${tick.toStringAsFixed(0)}M',
        style: TextStyle(fontSize: 9, color: textS, fontFamily: 'Roboto'),
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(0, y - textPainter.height / 2));
    }

    // Compute point positions
    final points = <Offset>[];
    for (int i = 0; i < data.length; i++) {
      final x = leftPad + (chartW / (data.length - 1)) * i;
      final y = topPad + chartH * (1 - (data[i] - minVal) / range);
      points.add(Offset(x, y));
    }

    // Build smooth cubic bezier path
    Path buildSplinePath(List<Offset> pts) {
      final path = Path();
      if (pts.isEmpty) return path;
      path.moveTo(pts[0].dx, pts[0].dy);
      for (int i = 0; i < pts.length - 1; i++) {
        final cp1 = Offset((pts[i].dx + pts[i + 1].dx) / 2, pts[i].dy);
        final cp2 = Offset((pts[i].dx + pts[i + 1].dx) / 2, pts[i + 1].dy);
        path.cubicTo(
          cp1.dx,
          cp1.dy,
          cp2.dx,
          cp2.dy,
          pts[i + 1].dx,
          pts[i + 1].dy,
        );
      }
      return path;
    }

    final linePath = buildSplinePath(points);

    // Fill gradient under line
    final fillPath = Path.from(linePath);
    fillPath.lineTo(points.last.dx, topPad + chartH);
    fillPath.lineTo(points.first.dx, topPad + chartH);
    fillPath.close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          primary.withValues(alpha: 0.45),
          primary.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH));
    canvas.drawPath(fillPath, fillPaint);

    // Draw line
    final linePaint = Paint()
      ..color = primary
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, linePaint);

    // Draw dots
    final dotBgPaint = Paint()
      ..color = isDark ? const Color(0xFF2D3748) : Colors.white;
    final dotFillPaint = Paint()..color = primary;
    for (final p in points) {
      canvas.drawCircle(p, 5.5, dotBgPaint);
      canvas.drawCircle(p, 3.5, dotFillPaint);
    }

    // X-axis labels
    for (int i = 0; i < labels.length; i++) {
      final x = leftPad + (chartW / (data.length - 1)) * i;
      textPainter.text = TextSpan(
        text: labels[i],
        style: TextStyle(fontSize: 10, color: textS, fontFamily: 'Roboto'),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(x - textPainter.width / 2, size.height - bottomPad + 6),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.budgetM != budgetM ||
      oldDelegate.isDark != isDark;
}
