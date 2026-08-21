import 'dart:math';
import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import 'package:drift/drift.dart' as drift;

/// Servicio para actualizar presupuestos de equipos existentes
///
/// Este servicio calcula presupuestos realistas basándose en:
/// - Rating del equipo
/// - Nivel de la liga (Primera/Segunda división)
/// - País (ligas más importantes tienen más presupuesto)
class BudgetMigrationService {
  final DataManager _dataManager;
  final Random _random = Random();

  BudgetMigrationService(this._dataManager);

  /// Actualiza los presupuestos de todos los equipos
  Future<void> updateAllTeamBudgets() async {
    debugPrint('🔄 Iniciando actualización de presupuestos...');

    final teams = await _dataManager.database
        .select(_dataManager.database.teams)
        .get();

    int updatedCount = 0;

    for (final team in teams) {
      final newBudget = _calculateBudgetForTeam(
        rating: team.overallRating ?? 70,
        country: team.country ?? 'unknown',
        leagueId: team.leagueId ?? '',
      );

      // Solo actualizar si el presupuesto es diferente
      if (team.budgetMillions != newBudget) {
        await (_dataManager.database.update(_dataManager.database.teams)
              ..where((t) => t.id.equals(team.id)))
            .write(db.TeamsCompanion(budgetMillions: drift.Value(newBudget)));
        updatedCount++;
        debugPrint('  ✓ ${team.name}: ${team.budgetMillions}M → ${newBudget}M');
      }
    }

    debugPrint(
      '✅ Actualización completada: $updatedCount equipos actualizados',
    );
  }

  /// Calcula el presupuesto de un equipo basado en varios factores
  int _calculateBudgetForTeam({
    required int rating,
    required String country,
    required String leagueId,
  }) {
    // Factor base según rating (50-95)
    // Rating 95: ~300M, Rating 85: ~200M, Rating 75: ~100M, Rating 65: ~50M, Rating 55: ~20M
    double baseBudget = _ratingToBudget(rating);

    // Multiplicador según la liga
    double leagueMultiplier = _getLeagueMultiplier(country, leagueId);

    // Calcular presupuesto final
    int finalBudget = (baseBudget * leagueMultiplier).round();

    // Añadir variación aleatoria ±10% para realismo
    final variation = 0.9 + (_random.nextDouble() * 0.2); // 0.9 a 1.1
    finalBudget = (finalBudget * variation).round();

    // Asegurar mínimos y máximos razonables
    return finalBudget.clamp(10, 500);
  }

  /// Convierte rating a presupuesto base (en millones)
  double _ratingToBudget(int rating) {
    // Fórmula exponencial para reflejar diferencias reales
    // Rating 95+ = 280-350M (élite mundial)
    // Rating 85-94 = 150-280M (top europeo)
    // Rating 75-84 = 60-150M (equipos competitivos)
    // Rating 65-74 = 25-60M (equipos medios)
    // Rating 55-64 = 10-25M (equipos modestos)

    if (rating >= 90) {
      return 250 + (rating - 90) * 10.0; // 250-300M
    } else if (rating >= 85) {
      return 150 + (rating - 85) * 20.0; // 150-250M
    } else if (rating >= 80) {
      return 90 + (rating - 80) * 12.0; // 90-150M
    } else if (rating >= 75) {
      return 50 + (rating - 75) * 8.0; // 50-90M
    } else if (rating >= 70) {
      return 30 + (rating - 70) * 4.0; // 30-50M
    } else if (rating >= 65) {
      return 20 + (rating - 65) * 2.0; // 20-30M
    } else if (rating >= 60) {
      return 12 + (rating - 60) * 1.6; // 12-20M
    } else {
      return 10.0; // Mínimo
    }
  }

  /// Obtiene el multiplicador de presupuesto según la liga
  double _getLeagueMultiplier(String country, String leagueId) {
    final countryLower = country.toLowerCase();
    final isFirstDivision =
        leagueId.contains('primera') ||
        leagueId.contains('_1') ||
        !leagueId.contains('segunda') && !leagueId.contains('_2');

    // Las 5 grandes ligas europeas tienen más dinero
    if (countryLower == 'england') {
      return isFirstDivision ? 1.2 : 0.4; // Premier League es la más rica
    } else if (countryLower == 'spain' || countryLower == 'españa') {
      return isFirstDivision ? 1.1 : 0.35;
    } else if (countryLower == 'germany' || countryLower == 'alemania') {
      return isFirstDivision ? 1.05 : 0.35;
    } else if (countryLower == 'italy' || countryLower == 'italia') {
      return isFirstDivision ? 1.0 : 0.35;
    } else if (countryLower == 'france' || countryLower == 'francia') {
      return isFirstDivision ? 0.95 : 0.3;
    } else {
      // Otras ligas
      return isFirstDivision ? 0.7 : 0.25;
    }
  }

  /// Imprime un resumen de los presupuestos actuales
  Future<void> printBudgetSummary() async {
    debugPrint('\n📊 RESUMEN DE PRESUPUESTOS POR LIGA\n');

    final teams = await _dataManager.database
        .select(_dataManager.database.teams)
        .get();

    // Agrupar por liga
    final Map<String, List<dynamic>> teamsByLeague = {};

    for (final team in teams) {
      final leagueId = team.leagueId ?? 'Sin liga';
      if (!teamsByLeague.containsKey(leagueId)) {
        teamsByLeague[leagueId] = [];
      }
      teamsByLeague[leagueId]!.add({
        'name': team.name,
        'budget': team.budgetMillions,
        'rating': team.overallRating ?? 0,
      });
    }

    // Imprimir por liga
    for (final entry in teamsByLeague.entries) {
      debugPrint('═══ ${entry.key} ═══');

      // Ordenar por presupuesto descendente
      entry.value.sort(
        (a, b) => (b['budget'] as int).compareTo(a['budget'] as int),
      );

      for (final team in entry.value) {
        debugPrint(
          '  ${team['name']}: ${team['budget']}M (Rating: ${team['rating']})',
        );
      }

      // Stats de la liga
      final budgets = entry.value.map((t) => t['budget'] as int).toList();
      if (budgets.isNotEmpty) {
        final avg = budgets.reduce((a, b) => a + b) / budgets.length;
        final max = budgets.reduce((a, b) => a > b ? a : b);
        final min = budgets.reduce((a, b) => a < b ? a : b);

        debugPrint(
          '  📈 Promedio: ${avg.round()}M | Máx: ${max}M | Mín: ${min}M\n',
        );
      }
    }
  }
}
