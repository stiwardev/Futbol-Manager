import 'dart:developer' as developer;
import '../../data/repositories/objectives_repository.dart';
import '../../data/repositories/game_state_repository.dart';
import '../../data/repositories/league_repository.dart';
import '../../data/repositories/player_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/local/database.dart' as db;

/// Servicio para auto-tracking de objetivos
///
/// Se ejecuta automáticamente cuando avanza la jornada
/// y actualiza el progreso de todos los objetivos activos
class ObjectivesTracker {
  final ObjectivesRepository _objectivesRepo;
  final GameStateRepository _gameStateRepo;
  final LeagueRepository _leagueRepo;
  final PlayerRepository _playerRepo;
  final TransactionRepository _transactionRepo;

  ObjectivesTracker({
    required ObjectivesRepository objectivesRepo,
    required GameStateRepository gameStateRepo,
    required LeagueRepository leagueRepo,
    required PlayerRepository playerRepo,
    required TransactionRepository transactionRepo,
  }) : _objectivesRepo = objectivesRepo,
       _gameStateRepo = gameStateRepo,
       _leagueRepo = leagueRepo,
       _playerRepo = playerRepo,
       _transactionRepo = transactionRepo;

  /// Actualiza todos los objetivos activos
  Future<void> updateAllObjectives() async {
    try {
      developer.log('🎯 Actualizando objetivos...');

      final objectives = await _objectivesRepo.getActiveObjectives();
      if (objectives.isEmpty) {
        developer.log('   No hay objetivos activos');
        return;
      }

      developer.log('   ${objectives.length} objetivos activos para revisar');

      for (final objective in objectives) {
        try {
          await _updateObjective(objective);
        } catch (e) {
          developer.log(
            '   ❌ Error actualizando objetivo ${objective.title}',
            error: e,
          );
        }
      }

      developer.log('✅ Objetivos actualizados');
    } catch (e) {
      developer.log('❌ Error en updateAllObjectives', error: e);
      rethrow;
    }
  }

  /// Obtiene el deadline en jornadas según el tipo de objetivo
  int _getDeadlineGameweek(String objectiveType) {
    switch (objectiveType) {
      case 'league_position':
      case 'points':
      case 'cup_win':
        return 38;
      case 'youth_development':
      case 'player_development':
      case 'signing':
        return 30;
      case 'youth_minutes':
      case 'financial':
      default:
        return 38;
    }
  }

  /// Actualiza un objetivo específico basado en su tipo
  Future<void> _updateObjective(db.Objective objective) async {
    switch (objective.objectiveType) {
      case 'league_position':
        await _updateLeaguePositionObjective(objective);
        break;
      case 'points':
        await _updatePointsObjective(objective);
        break;
      case 'cup_win':
        await _updateCupWinObjective(objective);
        break;
      case 'financial':
        await _updateFinancialObjective(objective);
        break;
      case 'youth_development':
        await _updateYouthDevelopmentObjective(objective);
        break;
      case 'youth_minutes':
        await _updateYouthMinutesObjective(objective);
        break;
      case 'player_development':
        await _updatePlayerDevelopmentObjective(objective);
        break;
      case 'signing':
        await _updateSigningObjective(objective);
        break;
      default:
        developer.log(
          '   ⚠️  Tipo de objetivo desconocido: ${objective.objectiveType}',
        );
    }
  }

  /// Actualiza objetivos de posición en liga
  /// Ejemplo: "Terminar en top 4"
  Future<void> _updateLeaguePositionObjective(db.Objective objective) async {
    final gameState = await _gameStateRepo.getGameState();
    if (gameState == null) return;

    final leagueId = gameState.leagueId;
    final teamId = gameState.teamId;
    if (leagueId == null || teamId == null) return;

    // Obtener posición actual en la tabla
    final standings = await _leagueRepo.getLeagueTable(leagueId);
    final userTeamStanding = standings.firstWhere(
      (s) => s.teamId == teamId,
      orElse: () => throw Exception('Equipo no encontrado en standings'),
    );

    final currentPosition = userTeamStanding.position;
    final targetValue = objective.targetValue ?? 4;
    final currentGameweek = gameState.currentGameweek;
    final deadline = _getDeadlineGameweek(objective.objectiveType);

    // El objetivo es estar en una posición específica o mejor
    // targetValue = posición deseada (ej: 4 para top 4)
    // currentValue = posición actual invertida para que menor sea mejor
    // Si objetivo es top 4: progress = max(0, 100 - (currentPosition - targetValue) * 25)

    int progress;
    if (currentPosition <= targetValue) {
      // Si estamos en la posición objetivo o mejor, 100%
      progress = 100;
    } else {
      // Calcular progreso basado en qué tan cerca estamos
      final difference = currentPosition - targetValue;
      progress = (100 - (difference * 10)).clamp(0, 99).toInt();
    }

    // ✅ IMPORTANTE: Solo marcar como completado si:
    // 1. Se cumple la condición (currentPosition <= targetValue)
    // 2. Ya pasó el deadline (currentGameweek >= deadline)
    final isCompleted =
        (currentPosition <= targetValue) && (currentGameweek >= deadline);

    await _objectivesRepo.updateObjective(
      objective.id,
      currentValue: currentPosition,
      progressPct: progress.toDouble(),
      status: isCompleted ? 'completed' : 'in_progress',
    );
    developer.log(
      '   🏆 ${objective.title}: Posición $currentPosition ($progress%) - '
      'Jornada $currentGameweek/$deadline',
    );
  }

