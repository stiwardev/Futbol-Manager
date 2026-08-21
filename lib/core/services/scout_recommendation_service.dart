import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

/// Servicio que genera recomendaciones de contrataciones del cazatalentos
/// basándose en las necesidades del equipo del usuario
class ScoutRecommendationService {
  final DataManager _dataManager;

  ScoutRecommendationService(this._dataManager);

  /// Obtiene recomendaciones de contrataciones para el equipo del usuario
  ///
  /// Analiza:
  /// - Posiciones con menos jugadores o con jugadores de bajo rating
  /// - Presupuesto disponible
  /// - Jugadores disponibles en el mercado que mejoren el equipo
  Future<List<ScoutRecommendation>> getRecommendations() async {
    final gameState = await _dataManager.gameStateRepository.getGameState();
    if (gameState == null) return [];

    final teamId = gameState.teamId;
    if (teamId == null) return [];

    // Obtener plantilla del usuario
    final userPlayers = await _dataManager.playerRepository.getPlayersByTeam(
      teamId,
    );
    if (userPlayers.isEmpty) return [];

    // Obtener presupuesto disponible
    final budget = gameState.fundsMillions;

    // Analizar necesidades del equipo
    final needs = _analyzeTeamNeeds(userPlayers);

    // Buscar jugadores recomendados
    final recommendations = await _findRecommendedPlayers(
      needs,
      budget,
      teamId,
      userPlayers,
    );

    return recommendations;
  }

  /// Analiza qué posiciones necesitan refuerzo
  List<PositionNeed> _analyzeTeamNeeds(List<db.Player> players) {
    final needs = <PositionNeed>[];

    // Contabilizar jugadores por posición y rating promedio
    final positionStats = <String, _PositionStats>{};

    for (final player in players) {
      final pos = player.position;
      if (!positionStats.containsKey(pos)) {
        positionStats[pos] = _PositionStats();
      }
      positionStats[pos]!.count++;
      positionStats[pos]!.totalRating += player.rating;
    }

    // Normalizar posiciones a formato español para conteo agrupado
    final normalizedStats = <String, _PositionStats>{};
    for (final entry in positionStats.entries) {
      final normalized = _normalizePosition(entry.key);
      normalizedStats.putIfAbsent(normalized, () => _PositionStats());
      normalizedStats[normalized]!.count += entry.value.count;
      normalizedStats[normalized]!.totalRating += entry.value.totalRating;
    }

    // Valores mínimos recomendados por posición (normalizada)
    final minPlayers = {'portero': 2, 'defensa': 6, 'medio': 6, 'delantero': 4};

    // Usar normalizedStats en lugar de positionStats

    // Analizar cada posición
    for (final entry in minPlayers.entries) {
      final position = entry.key;
      final minCount = entry.value;
      final stats = normalizedStats[position];

      if (stats == null || stats.count < minCount) {
        // Necesita más jugadores en esta posición
        needs.add(
          PositionNeed(
            position: position,
            priority: PositionPriority.high,
            reason: 'Plantilla corta (${stats?.count ?? 0}/$minCount)',
            targetRating: 75,
          ),
        );
      } else {
        // Verificar calidad promedio
        final avgRating = stats.totalRating / stats.count;
        if (avgRating < 70) {
          needs.add(
            PositionNeed(
              position: position,
              priority: PositionPriority.medium,
              reason: 'Mejorar calidad (Promedio: ${avgRating.toInt()})',
              targetRating: avgRating.toInt() + 10,
            ),
          );
        }
      }
    }

    // Ordenar por prioridad
    needs.sort((a, b) => b.priority.index.compareTo(a.priority.index));

    return needs;
  }

