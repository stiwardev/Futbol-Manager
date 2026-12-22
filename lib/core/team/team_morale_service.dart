import 'dart:developer' as developer;
import 'dart:math';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import '../models/player_personality.dart';
import '../services/game_clock.dart';

/// Team morale and chemistry management service
///
/// Features:
/// - Individual player morale (0-100)
/// - Team chemistry based on personality interactions
/// - Match result effects on morale
/// - Performance modifiers based on morale
class TeamMoraleService {
  final DataManager _dataManager;
  final Random _random = Random();

  // Cache for personalities (avoid repeated JSON parsing)
  final Map<String, PlayerPersonality> _personalityCache = {};

  TeamMoraleService({required DataManager dataManager})
    : _dataManager = dataManager;

  /// Process morale changes after a match
  Future<void> processMatchMorale({
    required String matchId,
    required String homeTeamId,
    required String awayTeamId,
    required int homeScore,
    required int awayScore,
    List<String>? homeBenchedPlayerIds,
    List<String>? awayBenchedPlayerIds,
  }) async {
    try {
      // Determine result
      final homeWon = homeScore > awayScore;
      final awayWon = awayScore > homeScore;
      final draw = homeScore == awayScore;

      // Process home team
      await _updateTeamMoraleAfterMatch(
        teamId: homeTeamId,
        won: homeWon,
        draw: draw,
        benchedPlayerIds: homeBenchedPlayerIds ?? [],
      );

      // Process away team
      await _updateTeamMoraleAfterMatch(
        teamId: awayTeamId,
        won: awayWon,
        draw: draw,
        benchedPlayerIds: awayBenchedPlayerIds ?? [],
      );

      debugPrint('✅ Morale updated after match $matchId');
    } catch (e, st) {
      debugPrint('❌ Error processing match morale: $e');
      developer.log(st.toString());
    }
  }

  /// Update team morale after match
  Future<void> _updateTeamMoraleAfterMatch({
    required String teamId,
    required bool won,
    required bool draw,
    required List<String> benchedPlayerIds,
  }) async {
    final players = await _dataManager.playerRepository.getPlayersByTeam(
      teamId,
    );

    for (final player in players) {
      final currentMorale = player.morale ?? 70;
      final wasBenched = benchedPlayerIds.contains(player.id);

      // Base morale change
      int moraleChange = 0;
      if (won) {
        moraleChange = 5;
      } else if (!draw) {
        moraleChange = -5;
      } else {
        moraleChange = _random.nextBool() ? 1 : -1;
      }

      // Benched penalty
      if (wasBenched) {
        moraleChange -= 2;
      }

      // Apply personality modifiers
      final personality = await _getPlayerPersonality(player.id);
      final modifier = personality.getMoraleChangeModifier(
        won,
        draw,
        wasBenched,
      );
      moraleChange = (moraleChange * modifier).round();

      // Calculate new morale
      final newMorale = (currentMorale + moraleChange).clamp(0, 100);

      // Update player
      await _dataManager.playerRepository.updatePlayer(
        player.id,
        morale: newMorale,
      );
    }
  }

  /// Award morale boost for new contract
  Future<void> applyContractBonus(String playerId) async {
    try {
      final player = await _dataManager.playerRepository.getPlayer(playerId);
      if (player == null) return;

      final currentMorale = player.morale ?? 70;
      final newMorale = (currentMorale + 4).clamp(0, 100);

      await _dataManager.playerRepository.updatePlayer(
        playerId,
        morale: newMorale,
      );

      debugPrint('📝 Contract morale bonus: ${player.name} → $newMorale');
    } catch (e) {
      debugPrint('❌ Error applying contract bonus: $e');
    }
  }

  /// Calculate team chemistry score (0-100)
  Future<double> calculateTeamChemistry(String teamId) async {
    try {
      final players = await _dataManager.playerRepository.getPlayersByTeam(
        teamId,
      );

      if (players.length < 2) return 70.0; // Default for small squads

      double totalChemistry = 0.0;
      int comparisons = 0;

      // Compare each pair of players
      for (int i = 0; i < players.length; i++) {
        for (int j = i + 1; j < players.length; j++) {
          final personality1 = await _getPlayerPersonality(players[i].id);
          final personality2 = await _getPlayerPersonality(players[j].id);

          final chemistryMod = personality1.getChemistryModifier(personality2);
          totalChemistry +=
              50 + (chemistryMod * 2); // Base 50, modified by chemistry
          comparisons++;
        }
      }

      if (comparisons == 0) return 70.0;

      final avgChemistry = totalChemistry / comparisons;
      return avgChemistry.clamp(0.0, 100.0);
    } catch (e) {
      debugPrint('❌ Error calculating team chemistry: $e');
      return 70.0;
    }
  }

  /// Calculate average team morale (0-100)
  Future<double> calculateAverageTeamMorale(String teamId) async {
    try {
      final players = await _dataManager.playerRepository.getPlayersByTeam(
        teamId,
      );

      if (players.isEmpty) return 70.0;

      final totalMorale = players.fold<int>(
        0,
        (sum, player) => sum + (player.morale ?? 70),
      );

      return totalMorale / players.length;
    } catch (e) {
      debugPrint('❌ Error calculating team morale: $e');
      return 70.0;
    }
  }

