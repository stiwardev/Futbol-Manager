import 'dart:async';
import 'dart:math';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import '../../core/services/game_clock.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../core/utils/position_helper.dart';
import '../../core/utils/responsive.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../../core/services/scout_recommendation_service.dart';
import '../../models/transfer_type.dart';
import 'player_market_detail_screen.dart';

// ══════════════════════════════════════════════════════════════════════════════
// SELL PLAYER FLOW — team pool, AI interest, multi-step dialog
// ══════════════════════════════════════════════════════════════════════════════

class _InterestedTeam {
  final String name;
  final String league;
  final double prestige;
  const _InterestedTeam({
    required this.name,
    required this.league,
    required this.prestige,
  });
}

const List<_InterestedTeam> _teamsPool = [
  // Premier League
  _InterestedTeam(
    name: 'Manchester City',
    league: 'Premier League',
    prestige: 0.97,
  ),
  _InterestedTeam(name: 'Arsenal', league: 'Premier League', prestige: 0.90),
  _InterestedTeam(name: 'Liverpool', league: 'Premier League', prestige: 0.93),
  _InterestedTeam(name: 'Chelsea', league: 'Premier League', prestige: 0.86),
  _InterestedTeam(
    name: 'Manchester United',
    league: 'Premier League',
    prestige: 0.85,
  ),
  _InterestedTeam(name: 'Tottenham', league: 'Premier League', prestige: 0.78),
  _InterestedTeam(name: 'Newcastle', league: 'Premier League', prestige: 0.72),
  _InterestedTeam(
    name: 'Aston Villa',
    league: 'Premier League',
    prestige: 0.65,
  ),
  // La Liga
  _InterestedTeam(name: 'Real Madrid', league: 'La Liga', prestige: 0.99),
  _InterestedTeam(name: 'FC Barcelona', league: 'La Liga', prestige: 0.97),
  _InterestedTeam(name: 'Atlético Madrid', league: 'La Liga', prestige: 0.88),
  _InterestedTeam(name: 'Sevilla FC', league: 'La Liga', prestige: 0.72),
  _InterestedTeam(name: 'Valencia CF', league: 'La Liga', prestige: 0.65),
  _InterestedTeam(name: 'Athletic Bilbao', league: 'La Liga', prestige: 0.68),
  _InterestedTeam(name: 'Real Betis', league: 'La Liga', prestige: 0.62),
  // Serie A
  _InterestedTeam(name: 'Inter Milan', league: 'Serie A', prestige: 0.91),
  _InterestedTeam(name: 'AC Milan', league: 'Serie A', prestige: 0.89),
  _InterestedTeam(name: 'Juventus', league: 'Serie A', prestige: 0.88),
  _InterestedTeam(name: 'Napoli', league: 'Serie A', prestige: 0.80),
  _InterestedTeam(name: 'AS Roma', league: 'Serie A', prestige: 0.74),
  _InterestedTeam(name: 'Atalanta', league: 'Serie A', prestige: 0.70),
  // Bundesliga
  _InterestedTeam(name: 'Bayern Munich', league: 'Bundesliga', prestige: 0.96),
  _InterestedTeam(
    name: 'Borussia Dortmund',
    league: 'Bundesliga',
    prestige: 0.85,
  ),
  _InterestedTeam(name: 'RB Leipzig', league: 'Bundesliga', prestige: 0.78),
  _InterestedTeam(
    name: 'Bayer Leverkusen',
    league: 'Bundesliga',
    prestige: 0.76,
  ),
  _InterestedTeam(
    name: 'Eintracht Frankfurt',
    league: 'Bundesliga',
    prestige: 0.66,
  ),
  // Ligue 1
  _InterestedTeam(
    name: 'Paris Saint-Germain',
    league: 'Ligue 1',
    prestige: 0.94,
  ),
  _InterestedTeam(name: 'AS Monaco', league: 'Ligue 1', prestige: 0.74),
  _InterestedTeam(name: 'Olympique Lyon', league: 'Ligue 1', prestige: 0.72),
  _InterestedTeam(
    name: 'Olympique Marseille',
    league: 'Ligue 1',
    prestige: 0.70,
  ),
  _InterestedTeam(name: 'Stade Rennais', league: 'Ligue 1', prestige: 0.58),
];

double _teamInterestChance(
  _InterestedTeam team,
  int rating,
  int age,
  double priceRatio,
) {
  // 1. How desirable is this player (rating-based)
  final double ratingScore = ((rating - 55) / 38.0).clamp(0.0, 1.0);
  // 2. Price penalty: paying above fair value drops interest fast
  final double priceFactor = 1.0 / (priceRatio * priceRatio);
  // 3. Age penalty: clubs don't overpay for old players
  double ageFactor;
  if (age <= 21) {
    ageFactor = 1.30;
  } else if (age <= 24) {
    ageFactor = 1.10;
  } else if (age <= 27) {
    ageFactor = 1.00;
  } else if (age <= 29) {
    ageFactor = 0.82;
  } else if (age <= 31) {
    ageFactor = 0.55;
  } else if (age <= 33) {
    ageFactor = 0.28;
  } else if (age <= 35) {
    ageFactor = 0.10;
  } else {
    ageFactor = 0.02;
  }
  // 4. Club-player fit: top clubs want top players, small clubs can't afford superstars
  double fitFactor = 1.0;
  if (team.prestige > 0.88 && rating < 82) {
    fitFactor = 0.20;
  } else if (team.prestige > 0.78 && rating < 74) {
    fitFactor = 0.15;
  } else if (team.prestige < 0.65 && rating > 88) {
    fitFactor = 0.30;
  }
  return (ratingScore * priceFactor * ageFactor * fitFactor * 0.75).clamp(
    0.0,
    0.88,
  );
}

enum _SellStep { pricing, searching, results }

class _SellPlayerDialog extends StatefulWidget {
  final db.Player player;
  final int fairValue;
  final int currentFunds;
  final int playerAge;
  const _SellPlayerDialog({
    required this.player,
    required this.fairValue,
    required this.currentFunds,
    required this.playerAge,
  });
  @override
  State<_SellPlayerDialog> createState() => _SellPlayerDialogState();
}

class _SellPlayerDialogState extends State<_SellPlayerDialog> {
  _SellStep _step = _SellStep.pricing;
  double _sliderValue = 1.0;
  List<_InterestedTeam> _buyers = [];
  _InterestedTeam? _selectedTeam;
  Timer? _searchDelayTimer;

  @override
  void dispose() {
    _searchDelayTimer?.cancel();
    super.dispose();
  }

  int get _askingEuros => (widget.fairValue * _sliderValue).round();

  // Precio en millones con 1 decimal para jugadores de bajo valor.
  // Antes había un clamp(1, 9999) que inflaba a €1M a jugadores de €200-900K.
  double get _askingM => ((_askingEuros / 1000000) * 10).round() / 10;

  static String _fmtM(double millions) =>
      '€${millions.toStringAsFixed(millions < 10 ? 1 : 0)}M';

  String get _priceAssessment {
    if (_sliderValue > 1.3) return 'Precio muy alto · Pocas chances de venta';
    if (_sliderValue > 1.1) return 'Precio alto · Menos equipos interesados';
    if (_sliderValue >= 0.95) return 'Precio justo · Buen equilibrio';
    if (_sliderValue >= 0.80) return 'Precio bajo · Más equipos interesados';
    return 'Precio de ganga · Venta casi segura';
  }

  Color _priceColor(BuildContext ctx) {
    if (_sliderValue > 1.3) return AppColors.red;
    if (_sliderValue > 1.1) return Colors.orange;
    if (_sliderValue >= 0.95) return AppColors.accent;
    return AppColors.green;
  }

  Future<void> _searchBuyers() async {
    if (!mounted) return;
    setState(() => _step = _SellStep.searching);
    // Usar Timer cancelable para evitar "Timer still pending" en tests
    final completer = Completer<void>();
    _searchDelayTimer = Timer(const Duration(milliseconds: 2000), () {
      if (!completer.isCompleted) completer.complete();
    });
    await completer.future;
    _searchDelayTimer = null;
    if (!mounted) return;
    final rng = Random();
    final buyers = _teamsPool.where((t) {
      final chance = _teamInterestChance(
        t,
        widget.player.rating,
        widget.playerAge,
        _sliderValue,
      );
      return rng.nextDouble() < chance;
    }).toList();
    if (!mounted) return;
    setState(() {
      _buyers = buyers;
      _selectedTeam = null;
      _step = _SellStep.results;
    });
  }