  /// Busca jugadores recomendados basándose en las necesidades
  Future<List<ScoutRecommendation>> _findRecommendedPlayers(
    List<PositionNeed> needs,
    int budget,
    String userTeamId,
    List<db.Player> userPlayers,
  ) async {
    final recommendations = <ScoutRecommendation>[];

    // Obtener todos los jugadores disponibles del mercado
    final allPlayers = await _dataManager.playerRepository
        .getAvailablePlayers();

    // Filtrar jugadores que no son del equipo del usuario.
    // MER-07/ENG-12-FIX: excluir retirados y agentes libres — se mostraban
    // como recomendaciones CON PRECIO y la compra cobraba marketValue por un
    // libre que en la pestaña LIBRES es gratis.
    final marketPlayers = allPlayers
        .where(
          (p) =>
              p.teamId != userTeamId &&
              p.teamId != 'free_agent' &&
              p.transferStatus != 'retired',
        )
        .toList();

    // P2.5 OPTIMIZATION: Build position-indexed map once O(n) instead of
    // scanning all marketPlayers per need O(n × needs)
    // Normalize positions so abbreviated (GK, CB, ST) match Spanish categories
    final playersByPosition = <String, List<db.Player>>{};
    for (final player in marketPlayers) {
      final normalizedPos = _normalizePosition(player.position);
      playersByPosition.putIfAbsent(normalizedPos, () => []).add(player);
    }

    for (final need in needs) {
      // O(1) position lookup instead of O(n) full-market scan
      final candidates = (playersByPosition[need.position] ?? []).where((p) {
        return p.rating >= need.targetRating && _calculatePrice(p) <= budget;
      }).toList();

      // Ordenar por rating y potencial
      candidates.sort((a, b) {
        final potentialA = a.potential ?? a.rating;
        final potentialB = b.potential ?? b.rating;
        final scoreA = a.rating + (potentialA - a.rating) * 0.5;
        final scoreB = b.rating + (potentialB - b.rating) * 0.5;
        return scoreB.compareTo(scoreA);
      });

      // Agregar mejor candidato para esta posición
      if (candidates.isNotEmpty) {
        final bestCandidate = candidates.first;
        final avgRatingInPosition = _getAverageRatingForPosition(
          userPlayers,
          need.position,
        );

        recommendations.add(
          ScoutRecommendation(
            player: bestCandidate,
            priority: need.priority,
            reason: need.reason,
            priceEstimate: _calculatePrice(bestCandidate),
            improvement: bestCandidate.rating - avgRatingInPosition,
          ),
        );
      }

      // Limitar a 5 recomendaciones totales
      if (recommendations.length >= 5) break;
    }

    // Si no hay suficientes recomendaciones por necesidad, agregar "joyas ocultas"
    if (recommendations.length < 3) {
      final hiddenGems = _findHiddenGems(marketPlayers, budget, userTeamId);
      recommendations.addAll(hiddenGems.take(3 - recommendations.length));
    }

    return recommendations;
  }

  /// Encuentra "joyas ocultas" - jugadores jóvenes con alto potencial
  List<ScoutRecommendation> _findHiddenGems(
    List<db.Player> marketPlayers,
    int budget,
    String userTeamId,
  ) {
    final gems = <ScoutRecommendation>[];

    // Buscar jugadores jóvenes con alto potencial
    final candidates = marketPlayers.where((p) {
      final potential = p.potential ?? p.rating;
      return p.age <= 23 &&
          potential >= 80 &&
          potential - p.rating >= 8 &&
          _calculatePrice(p) <= budget * 0.4; // Máximo 40% del presupuesto
    }).toList();

    // Ordenar por mejor relación potencial/precio
    candidates.sort((a, b) {
      final potentialA = a.potential ?? a.rating;
      final potentialB = b.potential ?? b.rating;
      final valueA = (potentialA - a.rating) / _calculatePrice(a);
      final valueB = (potentialB - b.rating) / _calculatePrice(b);
      return valueB.compareTo(valueA);
    });

    for (final player in candidates.take(3)) {
      final potential = player.potential ?? player.rating;
      gems.add(
        ScoutRecommendation(
          player: player,
          priority: PositionPriority.low,
          reason: '⭐ Joya Oculta - Alto potencial ($potential)',
          priceEstimate: _calculatePrice(player),
          improvement: (potential - player.rating).toDouble(),
        ),
      );
    }

    return gems;
  }

  /// Calcula el rating promedio de una posición
  double _getAverageRatingForPosition(
    List<db.Player> players,
    String position,
  ) {
    final playersInPosition = players
        .where((p) => _normalizePosition(p.position) == position)
        .toList();
    if (playersInPosition.isEmpty) return 65.0;

    final totalRating = playersInPosition.fold<int>(
      0,
      (sum, player) => sum + player.rating,
    );
    return totalRating / playersInPosition.length;
  }

  /// Normaliza posiciones abreviadas (GK, CB, ...) al formato español usado internamente
  String _normalizePosition(String position) {
    switch (position.toUpperCase()) {
      case 'GK':
      case 'PORTERO':
        return 'portero';
      case 'CB':
      case 'LB':
      case 'RB':
      case 'DEFENSA':
        return 'defensa';
      case 'CM':
      case 'CAM':
      case 'CDM':
      case 'DM':
      case 'LM':
      case 'RM':
      case 'MEDIO':
        return 'medio';
      case 'ST':
      case 'LW':
      case 'RW':
      case 'CF':
      case 'DELANTERO':
        return 'delantero';
      default:
        return position.toLowerCase();
    }
  }

  /// Calcula el precio estimado de un jugador
  int _calculatePrice(db.Player player) {
    // Convertir marketValue a millones
    return (player.marketValue / 1000000).round();
  }
}

// ── Modelos auxiliares ──────────────────────────────────────────────────────

class PositionNeed {
  final String position;
  final PositionPriority priority;
  final String reason;
  final int targetRating;

  PositionNeed({
    required this.position,
    required this.priority,
    required this.reason,
    required this.targetRating,
  });
}

enum PositionPriority { low, medium, high }

class ScoutRecommendation {
  final db.Player player;
  final PositionPriority priority;
  final String reason;
  final int priceEstimate;
  final double improvement;

  ScoutRecommendation({
    required this.player,
    required this.priority,
    required this.reason,
    required this.priceEstimate,
    required this.improvement,
  });
}

class _PositionStats {
  int count = 0;
  int totalRating = 0;
}