  /// Actualiza objetivos de puntos
  /// Ejemplo: "Conseguir 40 puntos"
  Future<void> _updatePointsObjective(db.Objective objective) async {
    final gameState = await _gameStateRepo.getGameState();
    if (gameState == null) return;

    final leagueId = gameState.leagueId;
    final teamId = gameState.teamId;
    if (leagueId == null || teamId == null) return;

    final standings = await _leagueRepo.getLeagueTable(leagueId);
    final userTeamStanding = standings.firstWhere(
      (s) => s.teamId == teamId,
      orElse: () => throw Exception('Equipo no encontrado en standings'),
    );

    final points = userTeamStanding.points;
    final targetValue = objective.targetValue ?? 40;
    final currentGameweek = gameState.currentGameweek;
    final deadline = _getDeadlineGameweek(objective.objectiveType);

    final isCompleted =
        (points >= targetValue) && (currentGameweek >= deadline);
    // DIV-GUARD: targetValue <= 0 (dato corrupto) producía NaN que clamp no
    // corrige y se persistía en progress_pct.
    final safeTargetPoints = targetValue > 0 ? targetValue : 1;
    final progressPct =
        (((points.toDouble() / safeTargetPoints) * 100).clamp(0, 100))
            as double;

    await _objectivesRepo.updateObjective(
      objective.id,
      currentValue: points,
      progressPct: progressPct,
      status: isCompleted ? 'completed' : 'in_progress',
    );
    developer.log(
      '   🎯 ${objective.title}: $points/$targetValue pts (${progressPct.toStringAsFixed(0)}%) - '
      'Jornada $currentGameweek/$deadline',
    );
  }

  /// Actualiza objetivos de ganar copa
  ///
  /// COPA-NOTE: el juego aún no simula copas (no hay fixtures de
  /// eliminatorias ni campeón registrado) y ningún generador crea objetivos
  /// 'cup_win' hoy. Si uno aparece en la BD (partida importada o seed
  /// antiguo) se mantiene explícitamente al 0% para que no quede con
  /// progreso residual ni se complete por error. Cuando exista el sistema
  /// de copas, este es el punto de enganche del tracker.
  Future<void> _updateCupWinObjective(db.Objective objective) async {
    await _objectivesRepo.updateObjective(
      objective.id,
      currentValue: 0,
      progressPct: 0.0,
      status: 'in_progress',
    );
    developer.log('   🏆 ${objective.title}: copas aún no simuladas (0%)');
  }