  /// Get performance modifier for a player based on morale and personality
  /// Returns multiplier (e.g., 1.03 = +3%, 0.95 = -5%)
  Future<double> getPlayerPerformanceModifier(String playerId) async {
    try {
      final player = await _dataManager.playerRepository.getPlayer(playerId);
      if (player == null) return 1.0;

      final morale = player.morale ?? 70;
      double modifier = 1.0;

      // High morale boost
      if (morale > 80) {
        modifier += 0.03; // +3%
      }

      // Low morale penalty
      if (morale < 40) {
        modifier -= 0.05; // -5%
      }

      // Apply personality modifier
      final personality = await _getPlayerPersonality(playerId);
      final personalityMod = personality.getPerformanceModifier(morale);
      modifier += personalityMod;

      return modifier.clamp(0.90, 1.10);
    } catch (e) {
      debugPrint('❌ Error getting performance modifier: $e');
      return 1.0;
    }
  }

  /// Apply team-wide morale boost (e.g., from club legend presence)
  Future<void> applyTeamMoraleBoost({
    required String teamId,
    required int boost,
    required String reason,
  }) async {
    try {
      final players = await _dataManager.playerRepository.getPlayersByTeam(
        teamId,
      );

      for (final player in players) {
        final currentMorale = player.morale ?? 70;
        final newMorale = (currentMorale + boost).clamp(0, 100);

        await _dataManager.playerRepository.updatePlayer(
          player.id,
          morale: newMorale,
        );
      }

      debugPrint('✨ Team morale boost: $teamId (+$boost) - $reason');
    } catch (e) {
      debugPrint('❌ Error applying team morale boost: $e');
    }
  }

  /// Check if team has club legend and apply morale bonus
  Future<void> checkForClubLegends(String teamId) async {
    try {
      final players = await _dataManager.playerRepository.getPlayersByTeam(
        teamId,
      );

      for (final player in players) {
        // Check if player is a legend (5+ years, 200+ appearances, or 100+ goals)
        final yearsAtClub = player.yearsAtClub ?? 0;
        final appearances = player.appearances;
        final goals = player.goals;

        final isLegend = yearsAtClub >= 5 || appearances >= 200 || goals >= 100;

        if (isLegend) {
          await applyTeamMoraleBoost(
            teamId: teamId,
            boost: 3,
            reason: 'Club legend ${player.name} present',
          );
          break; // Only apply once per team
        }
      }
    } catch (e) {
      debugPrint('❌ Error checking for club legends: $e');
    }
  }

  /// Decay morale gradually over time (call weekly).
  ///
  /// FIX-AUDIT-PERF: un único UPDATE masivo en vez de ~1000 updatePlayer
  /// fila a fila (cada uno leía snapshot y reescribía TODA la row).
  /// Efecto idéntico: ±1 hacia 70 solo donde aplica.
  Future<void> applyMoraleDecay() async {
    try {
      // MORALE-CLOCK-FIX: updated_at con fecha de JUEGO (GameClock), coherente
      // con el resto del contenido simulado (transacciones, noticias).
      DateTime stamp = DateTime.now();
      try {
        final gs = await _dataManager.gameStateRepository.getGameState();
        stamp = GameClock.now(
          currentSeason: gs?.currentSeason,
          currentGameweek: gs?.currentGameweek ?? 1,
        );
      } catch (_) {}
      final updated = await _dataManager.database.customUpdate(
        'UPDATE players SET '
            'morale = CASE WHEN morale > 70 THEN morale - 1 ELSE morale + 1 END, '
            'updated_at = ?, '
            'is_synced = 0, '
            'version = version + 1 '
            'WHERE is_active = 1 AND morale IS NOT NULL AND morale != 70',
        variables: [drift.Variable(stamp)],
        updates: {_dataManager.database.players},
      );
      debugPrint('✅ Morale decay aplicado (bulk): $updated filas');
    } catch (e) {
      debugPrint('❌ Error applying morale decay: $e');
    }
  }

  /// Get or create player personality from database
  /// Uses caching to avoid repeated JSON parsing
  Future<PlayerPersonality> _getPlayerPersonality(String playerId) async {
    // Check cache first
    if (_personalityCache.containsKey(playerId)) {
      return _personalityCache[playerId]!;
    }

    // FIX-AUDIT-N2: leer la personalidad PERSISTIDA en player_personalities
    // en vez de generar una aleatoria. Antes este stub creaba un carácter
    // distinto en cada arranque de la app (el cache era solo por sesión) y
    // los modificadores de moral/rendimiento cambiaban sin explicación,
    // además de contradecir a ai_transfer_service, que SÍ lee la tabla.
    PlayerPersonality personality;
    try {
      final result = await (_dataManager.database.select(
        _dataManager.database.playerPersonalities,
      )..where((tbl) => tbl.playerId.equals(playerId))).getSingleOrNull();

      if (result != null) {
        personality = PlayerPersonality.fromJson(result.traitsJson);
      } else {
        // Sin fila persistida (jugadores antiguos): generar y devolver sin
        // cachear no ayuda; se genera una y queda estable en esta sesión.
        personality = PlayerPersonality.generateRandom(
          playerId,
          random: _random,
        );
      }
    } catch (e) {
      developer.log('⚠️ No se pudo cargar personalidad de $playerId: $e');
      personality = PlayerPersonality.generateRandom(
        playerId,
        random: _random,
      );
    }
    _personalityCache[playerId] = personality;

    return personality;
  }

  /// Clear personality cache (call when needed to free memory)
  void clearCache() {
    _personalityCache.clear();
  }
}
