/// Sponsorship Management Service
///
/// Manages team sponsorship deals with seasonal income.
/// Features:
/// - Multiple sponsor types (shirt, stadium, league)
/// - Seasonal contracts with bonus conditions
/// - Automatic weekly income processing
/// - Renewal and negotiation system
library;

import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../models/financial_models.dart';

class SponsorshipService {
  final DataManager _dataManager;

  // In-memory cache for quick access
  final Map<String, List<SponsorshipDeal>> _cache = {};

  SponsorshipService({required DataManager dataManager})
    : _dataManager = dataManager {
    if (kDebugMode) {
      debugPrint('✓ SponsorshipService initialized');
    }
  }

  /// Get all active sponsorships for a team
  Future<List<SponsorshipDeal>> getActiveSponsorships(String teamId) async {
    await _loadFromDatabase(teamId);
    final cached = _cache[teamId] ?? [];
    final season = await _currentSeason();
    return cached.where((s) => s.isActive(season)).toList();
  }

  /// Get all sponsorships (active and inactive) for a team
  Future<List<SponsorshipDeal>> getAllSponsorships(String teamId) async {
    await _loadFromDatabase(teamId);
    return _cache[teamId] ?? [];
  }

  /// Sign new sponsor deal
  Future<SponsorshipDeal> signSponsorDeal({
    required String teamId,
    required String sponsorType, // 'shirt', 'stadium', 'league'
    required String sponsorName,
    required int annualIncome,
    required String currentSeason,
    required int durationYears,
    String? bonusCondition,
    int? bonusAmount,
  }) async {
    await _loadFromDatabase(teamId);

    // Validate sponsor type
    const validTypes = ['shirt', 'stadium', 'league'];
    if (!validTypes.contains(sponsorType)) {
      throw Exception('Invalid sponsor type: $sponsorType');
    }

    // Check if team already has sponsor of this type (exclusive)
    final existing = (_cache[teamId] ?? [])
        .where((s) => s.sponsorType == sponsorType && s.isActive())
        .toList();

    if (existing.isNotEmpty) {
      throw Exception(
        'Team already has active $sponsorType sponsor: ${existing.first.sponsorName}',
      );
    }

    final deal = SponsorshipDeal.create(
      teamId: teamId,
      sponsorType: sponsorType,
      sponsorName: sponsorName,
      annualIncome: annualIncome,
      currentSeason: currentSeason,
      durationYears: durationYears,
      bonusCondition: bonusCondition,
      bonusAmount: bonusAmount,
    );

    if (_cache[teamId] != null) {
      _cache[teamId]!.add(deal);
    } else {
      _cache[teamId] = [deal];
    }

    if (kDebugMode) {
      debugPrint(
        '✅ Sponsorship signed: $sponsorName ($sponsorType) - €${annualIncome}M/year',
      );
    }

    // Persist to database
    final userId = _dataManager.firebaseService.currentUserId;
    await _dataManager.sponsorshipRepository.createSponsorship(
      db.SponsorshipsCompanion(
        id: drift.Value(deal.id),
        teamId: drift.Value(teamId),
        sponsorType: drift.Value(sponsorType),
        sponsorName: drift.Value(sponsorName),
        annualIncome: drift.Value(annualIncome),
        startSeason: drift.Value(deal.startSeason),
        endSeason: drift.Value(deal.endSeason),
        currentSeason: drift.Value(currentSeason),
        durationYears: drift.Value(durationYears),
        status: const drift.Value('active'),
        bonusCondition: drift.Value(bonusCondition),
        bonusAmount: drift.Value(bonusAmount),
        bonusEarned: const drift.Value(false),
        userId: drift.Value(userId),
        isSynced: const drift.Value(false),
        createdAt: drift.Value(deal.createdAt),
        updatedAt: drift.Value(deal.updatedAt),
      ),
    );

    return deal;
  }