  /// Actualiza objetivos financieros
  /// Ejemplo: "Alcanzar balance de £50M"
  Future<void> _updateFinancialObjective(db.Objective objective) async {
    final gameState = await _gameStateRepo.getGameState();
    if (gameState == null) return;

    final targetValue = objective.targetValue ?? 1;
    final currentGameweek = gameState.currentGameweek;
    final deadline = _getDeadlineGameweek(objective.objectiveType);

    // Muchos objetivos financieros se modelan como "booleanos" (target=1),
    // tipo "Balance positivo" / "Control de gastos".
    // OBJ-FIX: antes usaban getBalance() (balance acumulado total, casi siempre
    // positivo → se completaban solos y regalaban la recompensa). Ahora usan el
    // balance neto de transferencias, acorde a su descripción.
    if (targetValue <= 1) {
      final balance = await _transactionRepo.getNetTransferBalance();
      final ok = balance >= 0;
      // ✅ Solo completar si se cumple Y ya pasó el deadline
      final isCompleted = ok && (currentGameweek >= deadline);
      await _objectivesRepo.updateObjective(
        objective.id,
        currentValue: ok ? 1 : 0,
        progressPct: ok ? 100.0 : 0.0,
        status: isCompleted ? 'completed' : 'in_progress',
      );
      developer.log(
        '   💰 ${objective.title}: balance transferencias ${balance.toStringAsFixed(2)} (${ok ? 100 : 0}%) - '
        'Jornada $currentGameweek/$deadline',
      );
      return;
    }

    // Si targetValue > 1, usamos la métrica real de balance.
    final balance = await _transactionRepo.getBalance();
    // DIV-GUARD: ver nota en progreso de puntos.
    final safeTargetBalance = targetValue > 0 ? targetValue : 1;
    final progressPct =
        (((balance.toDouble() / safeTargetBalance) * 100).clamp(0, 100))
            as double;
    final isCompleted =
        (balance >= targetValue) && (currentGameweek >= deadline);

    await _objectivesRepo.updateObjective(
      objective.id,
      currentValue: balance.round(),
      progressPct: progressPct,
      status: isCompleted ? 'completed' : 'in_progress',
    );
    developer.log(
      '   💰 ${objective.title}: balance ${balance.toStringAsFixed(2)} / ${objective.targetValue} '
      '(${progressPct.toStringAsFixed(0)}%) - Jornada $currentGameweek/$deadline',
    );
  }

  /// Actualiza objetivos de desarrollo juvenil
  /// Ejemplo: "Promover 3 canteranos"
  /// OBJ-FIX: antes contaba CUALQUIER jugador sub-21 con rating >= 75 de la
  /// plantilla (incluidos los comprados en el mercado), con lo que el objetivo
  /// podía completarse sin promover a nadie. Ahora cuenta promociones reales
  /// registradas por YouthAcademyManager.promoteToFirstTeam esta temporada.
  Future<void> _updateYouthDevelopmentObjective(db.Objective objective) async {
    final gameState = await _gameStateRepo.getGameState();
    if (gameState == null) return;

    final teamId = gameState.teamId;
    final season = gameState.currentSeason;
    if (teamId == null || season == null || season.isEmpty) return;

    final currentGameweek = gameState.currentGameweek;
    final deadline = _getDeadlineGameweek(objective.objectiveType);

    final promoted = await _playerRepo.countYouthPromotions(season: season);

    final targetValue = objective.targetValue ?? 3;
    final isCompleted =
        (promoted >= targetValue) && (currentGameweek >= deadline);
    final progressPct =
        (((promoted.toDouble() / targetValue) * 100).clamp(0, 100)) as double;

    await _objectivesRepo.updateObjective(
      objective.id,
      currentValue: promoted,
      progressPct: progressPct,
      status: isCompleted ? 'completed' : 'in_progress',
    );
    developer.log(
      '   🌟 ${objective.title}: $promoted / $targetValue promociones - '
      'Jornada $currentGameweek/$deadline',
    );
  }

  /// Actualiza objetivos de minutos a canteranos
  /// Ejemplo: "1200 minutos a canteranos"
  /// OBJ-FIX: antes usaba `appearances` que es un acumulado de CARRERA (nunca
  /// se resetea), con lo que el objetivo se completaba solo en carreras
  /// avanzadas. Ahora mide apariciones de LA TEMPORADA vía baseline
  /// (appearances al inicio de temporada, tabla season_player_ratings) y
  /// aproxima minutes = apariciones_temporada × 90.
  Future<void> _updateYouthMinutesObjective(db.Objective objective) async {
    final gameState = await _gameStateRepo.getGameState();
    if (gameState == null) return;

    final teamId = gameState.teamId;
    final season = gameState.currentSeason;
    if (teamId == null || season == null || season.isEmpty) return;

    final players = await _playerRepo.getPlayersByTeam(teamId);
    final currentGameweek = gameState.currentGameweek;
    final deadline = _getDeadlineGameweek(objective.objectiveType);

    await _playerRepo.ensureSeasonRatingBaselines(
      season: season,
      teamId: teamId,
    );
    final baselines = await _playerRepo.getSeasonAppearanceBaselines(
      season: season,
      playerIds: players.map((p) => p.id),
    );

    final youthMinutes = players
        .where((p) => p.age <= 21)
        .fold<int>(0, (sum, p) {
          final base = baselines[p.id] ?? 0;
          final seasonAppearances = (p.appearances - base).clamp(0, p.appearances);
          return sum + seasonAppearances * 90;
        });

    final targetValue = objective.targetValue ?? 1200;
    final isCompleted =
        (youthMinutes >= targetValue) && (currentGameweek >= deadline);
    final progressPct =
        (((youthMinutes.toDouble() / targetValue) * 100).clamp(0, 100))
            as double;

    await _objectivesRepo.updateObjective(
      objective.id,
      currentValue: youthMinutes,
      progressPct: progressPct,
      status: isCompleted ? 'completed' : 'in_progress',
    );
    developer.log(
      '   ⏱️ ${objective.title}: $youthMinutes / $targetValue min (aprox) - '
      'Jornada $currentGameweek/$deadline',
    );
  }

