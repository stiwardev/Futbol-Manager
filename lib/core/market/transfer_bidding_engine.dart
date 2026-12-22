import 'dart:math';
import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

/// Engine for competitive transfer market with bidding wars
///
/// Features:
/// - Multiple clubs can bid on the same player
/// - Bidding wars increase transfer price
/// - Clubs may withdraw if price too high
/// - Player decision based on multiple factors
class TransferBiddingEngine {
  final DataManager _dataManager;
  final Random _random = Random();

  // Configuration
  static const int maxBiddingRounds = 3;
  static const double maxSpendingPerBid = 0.5; // 50% of budget

  TransferBiddingEngine({required DataManager dataManager})
    : _dataManager = dataManager;

  /// Initialize a bidding war for a player
  /// Returns the winning team ID and final transfer fee, or null if all withdrew
  Future<BiddingResult?> startBiddingWar({
    required String playerId,
    required List<String> interestedTeamIds,
    required int basePrice,
  }) async {
    try {
      debugPrint(
        '⚔️ Bidding war started for player $playerId: ${interestedTeamIds.length} teams',
      );

      final player = await _dataManager.playerRepository.getPlayer(playerId);
      if (player == null) return null;

      // Get team data for all interested teams
      final teams = <db.Team>[];
      for (final teamId in interestedTeamIds) {
        final team = await _dataManager.teamRepository.getTeam(teamId);
        if (team != null) teams.add(team);
      }

      if (teams.isEmpty) return null;

      // BID-ENTRY-FIX: validar presupuesto AL ENTRAR, no solo al subir. El
      // tope documentado (maxSpendingPerBid = 50%) no se aplicaba en ninguna
      // parte: equipos que no podían pagar NI la puja base participaban,
      // retiraban en ronda 1 y contaminaban el conteo de competidores.
      // Condición equivalente: budget >= basePrice / 0.5.
      final minBudgetToEnter = (basePrice / maxSpendingPerBid).ceil();
      final affordableTeams = teams
          .where((t) => t.budgetMillions >= minBudgetToEnter)
          .toList();

      debugPrint(
        '  ✅ ${affordableTeams.length}/${teams.length} clubs pueden pagar la '
        'puja base (tope 50%: €${_formatPrice(minBudgetToEnter)} de presupuesto)',
      );

      if (affordableTeams.isEmpty) return null;

      // Initialize bids (todo en MILLONES, como budgetMillions del juego)
      final activeBids = <TeamBid>[];
      for (final team in affordableTeams) {
        activeBids.add(
          TeamBid(
            teamId: team.id,
            teamName: team.name,
            currentBid: basePrice,
            maxBudget: team.budgetMillions,
            reputation: team.reputation,
            withdrawn: false,
          ),
        );
      }

      int currentRound = 1;
      int currentPrice = basePrice;

      // Conduct bidding rounds
      while (currentRound <= maxBiddingRounds &&
          activeBids.where((b) => !b.withdrawn).length > 1) {
        debugPrint(
          '  Round $currentRound: Price €${_formatPrice(currentPrice)}',
        );

        // Each team decides whether to increase bid or withdraw
        for (final bid in activeBids) {
          if (bid.withdrawn) continue;

          final willBid = await _shouldTeamContinueBidding(
            bid: bid,
            currentPrice: currentPrice,
            round: currentRound,
            player: player,
          );

          if (!willBid) {
            bid.withdrawn = true;
            debugPrint('    ❌ ${bid.teamName} withdrew');
          } else {
            // BID-INCREASE-FIX: subida de 10-15%. Antes podía llegar al 20%
            // mientras el check de retirada estimaba la siguiente puja con
            // 1.15× → un club "podía pagar" según el estimate y aun así
            // firmaba una oferta por encima de su tope.
            final increase =
                (currentPrice * (0.10 + _random.nextDouble() * 0.05)).toInt();
            bid.currentBid = currentPrice + increase;
            debugPrint(
              '    ✅ ${bid.teamName} bid €${_formatPrice(bid.currentBid)}',
            );
          }
        }

        // Update current price to highest bid
        final activeBidsList = activeBids.where((b) => !b.withdrawn).toList();
        if (activeBidsList.isNotEmpty) {
          currentPrice = activeBidsList
              .map((b) => b.currentBid)
              .reduce((a, b) => a > b ? a : b);
        }

        currentRound++;
      }

      // Determine winner
      final remainingBids = activeBids.where((b) => !b.withdrawn).toList();

      if (remainingBids.isEmpty) {
        debugPrint('  ❌ All teams withdrew');
        return null;
      }

      // If multiple teams remain, player chooses based on preferences
      if (remainingBids.length > 1) {
        remainingBids.sort((a, b) {
          final scoreA = _calculatePlayerPreferenceScore(a, player);
          final scoreB = _calculatePlayerPreferenceScore(b, player);
          return scoreB.compareTo(scoreA);
        });
      }

      final winner = remainingBids.first;

      // BID-PRICE-FIX: el ganador paga la MEJOR puja alcanzada, no su propia
      // oferta (que podía ser inferior a la de otro pujante → el vendedor
      // cobraba menos y el mejor postor desaparecía sin efecto). Techo: el
      // presupuesto del ganador; el chequeo duro del llamador se mantiene.
      var bestBid = basePrice;
      for (final b in remainingBids) {
        if (b.currentBid > bestBid) bestBid = b.currentBid;
      }
      var finalPrice = bestBid;
      if (finalPrice > winner.maxBudget) finalPrice = winner.maxBudget;

      debugPrint(
        '  🏆 Winner: ${winner.teamName} for €${_formatPrice(finalPrice)}',
      );

      return BiddingResult(
        winningTeamId: winner.teamId,
        winningTeamName: winner.teamName,
        finalPrice: finalPrice,
        initialPrice: basePrice,
        numRounds: currentRound - 1,
        numCompetitors: interestedTeamIds.length,
      );
    } catch (e, st) {
      debugPrint('❌ Error in bidding war: $e');
      debugPrint(st.toString());
      return null;
    }
  }