  /// Terminate an active sponsorship deal
  Future<void> terminateSponsorDeal(String dealId) async {
    for (final teamDeals in _cache.values) {
      final index = teamDeals.indexWhere((d) => d.id == dealId);
      if (index >= 0) {
        final oldDeal = teamDeals[index];
        teamDeals[index] = SponsorshipDeal(
          id: oldDeal.id,
          teamId: oldDeal.teamId,
          sponsorType: oldDeal.sponsorType,
          sponsorName: oldDeal.sponsorName,
          annualIncome: oldDeal.annualIncome,
          startSeason: oldDeal.startSeason,
          endSeason: oldDeal.endSeason,
          status: 'terminated',
          bonusCondition: oldDeal.bonusCondition,
          bonusAmount: oldDeal.bonusAmount,
          bonusEarned: oldDeal.bonusEarned,
          createdAt: oldDeal.createdAt,
          updatedAt: DateTime.now(),
        );
        break;
      }
    }

    if (kDebugMode) {
      debugPrint('❌ Sponsorship terminated: $dealId');
    }
  }

  /// Calculate total weekly sponsorship income
  Future<int> calculateWeeklySponsorshipIncome(String teamId) async {
    final active = await getActiveSponsorships(teamId);
    return active.fold<int>(0, (sum, deal) => sum + deal.weeklyIncome);
  }

  /// SPON-FIX: ingreso semanal en MILES de euros (precisión completa).
  /// El motor financiero trabaja en millones enteros; usar miles permite
  /// acumular el resto (<1M) y pagar la media exacta anual/52.
  Future<int> calculateWeeklySponsorshipIncomeThousands(String teamId) async {
    final active = await getActiveSponsorships(teamId);
    return active.fold<int>(
      0,
      (sum, deal) => sum + deal.weeklyIncomeThousands,
    );
  }

  // ── Auto-firmado / renovación (SPON-FIX) ─────────────────────────────────

  /// Garantiza que el equipo tenga patrocinadores activos de cada tipo.
  /// - Carreras nuevas: firma los contratos iniciales según reputación.
  /// - Contratos vencidos: renueva automáticamente con términos actualizados
  ///   (no hay UI de negociación aún; sin esto el ingreso caería a 0 al
  ///   expirar el contrato y el jugador no podría reactivarlo).
  Future<void> ensureDefaultSponsorships(String teamId) async {
    await _loadFromDatabase(teamId);

    final season = await _currentSeason();
    if (season == null || season.isEmpty) return;

    final team = await _dataManager.teamRepository.getTeam(teamId);
    if (team == null) return;

    final all = _cache[teamId] ?? [];
    final types = ['shirt', 'stadium', if (team.reputation >= 70) 'league'];

    for (final type in types) {
      final hasActive = all.any(
        (s) => s.sponsorType == type && s.isActive(season),
      );
      if (hasActive) continue;

      try {
        await signSponsorDeal(
          teamId: teamId,
          sponsorType: type,
          sponsorName: _pickSponsorName(type),
          annualIncome: _annualIncomeFor(type, team.reputation),
          currentSeason: season,
          durationYears: 3,
        );
        if (kDebugMode) {
          debugPrint(
            '🤝 Patrocinador $type firmado para ${team.name} '
            '(rep ${team.reputation})',
          );
        }
      } catch (e) {
        debugPrint('⚠️ No se pudo firmar patrocinio $type: $e');
      }
    }
  }

  /// Ingreso anual (en millones) según tipo de patrocinio y reputación.
  static int _annualIncomeFor(String sponsorType, int reputation) {
    switch (sponsorType) {
      case 'shirt':
        if (reputation >= 85) return 45;
        if (reputation >= 75) return 30;
        if (reputation >= 65) return 18;
        if (reputation >= 50) return 10;
        return 5;
      case 'stadium':
        if (reputation >= 85) return 32;
        if (reputation >= 75) return 20;
        if (reputation >= 65) return 12;
        if (reputation >= 50) return 6;
        return 3;
      case 'league':
        return reputation >= 80 ? 15 : 8;
      default:
        return 5;
    }
  }