  @override
  Widget build(BuildContext context) {
    final surf = AppColors.surface(context);
    final bg = AppColors.background(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    return Dialog(
      backgroundColor: surf,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          child: _step == _SellStep.pricing
              ? _buildPricingStep(context, surf, bg, textP, textS)
              : _step == _SellStep.searching
              ? _buildSearchingStep(textP, textS)
              : _buildResultsStep(context, bg, textP, textS),
        ),
      ),
    );
  }

  Widget _buildPricingStep(
    BuildContext ctx,
    Color surf,
    Color bg,
    Color textP,
    Color textS,
  ) {
    final pc = _priceColor(ctx);
    return SingleChildScrollView(
      key: const ValueKey('pricing'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.sell_rounded,
                  color: AppColors.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Poner en venta',
                style: TextStyle(
                  color: textP,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => Navigator.pop(ctx),
                icon: Icon(Icons.close, color: textS, size: 20),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primary.withValues(alpha: 0.15),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.5),
                      width: 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${widget.player.rating}',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: AppColors.primary,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.player.name,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: textP,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${widget.player.position} · ${widget.playerAge} años',
                        style: TextStyle(fontSize: 12, color: textS),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Valor estimado',
                      style: TextStyle(fontSize: 10, color: textS),
                    ),
                    Text(
                      _fmtM(widget.fairValue / 1000000),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: textP,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Precio de venta',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: textS,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              _fmtM(_askingM),
              style: TextStyle(
                fontSize: 38,
                fontWeight: FontWeight.w900,
                color: pc,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: pc.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _priceAssessment,
                style: TextStyle(
                  fontSize: 11,
                  color: pc,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: pc,
              inactiveTrackColor: pc.withValues(alpha: 0.2),
              thumbColor: pc,
              overlayColor: pc.withValues(alpha: 0.15),
              trackHeight: 4,
            ),
            child: Slider(
              value: _sliderValue,
              min: 0.5,
              max: 1.5,
              divisions: 20,
              onChanged: (v) => setState(() => _sliderValue = v),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _fmtM(widget.fairValue * 0.5 / 1000000),
                style: TextStyle(fontSize: 10, color: textS),
              ),
              Text(
                'Valor justo: ${_fmtM(widget.fairValue / 1000000)}',
                style: TextStyle(fontSize: 10, color: textS),
              ),
              Text(
                _fmtM(widget.fairValue * 1.5 / 1000000),
                style: TextStyle(fontSize: 10, color: textS),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Cancelar', style: TextStyle(color: textS)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _searchBuyers,
                  icon: const Icon(Icons.manage_search_rounded, size: 18),
                  label: const Text('Buscar compradores'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchingStep(Color textP, Color textS) {
    return Padding(
      key: const ValueKey('searching'),
      padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 50),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: AppColors.accent, strokeWidth: 3),
          const SizedBox(height: 24),
          Text(
            'Sondeando el mercado...',
            style: TextStyle(
              color: textP,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Analizando interés de los clubes a ${_fmtM(_askingM)}',
            style: TextStyle(color: textS, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildResultsStep(
    BuildContext ctx,
    Color bg,
    Color textP,
    Color textS,
  ) {
    final hasBuyers = _buyers.isNotEmpty;
    final byLeague = <String, List<_InterestedTeam>>{};
    for (final t in _buyers) {
      byLeague.putIfAbsent(t.league, () => []).add(t);
    }
    return SingleChildScrollView(
      key: const ValueKey('results'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasBuyers ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: hasBuyers ? AppColors.green : AppColors.red,
                size: 26,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  hasBuyers
                      ? '${_buyers.length} club${_buyers.length == 1 ? '' : 'es'} interesado${_buyers.length == 1 ? '' : 's'}'
                      : 'Sin compradores',
                  style: TextStyle(
                    color: textP,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            hasBuyers
                ? 'A ${_fmtM(_askingM)} estos clubes han mostrado interés:'
                : 'Ningún club acepta pagar ${_fmtM(_askingM)} por este jugador.',
            style: TextStyle(color: textS, fontSize: 13),
          ),
          const SizedBox(height: 14),
          if (hasBuyers) ...[
            ...byLeague.entries.map(
              (entry) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.key.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...entry.value.map(
                    (t) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _selectedTeam = _selectedTeam == t ? null : t;
                        }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: _selectedTeam == t
                                ? AppColors.green.withValues(alpha: 0.15)
                                : bg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _selectedTeam == t
                                  ? AppColors.green
                                  : Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                          child: Row(
                            children: [
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 180),
                                child: _selectedTeam == t
                                    ? Icon(
                                        Icons.check_circle_rounded,
                                        key: const ValueKey('check'),
                                        size: 18,
                                        color: AppColors.green,
                                      )
                                    : Icon(
                                        Icons.shield_rounded,
                                        key: const ValueKey('shield'),
                                        size: 18,
                                        color: AppColors.primary.withValues(
                                          alpha: 0.5,
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  t.name,
                                  style: TextStyle(
                                    color: _selectedTeam == t
                                        ? AppColors.green
                                        : textP,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (_selectedTeam == t)
                                Text(
                                  _fmtM(_askingM),
                                  style: TextStyle(
                                    color: AppColors.green,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
            const SizedBox(height: 4),
            // Selection hint
            AnimatedOpacity(
              opacity: _selectedTeam == null ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 200),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Center(
                  child: Text(
                    'Toca un club para seleccionarlo',
                    style: TextStyle(
                      fontSize: 11,
                      color: textS,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                TextButton(
                  onPressed: () {
                    setState(() {
                      _selectedTeam = null;
                      _step = _SellStep.pricing;
                    });
                  },
                  child: Text('Cambiar precio', style: TextStyle(color: textS)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _selectedTeam == null
                        ? null
                        : () => Navigator.pop(ctx, {
                            'priceM': _askingM,
                            'buyer': _selectedTeam!.name,
                          }),
                    icon: const Icon(Icons.sell_rounded, size: 16),
                    label: Text(
                      _selectedTeam == null
                          ? 'Selecciona un club'
                          : 'Vender a ${_selectedTeam!.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _selectedTeam == null
                          ? AppColors.green.withValues(alpha: 0.35)
                          : AppColors.green,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.green.withValues(
                        alpha: 0.25,
                      ),
                      disabledForegroundColor: Colors.white.withValues(
                        alpha: 0.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.red.withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppColors.red,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Prueba bajando el precio. Los clubes no están interesados a esta valoración.',
                      style: TextStyle(fontSize: 12, color: AppColors.red),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('Cancelar', style: TextStyle(color: textS)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => setState(() => _step = _SellStep.pricing),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: const Text('Ajustar precio'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class MarketScreen extends StatefulWidget {
  const MarketScreen({super.key});

  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen>
    with SingleTickerProviderStateMixin {
  int _activeFilter = 0;
  bool _generatingFreeAgents = false;
  final List<String> _filters = const [
    'Todos',
    'Portero',
    'Defensa',
    'Medio',
    'Delantero',
  ];
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // Flag para prevenir setState después de dispose
  bool _isDisposed = false;

  // F3-12-FIX: antes el FutureBuilder creaba un ScoutRecommendationService
  // nuevo + future nuevo en CADA build → cada setState (filtro, búsqueda,
  // StreamBuilder de jugadores) relanzaba el pipeline completo de
  // recomendaciones (spinner + trabajo repetido). Se cachea por pantalla.
  Future<List<ScoutRecommendation>>? _scoutRecommendationsFuture;

  // Tab controller para los modos de contratación
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _searchController.addListener(() {
      if (!_isDisposed && mounted) {
        setState(
          () => _searchQuery = _searchController.text.toLowerCase().trim(),
        );
      }
    });
  }

  /// Verifica si la ventana de transferencias está abierta
  /// Mantenerlo consistente con `TransferResponseService`.
  /// Ventana de verano: jornadas 1-8
  /// Ventana de invierno: jornadas 22-26
  bool _isTransferWindowOpen(int? currentGameweek) {
    if (currentGameweek == null) return false;

    // Ventana de verano (inicio de temporada)
    if (currentGameweek >= 1 && currentGameweek <= 8) return true;

    // Ventana de invierno
    if (currentGameweek >= 22 && currentGameweek <= 26) return true;

    return false;
  }

  /// Obtiene el nombre de la ventana actual o cuándo abre la siguiente
  String _getTransferWindowStatus(int? currentGameweek) {
    if (currentGameweek == null) return 'Mercado cerrado';

    if (currentGameweek >= 1 && currentGameweek <= 8) {
      return 'Ventana de verano abierta';
    }
    if (currentGameweek >= 22 && currentGameweek <= 26) {
      return 'Ventana de invierno abierta';
    }

    // Mercado cerrado - mostrar cuándo abre
    if (currentGameweek < 22) {
      final gamesUntilWinter = 22 - currentGameweek;
      return 'Mercado cerrado (abre en jornada 22, faltan $gamesUntilWinter)';
    } else {
      return 'Mercado cerrado (abre en próxima temporada)';
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dataManager = DataManagerProvider.of(context);
    final bg = AppColors.background(context);
    final surf = AppColors.surface(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            FmTopBar(
              title: 'MERCADO DE TRANSFERENCIAS',
              onBack: () => Navigator.pop(context),
              trailing: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _coinChip(surf, border, textP),
              ),
            ),

            // Transfer window status banner
            StreamBuilder<db.GameState?>(
              stream: dataManager.gameStateRepository.watchGameState(),
              builder: (context, gsSnapshot) {
                final gameState = gsSnapshot.data;
                if (gameState == null) return const SizedBox.shrink();

                final isOpen = _isTransferWindowOpen(gameState.currentGameweek);
                final status = _getTransferWindowStatus(
                  gameState.currentGameweek,
                );
                final r = Responsive.of(context);

                return Container(
                  margin: EdgeInsets.fromLTRB(
                    r.s(16),
                    r.s(12),
                    r.s(16),
                    r.s(8),
                  ),
                  padding: EdgeInsets.all(r.s(12)),
                  decoration: BoxDecoration(
                    color: isOpen
                        ? AppColors.green.withValues(alpha: 0.1)
                        : AppColors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isOpen
                          ? AppColors.green.withValues(alpha: 0.3)
                          : AppColors.red.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isOpen
                            ? Icons.check_circle_rounded
                            : Icons.lock_rounded,
                        color: isOpen ? AppColors.green : AppColors.red,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          status,
                          style: TextStyle(
                            color: textP,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

            // Tabs para los modos de contratación
            Container(
              margin: EdgeInsets.symmetric(
                horizontal: Responsive.of(context).s(16),
                vertical: Responsive.of(context).s(8),
              ),
              decoration: BoxDecoration(
                color: surf,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: border),
              ),
              child: TabBar(
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                labelColor: Colors.white,
                unselectedLabelColor: textS,
                labelStyle: TextStyle(
                  fontSize: Responsive.of(context).sp(10),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
                unselectedLabelStyle: TextStyle(
                  fontSize: Responsive.of(context).sp(10),
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
                dividerColor: Colors.transparent,
                padding: const EdgeInsets.all(4),
                tabs: const [
                  Tab(text: 'COMPRA'),
                  Tab(text: 'NEGOCIAR'),
                  Tab(text: 'PRÉSTAMO'),
                  Tab(text: 'LIBRES'),
                  Tab(text: 'VENDER'),
                ],
              ),
            ),

            Padding(
              padding: EdgeInsets.fromLTRB(
                Responsive.of(context).s(16),
                Responsive.of(context).s(8),
                Responsive.of(context).s(16),
                Responsive.of(context).s(8),
              ),
              child: _searchBar(surf, border, textS, textP),
            ),

            SizedBox(
              height: Responsive.of(context).s(44),
              child: ListView.separated(
                padding: EdgeInsets.symmetric(
                  horizontal: Responsive.of(context).s(16),
                ),
                scrollDirection: Axis.horizontal,
                itemBuilder: (_, i) => _filterChip(
                  label: _filters[i],
                  active: i == _activeFilter,
                  onTap: () => setState(() => _activeFilter = i),
                ),
                separatorBuilder: (_, index) => const SizedBox(width: 10),
                itemCount: _filters.length,
              ),
            ),
            const SizedBox(height: 8),

            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildDirectPurchaseTab(dataManager),
                  _buildNegotiationTab(dataManager),
                  _buildLoanTab(dataManager),
                  _buildFreeAgentsTab(dataManager),
                  _buildSellTab(dataManager),
                ],
              ),
            ),
          ],
        ),
      ),
      // ✅ Bottom Nav Bar ahora es global en MainNavigationScreen
      // Ya no se incluye aquí para evitar duplicados
    );
  }

  Widget _coinChip(Color surf, Color border, Color textP) {
    final dataManager = DataManagerProvider.of(context);
    return StreamBuilder<db.GameState?>(
      stream: dataManager.gameStateRepository.watchGameState(),
      builder: (context, gsSnapshot) {
        final funds = gsSnapshot.data?.fundsMillions;
        final label = funds != null ? '€${funds}M' : '---';
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.background(context).withValues(alpha: 0.7),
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
                label,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  color: textP,
                  letterSpacing: 1,
                  height: 1.1,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _searchBar(Color surf, Color border, Color hintColor, Color textP) {
    final r = Responsive.of(context);
    return Container(
      height: r.s(44),
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(r.cardRadius),
        border: Border.all(color: border),
      ),
      padding: EdgeInsets.symmetric(horizontal: r.s(12)),
      child: Row(
        children: [
          Icon(Icons.search_rounded, color: hintColor),
          SizedBox(width: r.s(8)),
          Expanded(
            child: TextField(
              controller: _searchController,
              style: TextStyle(color: textP, fontSize: r.sp(14)),
              decoration: InputDecoration(
                hintText: 'Buscar jugadores…',
                hintStyle: TextStyle(color: hintColor),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
          if (_searchQuery.isNotEmpty)
            GestureDetector(
              onTap: () => _searchController.clear(),
              child: Icon(
                Icons.close_rounded,
                color: hintColor,
                size: r.icon(18),
              ),
            ),
        ],
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    final bg = active ? AppColors.primary : Colors.transparent;
    final fg = active ? Colors.white : AppColors.textP(context);
    final border = active
        ? AppColors.primary.withValues(alpha: 0.35)
        : AppColors.div(context);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: fg,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB BUILDERS
  // ══════════════════════════════════════════════════════════════════════════

  /// Tab de compra directa - Comprar inmediatamente al precio de mercado
  Widget _buildDirectPurchaseTab(DataManager dataManager) {
    final surf = AppColors.surface(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    return StreamBuilder<db.GameState?>(
      stream: dataManager.gameStateRepository.watchGameState(),
      builder: (context, gsSnap) {
        final userTeamId = gsSnap.data?.teamId;
        return StreamBuilder<List<db.Player>>(
          stream: dataManager.playerRepository.watchPlayers(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }

            var players = _filterPlayers(snapshot.data ?? [], userTeamId);

            if (players.isEmpty) {
              return _emptyState(textS);
            }

            // Mostrar recomendaciones solo sin filtros
            final showRecommendations =
                _activeFilter == 0 && _searchQuery.isEmpty;

            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              itemCount: showRecommendations
                  ? players.length + 1
                  : players.length,
              itemBuilder: (context, index) {
                if (showRecommendations && index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _scoutRecommendationsSection(
                      dataManager,
                      surf,
                      border,
                      textP,
                      textS,
                    ),
                  );
                }

                final playerIndex = showRecommendations ? index - 1 : index;
                final player = players[playerIndex];

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _playerCardWithActions(
                    player: player,
                    transferType: TransferType.directPurchase,
                    surf: surf,
                    border: border,
                    textP: textP,
                    textS: textS,
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  /// Tab de negociación - Hacer ofertas que pueden ser negociadas
  Widget _buildNegotiationTab(DataManager dataManager) {
    final surf = AppColors.surface(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    return StreamBuilder<db.GameState?>(
      stream: dataManager.gameStateRepository.watchGameState(),
      builder: (context, gsSnap) {
        final userTeamId = gsSnap.data?.teamId;
        return StreamBuilder<List<db.Player>>(
          stream: dataManager.playerRepository.watchPlayers(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }

            var players = _filterPlayers(snapshot.data ?? [], userTeamId);

            if (players.isEmpty) {
              return _emptyState(textS);
            }

            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              itemCount: players.length,
              itemBuilder: (context, index) {
                final player = players[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _playerCardWithActions(
                    player: player,
                    transferType: TransferType.negotiation,
                    surf: surf,
                    border: border,
                    textP: textP,
                    textS: textS,
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  /// Tab de préstamo - Contratar temporalmente
  Widget _buildLoanTab(DataManager dataManager) {
    final surf = AppColors.surface(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    return StreamBuilder<db.GameState?>(
      stream: dataManager.gameStateRepository.watchGameState(),
      builder: (context, gsSnap) {
        final userTeamId = gsSnap.data?.teamId;
        return StreamBuilder<List<db.Player>>(
          stream: dataManager.playerRepository.watchPlayers(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }

            // Para préstamo, mismo criterio que el detalle del jugador
            // (MER-15-FIX: el detalle ofrece préstamo a <=24 o rating<=75;
            // antes la pestaña solo mostraba <=23 → jugadores prestables
            // ocultos).
            var players = _filterPlayers(
              snapshot.data ?? [],
              userTeamId,
            )
                .where((p) => p.age <= 24 || p.rating <= 75)
                .toList();

            if (players.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.loop_rounded, size: 64, color: textS),
                    const SizedBox(height: 16),
                    Text(
                      'No hay jugadores disponibles para préstamo',
                      style: TextStyle(color: textS),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Los préstamos están disponibles para jugadores jóvenes (≤23 años)',
                      style: TextStyle(
                        color: textS.withValues(alpha: 0.7),
                        fontSize: 12,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              itemCount: players.length,
              itemBuilder: (context, index) {
                final player = players[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _playerCardWithActions(
                    player: player,
                    transferType: TransferType.loan,
                    surf: surf,
                    border: border,
                    textP: textP,
                    textS: textS,
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  /// Calcula valor de mercado aproximado para un agente libre
  int _calcFreeAgentValue(int rating, int age) {
    final base = (rating - 58).toDouble() * (rating - 58) / 25.0;
    double ageFactor;
    if (age <= 21) {
      ageFactor = 0.85;
    } else if (age <= 24) {
      ageFactor = 1.0;
    } else if (age <= 27) {
      ageFactor = 0.90;
    } else if (age <= 29) {
      ageFactor = 0.70;
    } else if (age <= 31) {
      ageFactor = 0.45;
    } else {
      ageFactor = 0.20;
    }
    final value = base * ageFactor * 0.75;
    return (value * 1000000).round().clamp(500000, 25000000);
  }

  /// Rellena el pool de agentes libres con jugadores aleatorios si hay menos de 15
  Future<void> _ensureFreeAgentPool(
    DataManager dm,
    List<db.Player> current,
  ) async {
    if (_generatingFreeAgents) return;
    if (current.length >= 15) return;
    if (!mounted) return;
    setState(() => _generatingFreeAgents = true);

    const targetCount = 25;
    final toGenerate = targetCount - current.length;
    final rng = Random();

    const positions = ['portero', 'defensa', 'medio', 'delantero'];
    const posDetails = {
      'portero': ['Portero'],
      'defensa': ['Central', 'Lateral derecho', 'Lateral izquierdo', 'Líbero'],
      'medio': ['Pivote', 'Mediocampista', 'Organizador', 'Interior'],
      'delantero': [
        'Delantero centro',
        'Extremo derecho',
        'Extremo izquierdo',
        'Segundo delantero',
      ],
    };
    const nationalities = [
      'España',
      'Francia',
      'Brasil',
      'Argentina',
      'Alemania',
      'Italia',
      'Portugal',
      'Países Bajos',
      'Bélgica',
      'Uruguay',
      'Colombia',
      'México',
      'Senegal',
      'Costa de Marfil',
      'Nigeria',
      'Ghana',
      'Croacia',
      'Serbia',
      'Marruecos',
      'Túnez',
      'Suecia',
      'Dinamarca',
      'Polonia',
      'Turquía',
    ];
    const firstNames = [
      'Carlos',
      'Pablo',
      'Lucas',
      'Mateo',
      'Sergio',
      'Diego',
      'Marcos',
      'Nicolás',
      'Adrián',
      'Iker',
      'Karim',
      'Antoine',
      'Mohamed',
      'Ivan',
      'Luca',
      'Jack',
      'James',
      'Marcus',
      'Leandro',
      'Bruno',
      'Thiago',
      'Rafael',
      'Emre',
      'Kylian',
      'Ousmane',
      'Sandro',
      'Victor',
      'Alexis',
      'Manuel',
      'Roberto',
      'Davide',
      'Ricard',
      'Yusuf',
      'Ilkay',
      'Riyad',
      'Achraf',
      'Sofyan',
      'Wilfried',
      'Edouard',
      'Jonathan',
      'Kevin',
      'Jordi',
    ];
    const lastNames = [
      'García',
      'López',
      'Hernández',
      'Torres',
      'Martínez',
      'Romero',
      'Fernández',
      'Costa',
      'Silva',
      'Pereira',
      'Santos',
      'Alves',
      'Müller',
      'Schmidt',
      'Becker',
      'Weber',
      'Wagner',
      'Fischer',
      'Dupont',
      'Bernard',
      'Martin',
      'Thomas',
      'Laurent',
      'Dubois',
      'Rossi',
      'Ferrari',
      'Romano',
      'Ricci',
      'Conti',
      'Moretti',
      'Diallo',
      'Traore',
      'Koné',
      'Camara',
      'Bamba',
      'Sessegnon',
      'Vidal',
      'Herrera',
      'Méndez',
      'Castillo',
      'Vargas',
      'Moreno',
      'Hakimi',
      'Amrabat',
      'Ziyech',
      'Ndombele',
      'Dembelé',
      'Coman',
    ];

    try {
      for (int i = 0; i < toGenerate; i++) {
        final pos = positions[rng.nextInt(positions.length)];
        final detail = posDetails[pos]![rng.nextInt(posDetails[pos]!.length)];
        final nat = nationalities[rng.nextInt(nationalities.length)];
        final first = firstNames[rng.nextInt(firstNames.length)];
        final last = lastNames[rng.nextInt(lastNames.length)];
        final age = 20 + rng.nextInt(14); // 20–33
        final rating = 62 + rng.nextInt(21); // 62–82
        final potential = (rating + rng.nextInt(8)).clamp(rating, 95);
        final mv = _calcFreeAgentValue(rating, age);
        final salary = (mv * 0.003).round().clamp(5000, 80000); // weekly

        await dm.playerRepository.createPlayerFast(
          teamId: 'free_agent',
          name: '$first $last',
          position: pos,
          positionDetail: detail,
          nationality: nat,
          age: age,
          rating: rating,
          potential: potential,
          marketValue: mv,
          salary: salary,
        );
      }
    } catch (_) {
      // silently fail – UI will show what's available
    }

    if (mounted) setState(() => _generatingFreeAgents = false);
  }

  /// Tab de agentes libres - Jugadores sin equipo
  Widget _buildFreeAgentsTab(DataManager dataManager) {
    final surf = AppColors.surface(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    return StreamBuilder<List<db.Player>>(
      stream: dataManager.playerRepository.watchPlayers(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }

        // Todos los agentes libres en DB (antes de filtros)
        final allFreeAgents = (snapshot.data ?? [])
            .where(
              (p) =>
                  (p.teamId.isEmpty || p.teamId == 'free_agent') &&
                  // Excluir retirados
                  p.transferStatus != 'retired',
            )
            .toList();

        // Rellenar pool si hace falta (post-frame para no interferir con build)
        if (allFreeAgents.length < 15 && !_generatingFreeAgents) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _ensureFreeAgentPool(dataManager, allFreeAgents),
          );
        }

        // Jugadores sin equipo
        var players = allFreeAgents;

        // Aplicar filtros
        if (_activeFilter > 0) {
          const posMap = ['', 'portero', 'defensa', 'medio', 'delantero'];
          final pos = posMap[_activeFilter];
          players = players.where((p) => p.position == pos).toList();
        }

        if (_searchQuery.isNotEmpty) {
          players = players
              .where(
                (p) =>
                    p.name.toLowerCase().contains(_searchQuery) ||
                    (p.nationality ?? '').toLowerCase().contains(_searchQuery),
              )
              .toList();
        }

        if (players.isEmpty) {
          if (_generatingFreeAgents) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: AppColors.primary),
                  const SizedBox(height: 16),
                  Text(
                    'Buscando agentes libres...',
                    style: TextStyle(color: textS),
                  ),
                ],
              ),
            );
          }
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.person_off_outlined, size: 64, color: textS),
                const SizedBox(height: 16),
                Text(
                  'No hay agentes libres disponibles',
                  style: TextStyle(color: textS),
                ),
              ],
            ),
          );
        }

        return Column(
          children: [
            if (_generatingFreeAgents)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Actualizando mercado...',
                      style: TextStyle(fontSize: 12, color: textS),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                itemCount: players.length,
                itemBuilder: (context, index) {
                  final player = players[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _playerCardWithActions(
                      player: player,
                      transferType: TransferType.freeAgent,
                      surf: surf,
                      border: border,
                      textP: textP,
                      textS: textS,
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // HELPER METHODS
  // ══════════════════════════════════════════════════════════════════════════

  List<db.Player> _filterPlayers(List<db.Player> players, String? userTeamId) {
    // Excluir jugadores del propio equipo y agentes libres (excepto en tab específico)
    var filtered = players
        .where(
          (p) =>
              p.teamId != userTeamId &&
              p.teamId.isNotEmpty &&
              p.teamId != 'free_agent' &&
              // Excluir estados terminales: vendido o retirado
              (p.transferStatus == null ||
                  (p.transferStatus != 'completed' &&
                      p.transferStatus != 'retired')),
        )
        .toList();

    // Filtro por posición
    if (_activeFilter > 0) {
      const posMap = ['', 'portero', 'defensa', 'medio', 'delantero'];
      final pos = posMap[_activeFilter];
      filtered = filtered.where((p) => p.position == pos).toList();
    }

    // Filtro por búsqueda
    if (_searchQuery.isNotEmpty) {
      filtered = filtered
          .where(
            (p) =>
                p.name.toLowerCase().contains(_searchQuery) ||
                (p.nationality ?? '').toLowerCase().contains(_searchQuery) ||
                p.position.toLowerCase().contains(_searchQuery),
          )
          .toList();
    }

    // MER-16-FIX: orden estable por rating descendente (antes el orden
    // dependía de la BD/inserción, mezclando 60s con 90s).
    filtered.sort((a, b) => b.rating.compareTo(a.rating));

    return filtered;
  }

  Widget _emptyState(Color textS) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.shopping_bag_outlined, size: 64, color: textS),
          const SizedBox(height: 16),
          Text(
            _searchQuery.isNotEmpty
                ? 'Sin resultados para "$_searchQuery"'
                : 'No hay jugadores disponibles',
            style: TextStyle(color: textS),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // PLAYER CARD WITH TRANSFER ACTIONS — DISEÑO PROFESIONAL
  // ══════════════════════════════════════════════════════════════════════════

  Widget _playerCardWithActions({
    required db.Player player,
    required TransferType transferType,
    required Color surf,
    required Color border,
    required Color textP,
    required Color textS,
  }) {
    final age = _calculateAge(player.birthDate);
    // Precio único y consistente con el detalle: marketValue de BD.
    // _estimateMarketValue() solo como fallback si el jugador no tiene valor.
    final priceValue = player.marketValue > 0
        ? player.marketValue
        : _estimateMarketValue(
            player.rating,
            age,
            player.potential,
          );
    final price = _formatPrice(priceValue);
    final accentColor = _getTransferTypeColor(transferType);
    final posColor = PositionHelper.getBestColor(
      player.position,
      player.positionDetail,
    );
    final posLabel = PositionHelper.getBestLabel(
      player.position,
      player.positionDetail,
    );
    final ratingColor = player.rating >= 85
        ? const Color(0xFFFFD700)
        : player.rating >= 80
        ? AppColors.green
        : player.rating >= 75
        ? AppColors.blue
        : AppColors.primary;

    return InkWell(
      onTap: () => _navigateToPlayerDetail(player),
      borderRadius: BorderRadius.circular(Responsive.of(context).cardRadius),
      child: Container(
        decoration: BoxDecoration(
          color: surf,
          borderRadius: BorderRadius.circular(
            Responsive.of(context).cardRadius,
          ),
          border: Border.all(color: border),
          boxShadow: [
            BoxShadow(
              color: accentColor.withValues(alpha: 0.06),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            // ── Franja de color superior ──
            Container(
              height: 4,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(Responsive.of(context).cardRadius),
                ),
                gradient: LinearGradient(
                  colors: [accentColor, accentColor.withValues(alpha: 0.3)],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                Responsive.of(context).s(14),
                Responsive.of(context).s(12),
                Responsive.of(context).s(14),
                0,
              ),
              child: Row(
                children: [
                  // Rating badge circular
                  Container(
                    width: Responsive.of(context).s(52),
                    height: Responsive.of(context).s(52),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          ratingColor.withValues(alpha: 0.25),
                          ratingColor.withValues(alpha: 0.08),
                        ],
                      ),
                      border: Border.all(
                        color: ratingColor.withValues(alpha: 0.6),
                        width: 2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${player.rating}',
                      style: TextStyle(
                        fontSize: Responsive.of(context).sp(18),
                        fontWeight: FontWeight.w900,
                        color: ratingColor,
                      ),
                    ),
                  ),
                  SizedBox(width: Responsive.of(context).s(12)),
                  // Datos del jugador
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          player.name,
                          style: TextStyle(
                            fontSize: Responsive.of(context).sp(15),
                            fontWeight: FontWeight.w800,
                            color: textP,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: Responsive.of(context).s(5)),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: posColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: posColor.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                posLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: posColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$age años',
                              style: TextStyle(fontSize: 12, color: textS),
                            ),
                            const SizedBox(width: 4),
                            Text('·', style: TextStyle(color: textS)),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                player.nationality ?? '',
                                style: TextStyle(fontSize: 12, color: textS),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // Precio
                  if (transferType != TransferType.freeAgent)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          price,
                          style: TextStyle(
                            fontSize: Responsive.of(context).sp(15),
                            fontWeight: FontWeight.w900,
                            color: textP,
                          ),
                        ),
                        if ((player.potential ?? 0) > 0)
                          Text(
                            'POT ${player.potential}',
                            style: TextStyle(
                              fontSize: 10,
                              color: AppColors.green,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.green.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppColors.green.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        'GRATIS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppColors.green,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // ── Divider ──
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: Responsive.of(context).s(14),
                vertical: Responsive.of(context).s(10),
              ),
              child: Divider(height: 1, color: border),
            ),
            // ── Footer: tipo transferencia + CTA ──
            Padding(
              padding: EdgeInsets.fromLTRB(
                Responsive.of(context).s(14),
                0,
                Responsive.of(context).s(14),
                Responsive.of(context).s(12),
              ),
              child: Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            transferType.icon,
                            style: const TextStyle(fontSize: 13),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              transferType.description,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: accentColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      Text(
                        'Ver ficha',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 11,
                        color: accentColor,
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

  Color _getTransferTypeColor(TransferType type) {
    switch (type) {
      case TransferType.directPurchase:
        return AppColors.green;
      case TransferType.negotiation:
        return AppColors.blue;
      case TransferType.loan:
        return AppColors.accent;
      case TransferType.freeAgent:
        return AppColors.green;
      case TransferType.releaseClause:
        return AppColors.red;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // NAVIGATION
  // ══════════════════════════════════════════════════════════════════════════

  /// Navega a la pantalla de detalle del jugador en el mercado
  Future<void> _navigateToPlayerDetail(db.Player player) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => PlayerMarketDetailScreen(player: player),
      ),
    );

    // Si hubo una acción exitosa, podríamos refrescar la lista
    if (result == true && mounted) {
      setState(() {
        // Refrescar si es necesario
      });
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TRANSFER HANDLERS
  // ══════════════════════════════════════════════════════════════════════════

  /// Maneja la compra directa de un jugador
  Future<void> _handleDirectPurchase(
    db.Player player,
    int priceInMillions,
  ) async {
    final dataManager = DataManagerProvider.of(context);

    // Verificar ventana de transferencias
    final gameState = await dataManager.gameStateRepository.getGameState();
    if (gameState == null || !mounted) return;

    final userTeamId = gameState.teamId;
    if (userTeamId == null || userTeamId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inicia una carrera antes de contratar')),
      );
      return;
    }

    // Verificar límite de plantilla (30 jugadores)
    final currentSquad = await dataManager.playerRepository.getPlayersByTeam(
      userTeamId,
    );
    if (currentSquad.length >= 30) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '⚠️ Plantilla completa (${currentSquad.length}/30). Vende jugadores antes de contratar.',
            ),
            backgroundColor: AppColors.red,
            duration: Duration(seconds: 4),
          ),
        );
      }
      return;
    }

    if (!_isTransferWindowOpen(gameState.currentGameweek)) {
      _showTransferWindowClosedDialog(gameState.currentGameweek);
      return;
    }

    // Diálogo de confirmación
    final confirmed = await showDialog<bool>(
      // ignore: use_build_context_synchronously
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface(context),
        title: Row(
          children: [
            Text(
              'Compra directa',
              style: TextStyle(color: AppColors.textP(context)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '¿Comprar a ${player.name} por €${priceInMillions}M?',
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
              'El jugador se unirá a tu plantilla inmediatamente.',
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
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.green,
              foregroundColor: Colors.white,
            ),
            child: const Text('Comprar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // F3-01-FIX: releer el estado fresco TRAS el diálogo. El snapshot inicial
    // puede estar obsoleto (una venta/compra concurrente pudo cambiar los
    // fondos durante los segundos del diálogo). Antes, la compra con snapshot
    // viejo pisaba la acreditación de la operación concurrente y, si los
    // fondos bajaban, el jugador entraba "gratis" (updatePlayer se ejecutaba
    // antes de la validación de fondos).
    final freshGs = await dataManager.gameStateRepository.getGameState();
    if (!mounted || freshGs == null) return;
    if (freshGs.teamId == null || freshGs.teamId!.isEmpty) return;

    // FIX-AUDIT-A1: re-validar la PROPRIEDAD del jugador con datos frescos
    // tras el diálogo. Antes solo se re-leía el estado del juego (fondos):
    // si el stream aún no había emitido tras una compra previa (o se abrió
    // este flujo desde otro punto de entrada), updatePlayer lo "recompraba"
    // y adjustFunds descontaba el precio UNA VEZ MÁS → doble gasto.
    final freshPlayer = await dataManager.playerRepository.getPlayer(player.id);
    if (!mounted) return;
    if (freshPlayer == null ||
        freshPlayer.teamId == freshGs.teamId ||
        freshPlayer.transferStatus == 'completed') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${player.name} ya no está disponible en el mercado.'),
          backgroundColor: AppColors.red,
        ),
      );
      return;
    }

    // Verificar fondos suficientes contra el valor fresco
    if (priceInMillions > freshGs.fundsMillions) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Fondos insuficientes. Tienes €${freshGs.fundsMillions}M, necesitas €${priceInMillions}M.',
            ),
            backgroundColor: AppColors.red,
          ),
        );
      }
      return;
    }

    try {
      // Actualizar equipo del jugador
      // PURCHASE-FIX: la compra directa no normalizaba el contrato (el jugador
      // conservaba el del club anterior → podía quedar "por vencer" de
      // inmediato) ni lo registraba en la tabla de contratos.
      final contractEndDate = _buildDefaultContractEndDate(
        freshGs.currentSeason,
      );
      await dataManager.playerRepository.updatePlayer(
        player.id,
        teamId: freshGs.teamId,
        contractEndDate: contractEndDate,
        contractYearsRemaining: 4,
        yearsAtClub: 0,
        transferStatus: 'completed',
      );

      try {
        await dataManager.contractRepository.createContract(
          playerId: player.id,
          salaryWeekly: player.salary,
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

      // Actualizar fondos (con el estado fresco)
      // DAT-13b-FIX: delta atómico bajo lock del gamestate (antes
      // saveGameState con un absoluto computado fuera del lock pisaba
      // operaciones concurrentes de dinero).
      await dataManager.gameStateRepository.adjustFunds(-priceInMillions);

      // Registrar transacción
      await dataManager.transactionRepository.createTransaction(
        type: 'expense',
        category: 'transfer',
        amount: priceInMillions.toDouble(),
        description: 'Compra de ${player.name} (${player.position})',
        relatedEntityId: player.id,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${player.name} contratado por €${priceInMillions}M'),
            backgroundColor: AppColors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(
          // FIX-AUDIT-VIS-2: no mostrar la excepción cruda al usuario.
          SnackBar(content: Text('Se produjo un error. Inténtalo de nuevo.')),
        );
      }
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // HELPER UI METHODS
  // ══════════════════════════════════════════════════════════════════════════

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

  void _showTransferWindowClosedDialog(int? currentGameweek) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface(context),
        title: Row(
          children: [
            Icon(Icons.lock_rounded, color: AppColors.red),
            const SizedBox(width: 8),
            Text(
              'Mercado cerrado',
              style: TextStyle(color: AppColors.textP(context)),
            ),
          ],
        ),
        content: Text(
          _getTransferWindowStatus(currentGameweek),
          style: TextStyle(color: AppColors.textS(context)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('ENTENDIDO'),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB VENDER — Jugadores propios
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildSellTab(DataManager dataManager) {
    final surf = AppColors.surface(context);
    final border = AppColors.div(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);

    return StreamBuilder<db.GameState?>(
      stream: dataManager.gameStateRepository.watchGameState(),
      builder: (context, gsSnap) {
        final userTeamId = gsSnap.data?.teamId;
        if (userTeamId == null) {
          return Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }
        return StreamBuilder<List<db.Player>>(
          stream: dataManager.playerRepository.watchPlayers(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }

            var players = (snapshot.data ?? [])
                .where((p) => p.teamId == userTeamId)
                .toList();

            if (_activeFilter > 0) {
              const posMap = ['', 'portero', 'defensa', 'medio', 'delantero'];
              players = players
                  .where((p) => p.position == posMap[_activeFilter])
                  .toList();
            }
            if (_searchQuery.isNotEmpty) {
              players = players
                  .where((p) => p.name.toLowerCase().contains(_searchQuery))
                  .toList();
            }

            if (players.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.sell_outlined, size: 64, color: textS),
                    const SizedBox(height: 16),
                    Text(
                      'No hay jugadores para vender',
                      style: TextStyle(color: textS),
                    ),
                  ],
                ),
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              itemCount: players.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.accent.withValues(alpha: 0.15),
                            AppColors.blue.withValues(alpha: 0.08),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.accent.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.info_outline_rounded,
                              color: AppColors.accent,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Toca un jugador para ver su valor de mercado y ponerlo en venta. Los fondos se añaden al presupuesto.',
                              style: TextStyle(fontSize: 12, color: textP),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final player = players[index - 1];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _sellPlayerCard(
                    player,
                    surf,
                    border,
                    textP,
                    textS,
                    dataManager,
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _sellPlayerCard(
    db.Player player,
    Color surf,
    Color border,
    Color textP,
    Color textS,
    DataManager dataManager,
  ) {
    final age = _calculateAge(player.birthDate);
    final value = player.marketValue > 0
        ? player.marketValue
        : _estimateMarketValue(player.rating, age, player.potential);
    final priceStr = _formatPrice(value);
    final posColor = PositionHelper.getBestColor(
      player.position,
      player.positionDetail,
    );
    final posLabel = PositionHelper.getBestLabel(
      player.position,
      player.positionDetail,
    );
    final ratingColor = player.rating >= 85
        ? const Color(0xFFFFD700)
        : player.rating >= 80
        ? AppColors.green
        : player.rating >= 75
        ? AppColors.blue
        : AppColors.primary;

    return InkWell(
      onTap: () => _handleSellPlayer(player, value, dataManager),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: surf,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              height: 4,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
                gradient: LinearGradient(
                  colors: [
                    AppColors.accent,
                    AppColors.accent.withValues(alpha: 0.3),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          ratingColor.withValues(alpha: 0.25),
                          ratingColor.withValues(alpha: 0.08),
                        ],
                      ),
                      border: Border.all(
                        color: ratingColor.withValues(alpha: 0.6),
                        width: 2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${player.rating}',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: ratingColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          player.name,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: textP,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: posColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: posColor.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                posLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: posColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$age años',
                              style: TextStyle(fontSize: 12, color: textS),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        priceStr,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.sell_rounded,
                              size: 12,
                              color: AppColors.accent,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'VENDER',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.accent,
                              ),
                            ),
                          ],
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

  Future<void> _handleSellPlayer(
    db.Player player,
    int valueInEuros,
    DataManager dataManager,
  ) async {
    final gameState = await dataManager.gameStateRepository.getGameState();
    if (gameState == null || !mounted) return;

    // MER-04-FIX: un jugador CEDIDO no es propiedad del club. Antes aparecía
    // en VENDER (teamId == userTeamId) y la venta duplicaba al jugador:
    // cobrabas y a fin de temporada returnLoansEndingInSeason te lo devolvía
    // (dinero infinito + plantilla del comprador corrupta).
    final activeLoans = await dataManager.playerLoanRepository
        .getActiveLoansForPlayer(player.id);
    if (!mounted) return;
    if (activeLoans.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Este jugador está cedido y no puede venderse.',
          ),
          backgroundColor: AppColors.red,
        ),
      );
      return;
    }

    final userTeamId = gameState.teamId;
    if (userTeamId == null || userTeamId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inicia una carrera antes de vender')),
      );
      return;
    }

    if (!_isTransferWindowOpen(gameState.currentGameweek)) {
      _showTransferWindowClosedDialog(gameState.currentGameweek);
      return;
    }

    final age = _calculateAge(player.birthDate);

    // Multi-step dialog: price picker → AI simulation → results
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SellPlayerDialog(
        player: player,
        fairValue: valueInEuros,
        currentFunds: gameState.fundsMillions,
        playerAge: age,
      ),
    );

    if (result == null || !mounted) return;
    final soldForM = result['priceM'] as double;
    // MER-08-FIX: etiqueta alineada con el importe que se acredita (round a M
    // enteros); antes mostraba '€1.4M' y se cobraban 1M.
    final soldLabel = _SellPlayerDialogState._fmtM(soldForM.roundToDouble());
    final buyerName = result['buyer'] as String;

    // FIX-AUDIT-M11: el diálogo multi-paso tarda segundos (búsqueda de
    // compradores + simulación IA) y las validaciones MER-04/ventana se
    // hicieron ANTES de abrirlo. Re-validar con datos FRESCOS que el jugador
    // sigue siendo nuestro: si mientras tanto se vendió por una oferta
    // entrante aceptada en otro flujo, updatePlayer lo movía igual y
    // adjustFunds acreditaba el precio UNA VEZ MÁS (doble cobro).
    final freshSellPlayer = await dataManager.playerRepository.getPlayer(
      player.id,
    );
    final freshGs = await dataManager.gameStateRepository.getGameState();
    if (!mounted) return;
    if (freshSellPlayer == null ||
        freshGs == null ||
        freshSellPlayer.teamId != freshGs.teamId ||
        (freshSellPlayer.transferStatus ?? '') == 'completed') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${player.name} ya no está disponible para vender.'),
          backgroundColor: AppColors.red,
        ),
      );
      return;
    }

    try {
      // C4-FIX: resolver el comprador real por ID. Antes el pool de
      // compradores se comparaba por nombre exacto ('Manchester City' vs
      // 'Manchester City FC') y, al no coincidir, el jugador caía a
      // 'free_agent': el usuario cobraba el traspaso sin que nadie pagara y
      // podía re-ficharlo gratis (dinero infinito). Si no hay club real,
      // la venta se cancela.
      final allTeams = await dataManager.teamRepository.getAllTeamsAsList();
      final buyerTeam = _resolveBuyerTeam(allTeams, buyerName);

      if (buyerTeam == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No se encontró un club real con ese nombre. Venta cancelada.',
              ),
              backgroundColor: AppColors.red,
            ),
          );
        }
        return;
      }

      if (buyerTeam.id == userTeamId) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No puedes venderte un jugador a ti mismo.'),
              backgroundColor: AppColors.red,
            ),
          );
        }
        return;
      }

      final soldForMInt = soldForM.round();
      // C4-FIX (edge): fundsMillions es entero, así que una venta inferior a
      // €1M (jugadores de bajo valor) se redondeaba a 0 y el jugador salía
      // GRATIS. Se exige un mínimo de €1M.
      if (soldForMInt < 1) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'El valor de venta es demasiado bajo (mínimo €1M).',
              ),
              backgroundColor: AppColors.red,
            ),
          );
        }
        return;
      }
      if (buyerTeam.budgetMillions < soldForMInt) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${buyerTeam.name} no tiene presupuesto suficiente para '
                'esta venta.',
              ),
              backgroundColor: AppColors.red,
            ),
          );
        }
        return;
      }

      // El comprador paga con su presupuesto.
      // F3-07-FIX: delta dentro del lock (antes valor absoluto calculado con
      // el snapshot posiblemente obsoleto de buyerTeam → pisaba cambios).
      await dataManager.teamRepository.adjustTeamBudget(
        buyerTeam.id,
        -soldForMInt,
      );

      // El jugador pasa al club comprador
      await dataManager.playerRepository.updatePlayer(
        player.id,
        teamId: buyerTeam.id,
        // F2-09-FIX: sin transferStatus='completed', el jugador vendido
        // reaparecía en la pestaña de COMPRA (solo la venta por oferta
        // entrante lo marcaba) y se podía recomprar.
        transferStatus: 'completed',
      );

      // C7-FIX (consistencia) + DAT-13b-FIX: acreditación por delta ATÓMICO
      // bajo lock del gamestate (antes saveGameState con un absoluto
      // computado fuera del lock pisaba operaciones concurrentes de dinero).
      await dataManager.gameStateRepository.adjustFunds(soldForMInt);

      await dataManager.transactionRepository.createTransaction(
        type: 'income',
        category: 'transfer',
        // MER-08/FIN-12-FIX: registrar el MISMO importe que se acredita a los
        // fondos (soldForMInt = soldForM.round()); antes la transacción
        // registraba el fraccionario (€2.4M) mientras los fondos subían el
        // entero (2M) → histórico y saldo divergían.
        amount: soldForMInt.toDouble(),
        description: 'Venta de ${player.name} a ${buyerTeam.name}',
        relatedEntityId: player.id,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${player.name} vendido a ${buyerTeam.name} por $soldLabel',
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.green,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al vender: $e'),
            backgroundColor: AppColors.red,
          ),
        );
      }
    }
  }

  /// C4-FIX: resuelve el club real por nombre, normalizando sufijos comunes
  /// (' FC', ' CF', ' AFC', ' Club', ...) para tolerar el pool de compradores.
  /// Devuelve null si no existe un club real: en ese caso la venta se cancela
  /// (antes caía a 'free_agent' y creaba dinero de la nada).
  db.Team? _resolveBuyerTeam(List<db.Team> teams, String buyerName) {
    String norm(String s) {
      var n = s.toLowerCase().trim();
      for (final suffix in const [
        ' fc', ' cf', ' afc', ' club', ' sad', ' bv', ' ud', ' cd', ' ac',
        ' sc',
      ]) {
        if (n.endsWith(suffix)) {
          n = n.substring(0, n.length - suffix.length).trim();
        }
      }
      // Quitar tildes y caracteres no alfanuméricos
      const diacritics = {
        'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u',
        'ü': 'u', 'ñ': 'n', 'ç': 'c', 'à': 'a', 'è': 'e',
        'ö': 'o', 'ä': 'a',
      };
      final sb = StringBuffer();
      for (final ch in n.split('')) {
        sb.write(diacritics[ch] ?? ch);
      }
      return sb
          .toString()
          .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    }

    final target = norm(buyerName);
    if (target.isEmpty) return null;

    for (final t in teams) {
      if (norm(t.name) == target) return t;
    }

    // Fallback: coincidencia parcial solo si ambos nombres son largos
    for (final t in teams) {
      final tn = norm(t.name);
      if (tn.isEmpty) continue;
      if ((tn.contains(target) || target.contains(tn)) &&
          target.length >= 5 &&
          tn.length >= 5) {
        return t;
      }
    }
    return null;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // PRICING AND FORMATTING
  // ══════════════════════════════════════════════════════════════════════════

  int _estimateMarketValue(int rating, [int age = 27, int? potential]) {
    // Base por rating
    double base;
    if (rating >= 90) {
      base = 120000000;
    } else if (rating >= 87) {
      base = 90000000;
    } else if (rating >= 85) {
      base = 65000000;
    } else if (rating >= 82) {
      base = 45000000;
    } else if (rating >= 80) {
      base = 30000000;
    } else if (rating >= 77) {
      base = 18000000;
    } else if (rating >= 75) {
      base = 12000000;
    } else if (rating >= 72) {
      base = 7000000;
    } else if (rating >= 70) {
      base = 4000000;
    } else if (rating >= 65) {
      base = 2000000;
    } else {
      base = 800000;
    }

    // Ajuste por edad
    double ageMultiplier;
    if (age <= 20) {
      ageMultiplier = 1.4;
    } else if (age <= 23) {
      ageMultiplier = 1.25;
    } else if (age <= 26) {
      ageMultiplier = 1.1;
    } else if (age <= 29) {
      ageMultiplier = 0.95;
    } else if (age <= 32) {
      ageMultiplier = 0.75;
    } else {
      ageMultiplier = 0.5;
    }

    // Ajuste por potencial
    double potMultiplier = 1.0;
    if (potential != null) {
      final gap = potential - rating;
      if (gap >= 15) {
        potMultiplier = 1.3;
      } else if (gap >= 10) {
        potMultiplier = 1.15;
      } else if (gap >= 5) {
        potMultiplier = 1.05;
      }
    }

    return (base * ageMultiplier * potMultiplier).round();
  }

  String _formatPrice(int value) {
    if (value >= 1000000) {
      return '€${(value / 1000000).toStringAsFixed(1)}M';
    } else if (value >= 1000) {
      return '€${(value / 1000).toStringAsFixed(0)}K';
    }
    return '€$value';
  }

  Widget _scoutRecommendationsSection(
    DataManager dataManager,
    Color surf,
    Color border,
    Color textP,
    Color textS,
  ) {
    // F3-12-FIX: reutilizar el future cacheado en el State (ver campo
    // _scoutRecommendationsFuture) para no relanzar las recomendaciones en
    // cada rebuild.
    final recommendationsFuture = _scoutRecommendationsFuture ??=
        ScoutRecommendationService(dataManager).getRecommendations();

    return FutureBuilder<List<ScoutRecommendation>>(
      future: recommendationsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: surf,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: border),
            ),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        final recommendations = snapshot.data ?? [];
        if (recommendations.isEmpty) {
          return const SizedBox.shrink();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Título de la sección
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primary.withValues(alpha: 0.2),
                    AppColors.blue.withValues(alpha: 0.1),
                  ],
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.person_search_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Recomendaciones del Cazatalentos',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: textP,
                            letterSpacing: 0.5,
                          ),
                        ),
                        Text(
                          'Contrataciones sugeridas para tu equipo',
                          style: TextStyle(fontSize: 12, color: textS),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Lista horizontal de recomendaciones (deslizable, funciona en web/PC con mouse)
            SizedBox(
              height: 210,
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                  },
                ),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.only(left: 4, right: 16),
                  itemCount: recommendations.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final rec = recommendations[index];
                    return _recommendedPlayerCard(
                      rec,
                      surf,
                      border,
                      textP,
                      textS,
                    );
                  },
                ),
              ),
            ),
            if (recommendations.length > 1) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.swipe_rounded, size: 14, color: textS),
                  const SizedBox(width: 4),
                  Text(
                    'Desliza para ver más',
                    style: TextStyle(fontSize: 11, color: textS),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _recommendedPlayerCard(
    ScoutRecommendation rec,
    Color surf,
    Color border,
    Color textP,
    Color textS,
  ) {
    final player = rec.player;
    final priorityColor = rec.priority == PositionPriority.high
        ? AppColors.red
        : rec.priority == PositionPriority.medium
        ? AppColors.accent
        : AppColors.green;

    return GestureDetector(
      onTap: () {
        // Mostrar detalle y opción de compra
        _showPlayerDetail(player, surf, border, textP, textS);
      },
      child: Container(
        width: 280,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: surf,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: priorityColor, width: 2),
          boxShadow: [
            BoxShadow(
              color: priorityColor.withValues(alpha: 0.15),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabecera con badge de prioridad
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: priorityColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    rec.priority == PositionPriority.high
                        ? 'PRIORIDAD'
                        : rec.priority == PositionPriority.medium
                        ? 'RECOMENDADO'
                        : 'OPORTUNIDAD',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: priorityColor,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _getPositionLabel(player.position),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Nombre del jugador
            Text(
              player.name,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: textP,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              player.nationality ?? '',
              style: TextStyle(fontSize: 12, color: textS),
            ),
            const SizedBox(height: 8),
            // Stats
            Row(
              children: [
                _statBadge('OVR', player.rating.toString(), AppColors.blue),
                const SizedBox(width: 6),
                _statBadge('POT', player.potential.toString(), AppColors.green),
                const SizedBox(width: 6),
                _statBadge('Edad', player.age.toString(), textS),
              ],
            ),
            const SizedBox(height: 10),
            // Razón de recomendación
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.background(context).withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                rec.reason,
                style: TextStyle(fontSize: 11, color: textS),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Spacer(),
            // Precio
            Row(
              children: [
                Icon(
                  Icons.monetization_on_rounded,
                  color: AppColors.green,
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text(
                  '€${rec.priceEstimate}M',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.green,
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.trending_up_rounded,
                  color: AppColors.accent,
                  size: 14,
                ),
                const SizedBox(width: 2),
                Text(
                  '+${rec.improvement.toInt()}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.accent,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statBadge(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(width: 3),
          Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  String _getPositionLabel(String position) {
    switch (position) {
      case 'portero':
        return 'POR';
      case 'defensa':
        return 'DEF';
      case 'medio':
        return 'CEN';
      case 'delantero':
        return 'DEL';
      default:
        return position.toUpperCase().substring(0, position.length.clamp(0, 3));
    }
  }

  void _showPlayerDetail(
    db.Player player,
    Color surf,
    Color border,
    Color textP,
    Color textS,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: surf,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          player.name,
          style: TextStyle(color: textP, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Posición: ${player.position}',
              style: TextStyle(color: textS),
            ),
            Text(
              'Nacionalidad: ${player.nationality}',
              style: TextStyle(color: textS),
            ),
            Text('Edad: ${player.age}', style: TextStyle(color: textS)),
            Text('Rating: ${player.rating}', style: TextStyle(color: textS)),
            Text(
              'Potencial: ${player.potential}',
              style: TextStyle(color: textS),
            ),
            const SizedBox(height: 12),
            Text(
              'Precio: ${_formatPrice(player.marketValue)}',
              style: TextStyle(
                color: AppColors.green,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _handleDirectPurchase(
                player,
                // FIN-16-FIX: clamp mínimo 1M (un valor < 0,5M se redondeaba
                // a 0 → compra GRATIS).
                (player.marketValue / 1000000).round().clamp(1, 999).toInt(),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Comprar'),
          ),
        ],
      ),
    );
  }

  // Calculate age from birthDate string
  int _calculateAge(String? birthDate) {
    if (birthDate == null || birthDate.isEmpty) return 25; // Default
    try {
      final dob = DateTime.parse(birthDate);
      final now = DateTime.now();
      int age = now.year - dob.year;
      if (now.month < dob.month ||
          (now.month == dob.month && now.day < dob.day)) {
        age--;
      }
      return age;
    } catch (e) {
      return 25; // Default on parse error
    }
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
