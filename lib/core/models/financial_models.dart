/// Financial Models
///
/// Data structures for advanced financial system:
/// - Ticket Revenue
/// - Sponsorship Deals
/// - Dynamic Player Valuation
///
/// These models extend the existing financial system with new revenue streams
/// and dynamic pricing mechanisms.
library;

/// Ticket Revenue Configuration
///
/// Represents a team's stadium ticket revenue system based on:
/// - Stadium capacity
/// - Team popularity (7-day moving average attendance rate)
/// - Current league position
/// - Whether match is against a rival
class TicketRevenueConfig {
  /// Unique identifier
  final String id;

  /// Team this configuration belongs to
  final String teamId;

  /// Stadium capacity in spectators
  final int stadiumCapacity;

  /// Base ticket price in thousands (€)
  /// Typical: 30-100
  final int baseTicketPrice;

  /// Current attendance fill rate (0.0-1.0)
  /// Affected by league position, popularity, rival status
  final double currentAttendanceRate;

  /// Team popularity multiplier (1.0-2.0)
  /// Higher for big clubs, recent winners, fan favorites
  final double popularityMultiplier;

  /// Last 10 matches average attendance percentage
  final List<double> attendanceHistory;

  /// Creation and update timestamps
  final DateTime createdAt;
  final DateTime updatedAt;