  static const _shirtSponsors = [
    'AeroFly',
    'VoltEnergy',
    'NovaBank',
    'KitPro Sports',
    'Zenith Airlines',
  ];
  static const _stadiumSponsors = [
    'GlobalArena Group',
    'MegaCorp Industries',
    'Titanium Financial',
  ];
  static const _leagueSponsors = ['StarBet', 'UltraConnect', 'PrimeMedia'];

  static String _pickSponsorName(String sponsorType) {
    final lists = {
      'shirt': _shirtSponsors,
      'stadium': _stadiumSponsors,
      'league': _leagueSponsors,
    };
    final list = lists[sponsorType] ?? _shirtSponsors;
    return list[DateTime.now().microsecondsSinceEpoch % list.length];
  }

  /// Temporada actual del juego (p. ej. "2024/2025"), o null si no hay partida.
  Future<String?> _currentSeason() async {
    try {
      final gameState = await _dataManager.gameStateRepository.getGameState();
      return gameState?.currentSeason;
    } catch (e) {
      // FIX-LOG: sin temporada, los ingresos de patrocinio no se registran
      // con temporada; conviene rastrear por qué falló la lectura.
      debugPrint('⚠️ sponsorship: currentSeason ilegible: $e');
      return null;
    }
  }

  /// Calculate total seasonal sponsorship income including bonuses
  Future<int> calculateSeasonalSponsorshipIncome(String teamId) async {
    final all = await getAllSponsorships(teamId);
    final active = all.where((d) => d.isActive()).toList();

    return active.fold<int>(0, (sum, deal) => sum + deal.getTotalIncome());
  }

  /// Update sponsor bonus earned status
  Future<void> updateBonusStatus(String dealId, bool earned) async {
    for (final teamDeals in _cache.values) {
      final index = teamDeals.indexWhere((d) => d.id == dealId);
      if (index >= 0) {
        final oldDeal = teamDeals[index];
        teamDeals[index] = SponsorshipDeal(
          id: oldDeal.id,
          teamId: oldDeal.teamId,
          sponsorType: oldDeal.sponsorType,
          sponsorName: oldDeal.sponsorName,
          annualIncome: oldDeal.annualIncome,
          startSeason: oldDeal.startSeason,
          endSeason: oldDeal.endSeason,
          status: oldDeal.status,
          bonusCondition: oldDeal.bonusCondition,
          bonusAmount: oldDeal.bonusAmount,
          bonusEarned: earned,
          createdAt: oldDeal.createdAt,
          updatedAt: DateTime.now(),
        );
        break;
      }
    }

    if (kDebugMode) {
      debugPrint('🎯 Bonus status updated for deal: $dealId = $earned');
    }
  }

  /// Check and update bonus conditions
  /// Should be called at season end
  Future<void> evaluateSeasonBonuses(String teamId) async {
    final active = await getActiveSponsorships(teamId);
    final gameState = await _dataManager.gameStateRepository.getGameState();

    if (gameState == null) return;

    for (final deal in active) {
      if (deal.bonusCondition == null) continue;

      bool bonusEarned = false;

      // Evaluate condition
      switch (deal.bonusCondition) {
        case 'Finish top 4':
          bonusEarned =
              gameState.leaguePosition != null &&
              gameState.leaguePosition! <= 4;
          break;
        case 'Finish top 6':
          bonusEarned =
              gameState.leaguePosition != null &&
              gameState.leaguePosition! <= 6;
          break;
        case 'Win league':
          bonusEarned = gameState.leaguePosition == 1;
          break;
        case 'European competition':
          bonusEarned =
              gameState.leaguePosition != null &&
              gameState.leaguePosition! <= 4;
          break;
        case 'Avoid relegation':
          // FIX-BONO-DESCENSO: el bono se gana EVITANDO el descenso, es
          // decir, quedando FUERA de la zona (puestos 18-20 en una liga de
          // 20 equipos). Antes la comparación estaba invertida (> 18) y
          // premiaba acabar 19º o 20º — justo descendidos.
          bonusEarned =
              gameState.leaguePosition != null &&
              gameState.leaguePosition! <= 17;
          break;
      }

      if (bonusEarned) {
        await updateBonusStatus(deal.id, true);

        if (kDebugMode) {
          debugPrint(
            '🏆 Bonus earned for ${deal.sponsorName}: +€${deal.bonusAmount}M',
          );
        }
      }
    }
  }