  /// Actualiza objetivos de desarrollo de jugadores
  /// Ejemplo: "Mejorar X jugadores +5 OVR"
  /// Se basa en un snapshot de rating por temporada persistido.
  Future<void> _updatePlayerDevelopmentObjective(db.Objective objective) async {
    final gameState = await _gameStateRepo.getGameState();
    if (gameState == null) return;

    final teamId = gameState.teamId;
    final season = gameState.currentSeason;
    final currentGameweek = gameState.currentGameweek;
    final deadline = _getDeadlineGameweek(objective.objectiveType);

    if (teamId == null || season == null || season.isEmpty) return;

    await _playerRepo.ensureSeasonRatingBaselines(
      season: season,
      teamId: teamId,
    );

    final players = await _playerRepo.getPlayersByTeam(teamId);
    if (players.isEmpty) return;

    final baselines = await _playerRepo.getSeasonRatingBaselines(
      season: season,
      playerIds: players.map((p) => p.id),
    );

    final improved = players.where((p) {
      final base = baselines[p.id];
      if (base == null) return false;
      return (p.rating - base) >= 5;
    }).length;

    final targetValue = objective.targetValue ?? 3;
    final isCompleted =
        (improved >= targetValue) && (currentGameweek >= deadline);
    final progressPct =
        (((improved.toDouble() / targetValue) * 100).clamp(0, 100)) as double;

    await _objectivesRepo.updateObjective(
      objective.id,
      currentValue: improved,
      progressPct: progressPct,
      status: isCompleted ? 'completed' : 'in_progress',
    );
    developer.log(
      '   📊 ${objective.title}: $improved / $targetValue jugadores (+5 OVR) - '
      'Jornada $currentGameweek/$deadline',
    );
  }

  /// Actualiza objetivos de contrataciones
  /// Ejemplo: "Contratar un jugador con rating >85"
  Future<void> _updateSigningObjective(db.Objective objective) async {
    final gameState = await _gameStateRepo.getGameState();
    if (gameState == null) return;

    final teamId = gameState.teamId;
    final currentGameweek = gameState.currentGameweek;
    final deadline = _getDeadlineGameweek(objective.objectiveType);

    if (teamId == null) return;

    final players = await _playerRepo.getPlayersByTeam(teamId);

    // OBJ-FIX: contar solo fichajes de la temporada en curso. Los fichajes se
    // crean con yearsAtClub = 0 y el rollover de fin de temporada les suma +1,
    // así que yearsAtClub == 0 ≡ firmado desde el último rollover. Antes se
    // contaba cualquier jugador rating >= 85 ya presente en la plantilla
    // (incluidos los heredados del seed inicial), completando el objetivo sin
    // fichajar a nadie.
    final topPlayers = players
        .where((p) => p.rating >= 85 && p.yearsAtClub == 0)
        .length;
    final targetValue = objective.targetValue ?? 1;
    final isCompleted =
        (topPlayers >= targetValue) && (currentGameweek >= deadline);
    // DIV-GUARD: ver nota en progreso de puntos.
    final safeTargetSignings = targetValue > 0 ? targetValue : 1;
    final progressPct =
        (((topPlayers.toDouble() / safeTargetSignings) * 100).clamp(0, 100))
            as double;

    await _objectivesRepo.updateObjective(
      objective.id,
      currentValue: topPlayers,
      progressPct: progressPct,
      status: isCompleted ? 'completed' : 'in_progress',
    );
    developer.log(
      '   ⭐ ${objective.title}: $topPlayers / $targetValue jugadores - '
      'Jornada $currentGameweek/$deadline',
    );
  }
}