  TicketRevenueConfig({
    required this.id,
    required this.teamId,
    required this.stadiumCapacity,
    required this.baseTicketPrice,
    required this.currentAttendanceRate,
    required this.popularityMultiplier,
    required this.attendanceHistory,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Calculate expected revenue from ticket sales
  /// Takes into account: capacity, current form, league position, rival status
  int calculateMatchRevenue({
    required int leaguePosition,
    required bool isRivalMatch,
    required double currentForm, // 1-10 scale
  }) {
    // Base attendance from capacity
    double baseAttendance = stadiumCapacity * currentAttendanceRate;

    // League position modifier (top teams attract more fans)
    double positionMultiplier = 1.0;
    if (leaguePosition <= 3) {
      positionMultiplier = 1.3;
    } else if (leaguePosition <= 6) {
      positionMultiplier = 1.15;
    } else if (leaguePosition >= 14) {
      positionMultiplier = 0.85;
    }

    // Rival match boost (+20%)
    double rivalBoost = isRivalMatch ? 1.2 : 1.0;

    // Form impact (better form = more attendance)
    double formMultiplier = (currentForm / 7.0).clamp(0.7, 1.3);

    final attendance =
        (baseAttendance * positionMultiplier * rivalBoost * formMultiplier)
            .round()
            .clamp(0, stadiumCapacity);

    // Revenue calculation: attendance × ticket price
    // Price increases for premium matches (league position, rivals)
    double priceMultiplier = 1.0;
    if (leaguePosition <= 6) priceMultiplier += 0.15;
    if (isRivalMatch) priceMultiplier += 0.25;

    final ticketPrice = (baseTicketPrice * priceMultiplier).round();

    // UNITS-FIX: attendance × price son EUROS → dividir entre 1.000.000 para
    // millones (antes ~/1000 devolvía MILES con el comentario "millones":
    // un partido de 35.000 × €50 pagaba €1.750M en vez de €1,75M).
    // Piso de 1M por partido en casa (patrón FIN-06-FIX) para que los
    // clubes pequeños no pierdan la taquilla por redondeo entero.
    return ((attendance * ticketPrice) ~/ 1000000).clamp(1, 999);
  }

  /// Update attendance history (keep last 10 matches)
  TicketRevenueConfig updateAttendance(double newRate) {
    final updated = [...attendanceHistory, newRate];
    final limited = updated.length > 10
        ? updated.sublist(updated.length - 10)
        : updated;

    // Recalculate current rate as average of last 10
    final avgRate =
        limited.fold(0.0, (sum, rate) => sum + rate) / limited.length;

    return TicketRevenueConfig(
      id: id,
      teamId: teamId,
      stadiumCapacity: stadiumCapacity,
      baseTicketPrice: baseTicketPrice,
      currentAttendanceRate: avgRate,
      popularityMultiplier: popularityMultiplier,
      attendanceHistory: limited,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
    );
  }
}

/// Sponsorship Deal
///
/// Represents a sponsorship contract providing seasonal income
/// Types: shirt, stadium, league
class SponsorshipDeal {
  static int _idCounter = 0;

  /// Unique identifier
  final String id;

  /// Team this sponsorship is for
  final String teamId;

  /// Type of sponsorship: 'shirt', 'stadium', 'league'
  final String sponsorType;

  /// Sponsor company name
  final String sponsorName;

  /// Annual income from this deal (in millions)
  final int annualIncome;

  /// Weekly income in thousands (calculated from annual × 1000 ÷ 52)
  /// Uses thousands to preserve precision for annualIncome < 52M
  /// Example: €20M annual → €384K weekly (instead of €0M via integer division)
  int get weeklyIncomeThousands => (annualIncome * 1000 / 52).round();

  /// Weekly income in millions (rounded, may lose precision for small amounts)
  int get weeklyIncome => (annualIncome * 1000 ~/ 52 + 500) ~/ 1000;

  /// Contract start season (e.g., "2024/2025")
  final String startSeason;

  /// Contract end season (e.g., "2025/2026")
  final String endSeason;

  /// Current status: 'active', 'negotiating', 'expired', 'terminated'
  final String status;

  /// Additional requirements for sponsor (e.g., "Finish top 4", "European competition")
  final String? bonusCondition;

  /// Bonus amount if condition is met (in millions)
  final int? bonusAmount;

  /// Whether bonus condition was met
  final bool bonusEarned;

  /// Creation and update timestamps
  final DateTime createdAt;
  final DateTime updatedAt;

  SponsorshipDeal({
    required this.id,
    required this.teamId,
    required this.sponsorType,
    required this.sponsorName,
    required this.annualIncome,
    required this.startSeason,
    required this.endSeason,
    required this.status,
    this.bonusCondition,
    this.bonusAmount,
    required this.bonusEarned,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Check if deal is currently active.
  /// [currentSeason] ("2024/2025", opcional): si se indica, también comprueba
  /// que el contrato no haya vencido (endSeason >= currentSeason). Antes los
  /// contratos vivían para siempre porque solo se miraba el status.
  bool isActive([String? currentSeason]) {
    if (status != 'active') return false;
    if (currentSeason == null || currentSeason.isEmpty) return true;
    final endStartYear = int.tryParse(endSeason.split('/').first);
    final curStartYear = int.tryParse(currentSeason.split('/').first);
    if (endStartYear == null || curStartYear == null) return true;
    return endStartYear >= curStartYear;
  }

  /// Get total potential income (base + bonus if earned)
  int getTotalIncome() {
    return annualIncome +
        (bonusEarned && bonusAmount != null ? bonusAmount! : 0);
  }

  /// Create a new sponsorship deal
  static SponsorshipDeal create({
    required String teamId,
    required String sponsorType,
    required String sponsorName,
    required int annualIncome,
    required String currentSeason,
    required int durationYears,
    String? bonusCondition,
    int? bonusAmount,
  }) {
    return SponsorshipDeal(
      id: 'sponsor_${DateTime.now().microsecondsSinceEpoch}_${_idCounter++}',
      teamId: teamId,
      sponsorType: sponsorType,
      sponsorName: sponsorName,
      annualIncome: annualIncome,
      startSeason: currentSeason,
      endSeason: _addSeasonsToSeason(currentSeason, durationYears),
      status: 'active',
      bonusCondition: bonusCondition,
      bonusAmount: bonusAmount,
      bonusEarned: false,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  static String _addSeasonsToSeason(String season, int years) {
    // Parse "2024/2025" format
    final parts = season.split('/');
    if (parts.length != 2) return season;
    final startYear = int.parse(parts[0]);
    final newStart = startYear + years;
    final newEnd = newStart + 1;
    return '$newStart/$newEnd';
  }
}

/// Player Market Value Calculation Model
///
/// Dynamically calculates player market value based on:
/// - Base rating (1-99)
/// - Potential rating
/// - Age (with peak at 26-28)
/// - Recent performance (last 5 matches)
/// - Club reputation/league
/// - Contract length
class PlayerValuationModel {
  /// Player's current overall rating (1-99)
  final int rating;

  /// Player's potential rating (1-99)
  final int potential;

  /// Player's age in years
  final int age;

  /// Contract years remaining (affects value)
  final int contractYearsRemaining;

  /// Recent performance rating (1-10)
  /// Calculated as average of last 5 match ratings
  final double recentPerformance;

  /// Team's league position (1-20)
  /// Lower position = higher valuation
  final int leaguePosition;

  /// Team's reputation (1-100)
  /// Higher = more visibility, higher values
  final int teamReputation;

  /// Base market value from game data (in millions)
  /// Used as reference for scaling
  final int baseMarketValue;

  PlayerValuationModel({
    required this.rating,
    required this.potential,
    required this.age,
    required this.contractYearsRemaining,
    required this.recentPerformance,
    required this.leaguePosition,
    required this.teamReputation,
    required this.baseMarketValue,
  });

  /// Calculate dynamic market value in millions
  ///
  /// Returns adjusted market value based on multiple factors
  int calculateDynamicValue() {
    double multiplier = 1.0;
    double valueBase = baseMarketValue.toDouble();

    // 1. Rating impact (normalized to 0.7-1.3 range)
    // Rating 50 = 1.0x, Rating 99 = 1.3x, Rating 30 = 0.7x
    final ratingFactor = (rating - 30) / 69; // Normalize to 0-1
    multiplier *= 0.7 + (ratingFactor * 0.6); // 0.7 to 1.3

    // 2. Age impact (peak at ages 26-28)
    final ageFactor = _calculateAgeFactor();
    multiplier *= ageFactor;

    // 3. Potential impact (future growth potential)
    final potentialDiff = potential - rating;
    final potentialBoost = (potentialDiff / 20).clamp(-0.2, 0.3);
    multiplier += potentialBoost;

    // 4. Recent performance (short-term form)
    // 10.0 = +15%, 5.0 = baseline, 1.0 = -30%
    final performanceMultiplier = (0.5 + (recentPerformance / 10.0)).clamp(
      0.7,
      1.15,
    );
    multiplier *= performanceMultiplier;

    // 5. Contract length impact
    // Short contracts reduce value slightly (risk of leaving)
    final contractMultiplier = _calculateContractMultiplier();
    multiplier *= contractMultiplier;

    // 6. League position bonus
    // Top teams get better valuations for same player
    final leagueBonus = _calculateLeagueBonus();
    multiplier *= leagueBonus;

    // 7. Team reputation factor
    // Bigger clubs inflate player values slightly
    final reputationMultiplier = (50.0 + teamReputation) / 100.0; // 0.5 to 1.5
    multiplier *= (1.0 + (reputationMultiplier - 1.0) * 0.15); // Max 15% boost

    final finalValue = (valueBase * multiplier).round();

    // Enforce reasonable bounds
    return finalValue.clamp(1, 500); // 1M to 500M
  }

  /// Calculate age-based market value multiplier
  /// Peak at 26-28 years old
  double _calculateAgeFactor() {
    if (age < 16) return 0.1; // Youth prospect
    if (age < 20) return 0.5 + (age - 16) * 0.1; // Young talent
    if (age < 26) return 0.9 + (age - 20) * 0.05; // Growing
    if (age <= 28) return 1.2; // Peak years
    if (age < 32) return 1.2 - (age - 28) * 0.1; // Slight decline
    if (age < 35) return 0.8 - (age - 32) * 0.2; // Major decline
    return 0.1; // Veteran/exit career
  }

  /// Contract length multiplier
  /// (Longer contracts = better security = higher value)
  double _calculateContractMultiplier() {
    if (contractYearsRemaining <= 0) return 0.5; // About to leave
    if (contractYearsRemaining == 1) return 0.8;
    if (contractYearsRemaining == 2) return 0.95;
    if (contractYearsRemaining >= 5) return 1.1; // Long-term commitment
    return 1.0; // 3-4 years = baseline
  }

  /// League position bonus
  /// Playing in top positions = higher valuations
  double _calculateLeagueBonus() {
    if (leaguePosition <= 3) return 1.15; // Title contenders
    if (leaguePosition <= 6) return 1.08; // Top 6
    if (leaguePosition <= 10) return 1.0; // Middle of table
    if (leaguePosition >= 18) return 0.9; // Relegation zone
    return 1.0;
  }

  /// Get valuation explanation as human-readable text
  String getValuationBreakdown() {
    final ratingFactor = 0.7 + ((rating - 30) / 69) * 0.6;
    final ageMultiplier = _calculateAgeFactor();
    final contractMult = _calculateContractMultiplier();
    final leagueMult = _calculateLeagueBonus();
    final performanceMult = (0.5 + (recentPerformance / 10.0)).clamp(0.7, 1.15);

    return '''Market Value Analysis:
  Rating Impact: ${(ratingFactor * 100).toStringAsFixed(0)}%
  Age Factor (${age}yo): ${(ageMultiplier * 100).toStringAsFixed(0)}%
  Contract (${contractYearsRemaining}y): ${(contractMult * 100).toStringAsFixed(0)}%
  Performance (${recentPerformance.toStringAsFixed(1)}/10): ${(performanceMult * 100).toStringAsFixed(0)}%
  League Position ($leaguePosition): ${(leagueMult * 100).toStringAsFixed(0)}%''';
  }
}

/// Historical player valuation record
/// Track how player values change over time
class PlayerValuationHistory {
  final String id;
  final String playerId;
  final int week;
  final String season;
  final int marketValue; // in millions
  final int rating;
  final int age;
  final DateTime recordedAt;

  PlayerValuationHistory({
    required this.id,
    required this.playerId,
    required this.week,
    required this.season,
    required this.marketValue,
    required this.rating,
    required this.age,
    required this.recordedAt,
  });

  /// Get change from this record to a newer one
  int getValueChange(PlayerValuationHistory newer) {
    return newer.marketValue - marketValue;
  }

  /// Get percentage change
  double getPercentageChange(PlayerValuationHistory newer) {
    if (marketValue == 0) return 0;
    return (getValueChange(newer) / marketValue) * 100;
  }
}