  /// Check if team should continue bidding
  Future<bool> _shouldTeamContinueBidding({
    required TeamBid bid,
    required int currentPrice,
    required int round,
    required db.Player player,
  }) async {
    // Check budget constraint (50% max)
    final maxAffordable = (bid.maxBudget * maxSpendingPerBid).toInt();
    final nextBidEstimate = (currentPrice * 1.15).toInt();

    if (nextBidEstimate > maxAffordable) {
      return false; // Can't afford
    }

    // Calculate value assessment (marketValue en euros → millones)
    final playerValue =
        (player.marketValue / 1000000).clamp(0.5, 99999).toDouble();
    final overpriceRatio = currentPrice / playerValue;

    // Teams more likely to withdraw if price exceeds player value significantly
    if (overpriceRatio > 1.5) {
      return _random.nextDouble() > 0.7; // 30% continue
    } else if (overpriceRatio > 1.2) {
      return _random.nextDouble() > 0.5; // 50% continue
    } else if (overpriceRatio > 1.0) {
      return _random.nextDouble() > 0.3; // 70% continue
    }

    // Good value - very likely to continue
    return _random.nextDouble() > 0.2; // 80% continue
  }

  /// Calculate player's preference score for a team
  /// Higher score = player prefers this team
  double _calculatePlayerPreferenceScore(TeamBid bid, db.Player player) {
    double score = 0.0;

    // Reputation factor (0-100)
    score += bid.reputation.toDouble();

    // Bid amount factor (willingness to pay) - marketValue en euros → millones
    final playerValue =
        (player.marketValue / 1000000).clamp(0.5, 99999).toDouble();
    final bidGenerosity = bid.currentBid / playerValue;
    score += bidGenerosity * 30;

    // Add some randomness (personality simulation)
    score += _random.nextDouble() * 20;

    return score;
  }

  /// Quick check if multiple teams want the same player
  /// This is called by AITransferService to decide if bidding war should start
  Future<bool> isPlayerHighlyContested(String playerId) async {
    // This is a placeholder - in real implementation, we'd track
    // which teams have this player on their shopping list
    // For now, simulate 20% chance of competition
    return _random.nextDouble() < 0.2;
  }

  String _formatPrice(int price) {
    // El engine trabaja en millones
    return '€${price}M';
  }
}

/// Represents a team's bid in the auction
class TeamBid {
  final String teamId;
  final String teamName;
  int currentBid;
  final int maxBudget;
  final int reputation;
  bool withdrawn;

  TeamBid({
    required this.teamId,
    required this.teamName,
    required this.currentBid,
    required this.maxBudget,
    required this.reputation,
    this.withdrawn = false,
  });
}

/// Result of a bidding war
class BiddingResult {
  final String winningTeamId;
  final String winningTeamName;
  final int finalPrice;
  final int initialPrice;
  final int numRounds;
  final int numCompetitors;

  BiddingResult({
    required this.winningTeamId,
    required this.winningTeamName,
    required this.finalPrice,
    required this.initialPrice,
    required this.numRounds,
    required this.numCompetitors,
  });

  // DIV-FIX: guard initialPrice <= 0 → NaN/Infinity.
  double get priceIncrease =>
      initialPrice > 0 ? (finalPrice - initialPrice) / initialPrice * 100 : 0;
}