  /// Get sponsorship by team and type
  Future<SponsorshipDeal?> getSponsorshipByType(
    String teamId,
    String sponsorType,
  ) async {
    final all = await getAllSponsorships(teamId);
    try {
      return all.firstWhere(
        (s) => s.sponsorType == sponsorType && s.isActive(),
      );
    } catch (e) {
      return null;
    }
  }

  /// Suggest sponsorship opportunities based on team performance
  Future<List<Map<String, dynamic>>> suggestNewDeals(String teamId) async {
    final gameState = await _dataManager.gameStateRepository.getGameState();
    final team = await _dataManager.teamRepository.getTeam(teamId);

    if (gameState == null || team == null) return [];

    final suggestions = <Map<String, dynamic>>[];
    final leaguePos = gameState.leaguePosition ?? 10;
    final reputation = team.reputation;

    // Suggest shirt sponsor
    int shirtValue = 5;
    if (leaguePos <= 4) shirtValue = 20;
    if (leaguePos <= 8) shirtValue = 15;
    if (reputation > 75) shirtValue += 5;

    suggestions.add({
      'type': 'shirt',
      'suggestedIncome': shirtValue,
      'maxDuration': 3,
      'reason': 'Strong team presence attracts premium shirt sponsors',
    });

    // Suggest stadium sponsor
    int stadiumValue = 8;
    if (reputation > 80) stadiumValue = 18;
    suggestions.add({
      'type': 'stadium',
      'suggestedIncome': stadiumValue,
      'maxDuration': 5,
      'reason': 'Stadium naming rights valuable for established clubs',
    });

    // Suggest league sponsor (less common but higher value)
    if (leaguePos <= 6) {
      suggestions.add({
        'type': 'league',
        'suggestedIncome': 12,
        'maxDuration': 2,
        'bonusCondition': 'European competition',
        'bonusAmount': 5,
        'reason': 'Top teams attract international sponsorships',
      });
    }

    return suggestions;
  }

  /// Helper to load sponsorships from database
  Future<void> _loadFromDatabase(String teamId) async {
    if (_cache.containsKey(teamId)) return; // Already loaded

    final dbSponsorships =
        await _dataManager.sponsorshipRepository.getSponsorshipsByTeam(teamId);

    // Convert DB entities to SponsorshipDeal models
    _cache[teamId] = dbSponsorships
        .map(
          (s) => SponsorshipDeal(
            id: s.id,
            teamId: s.teamId,
            sponsorType: s.sponsorType,
            sponsorName: s.sponsorName,
            annualIncome: s.annualIncome,
            startSeason: s.startSeason,
            endSeason: s.endSeason,
            status: s.status,
            bonusCondition: s.bonusCondition,
            bonusAmount: s.bonusAmount,
            bonusEarned: s.bonusEarned,
            createdAt: s.createdAt,
            updatedAt: s.updatedAt,
          ),
        )
        .toList();
  }

  /// Clear cache (for testing)
  void clearCache() {
    _cache.clear();
  }

  /// Get sponsorship summary for UI display
  Future<Map<String, dynamic>> getSponsorshipSummary(String teamId) async {
    final active = await getActiveSponsorships(teamId);
    final weeklyIncome = await calculateWeeklySponsorshipIncome(teamId);
    final seasonalIncome = await calculateSeasonalSponsorshipIncome(teamId);

    return {
      'activeCount': active.length,
      'sponsors': active
          .map(
            (s) => {
              'name': s.sponsorName,
              'type': s.sponsorType,
              'weeklyIncome': s.weeklyIncome,
              'hasBonus': s.bonusAmount != null,
            },
          )
          .toList(),
      'weeklyIncome': weeklyIncome,
      'seasonalIncome': seasonalIncome,
      'avgContractValue': active.isNotEmpty
          ? seasonalIncome ~/ active.length
          : 0,
    };
  }
}
