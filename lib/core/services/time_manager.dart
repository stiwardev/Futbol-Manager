import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;

import '../ai/team_ai_manager.dart';
import '../ai/ai_manager.dart';
import '../../data/repositories/game_state_repository.dart';
import '../../data/repositories/match_repository.dart';
import '../../data/repositories/league_repository.dart';
import '../../data/repositories/team_repository.dart';
import '../../data/repositories/player_repository.dart';
import '../../data/repositories/tactics_repository.dart';
import '../../data/repositories/training_week_repository.dart';
import '../engine/match_engine.dart';
import '../engine/models/match_result.dart';
import '../engine/models/team_with_players.dart';
import '../../data/local/database.dart' as db;
import '../engine/player_development_engine.dart';
import '../engine/financial_engine.dart';
import '../team/team_morale_service.dart';
import 'objectives_tracker.dart';
import 'transfer_response_service.dart';
import 'youth_academy_manager.dart';
import 'ai_transfer_service.dart';
import 'news_generator_service.dart';
import 'gameweek_cache.dart';
import '../utils/transfer_windows.dart';
import '../../models/team_model.dart';
import '../../data/data_manager.dart';

/// Gestor de progresión temporal del juego
///
/// Responsable de:
/// - Avanzar jornadas/semanas
/// - Simular partidos CPU vs CPU
/// - Actualizar tabla de liga
/// - Procesar eventos semanales
/// - Gestionar decisiones de IA para equipos CPU
class TimeManager {
  final db.AppDatabase _database;
  final GameStateRepository _gameStateRepo;
  final MatchRepository _matchRepo;
  final LeagueRepository _leagueRepo;
  final TeamRepository _teamRepo;
  final PlayerRepository _playerRepo;
  final TacticsRepository _tacticsRepo;
  final TrainingWeekRepository _trainingRepo;
  final TeamAIManager _teamAIManager;
  final PlayerDevelopmentEngine _developmentEngine;
  final FinancialEngine _financialEngine;
  final ObjectivesTracker _objectivesTracker;
  final TransferResponseService _transferResponseService;
  final YouthAcademyManager _youthAcademyManager;
  final AITransferService _aiTransferService;
  final NewsGeneratorService _newsGenerator;
  final TeamMoraleService _moraleService;

  // Track last gameweek processed by AI to prevent duplicate runs.
  // FIX-AUDIT: static — live_match_screen crea una instancia nueva de
  // TimeManager en cada "Continuar", así que como campo de instancia este
  // guard siempre estaba a null y nunca deduplicaba nada.
  //
  // AI-DEDUPE-RESET-FIX: la clave incluye la TEMPORADA. Antes era solo el
  // número de jornada y sobrevivía a "Empezar nueva partida": una carrera
  // nueva que alcanzaba la misma transición de jornada que dejó marcada la
  // carrera anterior se saltaba TODO el procesamiento IA de esa jornada
  // (tácticas, rotación y fichajes) en silencio.
  //
  // AI-CAREER-FIX: incluir la temporada NO basta porque TODAS las carreras
  // nuevas nacen con '2024/2025' hardcodeado → la clave de la carrera
  // anterior coincide exactamente con la de la nueva. El estado se limpia
  // vía [resetAiDedupeState] al iniciar/reiniciar partida (main.dart).
  static String? _lastAIProcessedKey;

  /// AI-CAREER-FIX: limpia el dedupe de IA entre carreras/reinicio. Debe
  /// llamarse al borrar la BD ("Empezar nueva partida") y al reiniciar la app
  /// vía ErrorApp (main() re-ejecutado en el mismo isolate conserva estáticos).
  static void resetAiDedupeState() {
    _lastAIProcessedKey = null;
  }

  // Cache para la jornada actual (se limpia después de cada jornada)
  GameweekCache? _currentGameweekCache;

  TimeManager({
    required db.AppDatabase database,
    required GameStateRepository gameStateRepo,
    required MatchRepository matchRepo,
    required LeagueRepository leagueRepo,
    required TeamRepository teamRepo,
    required PlayerRepository playerRepo,
    required TacticsRepository tacticsRepo,
    required TrainingWeekRepository trainingRepo,
    required TeamAIManager teamAIManager,
    required PlayerDevelopmentEngine developmentEngine,
    required FinancialEngine financialEngine,
    required ObjectivesTracker objectivesTracker,
    required TransferResponseService transferResponseService,
    required YouthAcademyManager youthAcademyManager,
    required AITransferService aiTransferService,
    required NewsGeneratorService newsGenerator,
    required TeamMoraleService moraleService,
   }) : _database = database,
       _gameStateRepo = gameStateRepo,
       _matchRepo = matchRepo,
       _leagueRepo = leagueRepo,
       _teamRepo = teamRepo,
       _playerRepo = playerRepo,
       _tacticsRepo = tacticsRepo,
       _trainingRepo = trainingRepo,
       _teamAIManager = teamAIManager,
       _developmentEngine = developmentEngine,
       _financialEngine = financialEngine,
       _objectivesTracker = objectivesTracker,
       _transferResponseService = transferResponseService,
       _youthAcademyManager = youthAcademyManager,
       _aiTransferService = aiTransferService,
       _newsGenerator = newsGenerator,
       _moraleService = moraleService;

  /// TIME-FACTORY: construcción estándar con TODAS las dependencias reales a
  /// partir del DataManager. Centraliza el cableado que antes estaba
  /// duplicado (y divergía) en cada pantalla que dispara el avance de
  /// jornada (live_match_screen) o que necesita recuperarlo tras un crash
  /// (fm_main_nav, TEM-09-RECOVERY).
  factory TimeManager.fromDataManager(DataManager dataManager) {
    final newsGenerator = NewsGeneratorService(dataManager: dataManager);
    final aiManager = AIManager(dataManager);
    final teamAIManager = TeamAIManager(
      dataManager: dataManager,
      aiManager: aiManager,
      newsGenerator: newsGenerator,
    );

    return TimeManager(
      database: dataManager.database,
      gameStateRepo: dataManager.gameStateRepository,
      matchRepo: dataManager.matchRepository,
      leagueRepo: dataManager.leagueRepository,
      teamRepo: dataManager.teamRepository,
      playerRepo: dataManager.playerRepository,
      tacticsRepo: dataManager.tacticsRepository,
      trainingRepo: dataManager.trainingWeekRepository,
      teamAIManager: teamAIManager,
      developmentEngine: PlayerDevelopmentEngine.legacy(dataManager),
      financialEngine: FinancialEngine.legacy(dataManager),
      objectivesTracker: ObjectivesTracker(
        objectivesRepo: dataManager.objectivesRepository,
        gameStateRepo: dataManager.gameStateRepository,
        leagueRepo: dataManager.leagueRepository,
        playerRepo: dataManager.playerRepository,
        transactionRepo: dataManager.transactionRepository,
      ),
      transferResponseService: TransferResponseService(
        transferRepo: dataManager.transferOfferRepository,
        messagesRepo: dataManager.messagesRepository,
        playerRepo: dataManager.playerRepository,
        gameStateRepo: dataManager.gameStateRepository,
        teamRepo: dataManager.teamRepository,
        transactionRepo: dataManager.transactionRepository,
        playerLoanRepo: dataManager.playerLoanRepository,
        // FIN-10-FIX: crear contrato al fichar.
        contractRepo: dataManager.contractRepository,
      ),
      youthAcademyManager: YouthAcademyManager(
        prospectsRepo: dataManager.youthProspectsRepository,
        playerRepo: dataManager.playerRepository,
        facilitiesRepo: dataManager.facilitiesRepository,
        gameStateRepo: dataManager.gameStateRepository,
      ),
      aiTransferService: AITransferService.legacy(
        dataManager: dataManager,
        newsGenerator: newsGenerator,
      ),
      moraleService: TeamMoraleService(dataManager: dataManager),
      newsGenerator: newsGenerator,
    );
  }

  /// Avanza a la siguiente jornada
  ///
  /// OPTIMIZATION: Uses GameweekCache to reduce 95+ queries to ~5 queries:
  /// - Before: 38× getTeamWithPlayers + 38× getTacticByTeamId + 38× getTeam = 114 queries
  /// - After: 1× preloadLeagueData + match simulations + cache reuse = ~5 queries
  /// - Speedup: ~20-30x faster for match simulation phase
  ///
  /// CRITICAL FIX P0.2: ALL mutations wrapped in database transaction
  /// - If any step fails, entire gameweek advance is rolled back
  /// - Prevents inconsistent league standings or partial updates
  /// - Match simulations are OUTSIDE transaction (non-DB operations)
  /// - Result application, financials, objectives are IN transaction
  ///
  /// Flow:
  /// 1. Validaciones (sin transacción)
  /// 2. Preload team+players+tactics data (CACHED)
  /// 3. Simula partidos CPU (sin transacción - computationally intensive)
  /// 4. TRANSACTION START: Aplica resultados, actualiza liga, procesa eventos
  /// 5. Procesa AI (fuera de transacción - puede fallar sin corromper)
  ///
  /// Retorna el número de partidos simulados
  /// R4-FIX: guard estático anti doble-avance. Antes, dos toques rápidos en
  /// "Continuar" creaban dos TimeManager (instancia por llamada en
  /// live_match_screen) y lanzaban dos advanceGameweek concurrentes: la
  /// jornada avanzaba 2 veces (la N+1 se saltaba con el partido del usuario
  /// huérfano) y los partidos CPU se simulaban/insertaban 2 veces.
  static bool _isAdvancing = false;

  Future<int> advanceGameweek({Function(String)? onProgress}) async {
    if (_isAdvancing) {
      debugPrint('⏸️ advanceGameweek ya en curso, ignorando llamada duplicada');
      return 0;
    }
    _isAdvancing = true;
    try {
      // ═══ PHASE 1: VALIDATIONS (NO TRANSACTION) ═══════════════════════════════════

      final gameState = await _gameStateRepo.getGameState();
      if (gameState == null) {
        throw Exception('No hay GameState inicializado');
      }

      final hasPlayed = await hasUserPlayedThisGameweek();
      if (!hasPlayed) {
        throw Exception(
          'No puedes avanzar jornada sin haber jugado tu partido primero',
        );
      }

      final currentGameweek = gameState.currentGameweek;
      final userTeamId = gameState.teamId;
      final leagueId = gameState.leagueId;

      if (userTeamId == null || leagueId == null) {
        throw Exception('TeamID o LeagueID no están definidos');
      }

      onProgress?.call('Cargando jornada $currentGameweek...');
      debugPrint('⏩ Avanzando jornada $currentGameweek');

      // ═══ PHASE 2: LOAD DATA & PREPARE SIMULATIONS (NO TRANSACTION) ════════════════

      final matches = await _matchRepo.getMatchesByGameweek(
        leagueId,
        currentGameweek,
      );

      if (matches.isEmpty) {
        onProgress?.call('No hay partidos en jornada $currentGameweek');
        return 0;
      }

      debugPrint('📋 ${matches.length} partidos en jornada $currentGameweek');

      onProgress?.call('Preload de datos...');
      _currentGameweekCache = GameweekCache(
        teamRepo: _teamRepo,
        playerRepo: _playerRepo,
        tacticsRepo: _tacticsRepo,
      );

      try {
        await _currentGameweekCache!.preloadLeagueData(leagueId);
        if (kDebugMode) {
          final stats = _currentGameweekCache!.getStats();
          debugPrint('✅ Cache stats: $stats');
        }
      } catch (e) {
        debugPrint(
          '⚠️ Cache preload failed, falling back to individual queries: $e',
        );
        _currentGameweekCache = null;
      }

      // ═══ PHASE 3: SIMULATE CPU MATCHES (NO TRANSACTION - EXPENSIVE) ═══════════════

      final cpuMatches = matches.where((match) {
        return match.homeTeamId != userTeamId && match.awayTeamId != userTeamId;
      }).toList();

      debugPrint('🤖 ${cpuMatches.length} partidos CPU vs CPU para simular');

      final results = <MatchResult>[];
      int simulatedCount = 0;

      for (final match in cpuMatches) {
        if (match.status == 'finished') {
          continue;
        }

        onProgress?.call(
          'Simulando: ${match.homeTeamName} vs ${match.awayTeamName}',
        );

        try {
          final result = await _simulateCPUMatch(match);
          results.add(result);
          simulatedCount++;

          debugPrint(
            '   ✅ ${match.homeTeamName} ${result.homeScore}-${result.awayScore} ${match.awayTeamName}',
          );

          // Generate news outside transaction (non-critical)
          db.Team? homeTeam;
          db.Team? awayTeam;

          if (_currentGameweekCache != null) {
            homeTeam = _currentGameweekCache!.getDbTeam(match.homeTeamId);
            awayTeam = _currentGameweekCache!.getDbTeam(match.awayTeamId);
          }

          homeTeam ??= await _teamRepo.getTeam(match.homeTeamId);
          awayTeam ??= await _teamRepo.getTeam(match.awayTeamId);

          if (homeTeam != null && awayTeam != null) {
            await _newsGenerator.generateMatchResultNews(
              match: match,
              homeTeam: homeTeam,
              awayTeam: awayTeam,
            );
          }
        } catch (e) {
          debugPrint(
            '   ❌ ERROR simulando ${match.homeTeamName} vs ${match.awayTeamName}: $e',
          );
          // Continue - don't abort entire gameweek for one match failure
        }
      }

      // ═══ PHASE 4: DATABASE TRANSACTION (CRITICAL UPDATES) ═════════════════════════
      // CRITICAL FIX P0.2: Everything inside transaction rolls back if any step fails

      onProgress?.call('Aplicando resultados...');

      final gameweekResult = await _database.transaction(() async {
        try {
          // 4.1. Apply match results to standings
          // TEM-03-FIX: además de los resultados de ESTA ejecución, aplicar
          // los partidos de la jornada ya 'finished' pero con
          // standingsApplied=false (si la transacción anterior falló, los CPU
          // se guardaron FUERA de la transacción y al reintentar `results`
          // viene vacío → la tabla perdía la jornada entera).
          final resultsToApply = <MatchResult>[];
          for (final r in results) {
            final m = await _matchRepo.getMatch(r.matchId);
            if (m == null || m.standingsApplied) continue;
            resultsToApply.add(r);
          }

          final pendingMatches = await _matchRepo.getMatchesByGameweek(
            leagueId,
            currentGameweek,
          );
          for (final m in pendingMatches) {
            if (m.status != 'finished' ||
                m.standingsApplied ||
                m.homeScore == null) {
              continue;
            }
            if (resultsToApply.any((r) => r.matchId == m.id)) continue;
            // updateLeagueTable solo usa homeTeamId/awayTeamId/homeScore/
            // awayScore; el resto son placeholders.
            resultsToApply.add(
              MatchResult(
                matchId: m.id,
                homeTeamId: m.homeTeamId,
                awayTeamId: m.awayTeamId,
                homeTeamName: m.homeTeamName,
                awayTeamName: m.awayTeamName,
                homeScore: m.homeScore!,
                awayScore: m.awayScore!,
                homePossession: 50,
                awayPossession: 50,
                homeShots: 0,
                awayShots: 0,
                homeShotsOnTarget: 0,
                awayShotsOnTarget: 0,
                homePasses: 0,
                awayPasses: 0,
                homeCorners: 0,
                awayCorners: 0,
                homeFouls: 0,
                awayFouls: 0,
                homeYellowCards: 0,
                awayYellowCards: 0,
                homeRedCards: 0,
                awayRedCards: 0,
                events: const [],
                winner: 'draw',
              ),
            );
          }

          if (resultsToApply.isNotEmpty) {
            await _leagueRepo.updateLeagueTable(
              leagueId: leagueId,
              results: resultsToApply,
            );

            for (final r in resultsToApply) {
              await _matchRepo.markStandingsApplied(r.matchId);
            }
            debugPrint('📊 Tabla de liga actualizada');
          }

          // 4.2. Sync user team stats to GameState
          await _syncUserLeagueStatsToGameState(leagueId, userTeamId);

          // 4.3. Advance gameweek counter
          await _gameStateRepo.advanceGameweek();
          debugPrint(
            '✅ Jornada avanzada: $currentGameweek → ${currentGameweek + 1}',
          );

          // 4.4. Process weekly financial updates
          onProgress?.call('Actualizando finanzas...');
          await _financialEngine.processWeeklyFinances(userTeamId);

          // CPU-FINANCES-FIX: los equipos CPU ahora SÍ tienen economía
          // semanal. Antes NUNCA pagaban nóminas ni cobraban ingresos: sus
          // presupuestos solo subían con ventas (con mínimo €1M garantizado)
          // → poder de compra creciente sin techo frente al usuario y cero
          // consecuencias por plantillas carísimas.
          //
          // Modelo simple en UNA sentencia (rendimiento): ingreso semanal
          // proporcional a la reputación (rep×0.02M ≈ taquilla/TV/patrocinio
          // agregado) menos la nómina real de su plantilla activa. El suelo 0
          // evita presupuestos negativos; equipos mal gestionados simplemente
          // dejan de poder fichar.
          try {
            await _database.customStatement(
              'UPDATE teams SET '
              'budget_millions = CAST(MAX(0.0, '
              '  budget_millions + (reputation * 0.02) - '
              '  (COALESCE((SELECT SUM(salary) FROM players '
              '             WHERE players.team_id = teams.id '
              '             AND players.is_active = 1), 0) / 1000000.0)'
              ') AS INTEGER), '
              'version = version + 1 '
              "WHERE is_active = 1 AND id != 'free_agent' AND id != ?",
              [userTeamId],
            );
          } catch (e) {
            // No bloquear la jornada por esto.
            debugPrint('⚠️ CPU weekly finances failed: $e');
          }

          // 4.5. Process transfer responses
          onProgress?.call('Procesando ofertas de transferencia...');
          await _transferResponseService.processOffersAfterMatch();

          // 4.6. Update objectives
          onProgress?.call('Revisando objetivos...');
          await _objectivesTracker.updateAllObjectives();

          // 4.7. Update board approval dynamically based on sport & finance performance
          onProgress?.call('Evaluando aprobación de la directiva...');
          await _updateBoardApproval(userTeamId, leagueId);

          return true; // Transaction succeeded
        } catch (e) {
          // If any of above fail, transaction automatically rolls back
          debugPrint(
            '❌ CRITICAL: Transaction failed, gameweek advance rolled back: $e',
          );
          rethrow; // Re-throw to exit transaction with rollback
        }
      });

      if (!gameweekResult) {
        throw Exception('Gameweek transaction failed');
      }

      // ═══ PHASE 5: NON-CRITICAL UPDATES (OUTSIDE TRANSACTION) ═════════════════════
      // These can fail without breaking the gameweek

      try {
        // Player development
        onProgress?.call('Jugadores desarrollándose...');
        final season = gameState.currentSeason;
        if (season != null && season.isNotEmpty) {
          await _playerRepo.ensureSeasonRatingBaselines(
            season: season,
            teamId: userTeamId,
          );
        }

        await _developmentEngine.processWeeklyDevelopment();
        await _developmentEngine.processInjuriesAndRecovery();
        // ENG-05-FIX: el declive físico por edad (30+) era código muerto
        // (ningún llamador) → los veteranos nunca perdían speed/technique/
        // physical. Se aplica semanalmente.
        await _developmentEngine.processAgingDecline();

        // ENG-04-FIX: la moral nunca decaía (saturación en 0/100 tras
        // rachas); el decaimiento semanal hacia 70 la normaliza. Además
        // _calculateMoraleBonus ahora lee players.morale, así que la moral
        // real influye en el desarrollo.
        try {
          await _moraleService.applyMoraleDecay();
        } catch (e) {
          debugPrint('⚠️ Morale decay failed (non-critical): $e');
        }

        // Training application
        final training = await _trainingRepo.getTrainingWeek(
          userTeamId,
          currentGameweek,
        );
        if (training != null && !training.applied) {
          onProgress?.call('Aplicando entrenamiento...');
          final focus = training.trainingFocus ?? 'balanced';
          await _developmentEngine.processTrainingWeek(userTeamId, focus);
          await _trainingRepo.markTrainingApplied(userTeamId, currentGameweek);
          debugPrint('✅ Entrenamiento aplicado');
        }

        // Youth development
        onProgress?.call('Desarrollando prospectos de cantera...');
        // FIX-CANTERA-AÑOS: pasar la jornada para que yearsInAcademy sume
        // una vez por temporada, no por jornada.
        await _youthAcademyManager.developProspects(
          userTeamId,
          currentGameweek: currentGameweek,
        );
      } catch (e) {
        // Log but don't fail gameweek
        debugPrint('⚠️  Warning: Non-critical updates failed: $e');
      }

      // ═══ PHASE 6: AI PROCESSING (OUTSIDE TRANSACTION) ═══════════════════════════
      // AI can fail without affecting gameweek integrity

      try {
        final newGameweek = currentGameweek + 1;
        onProgress?.call('Equipos CPU tomando decisiones...');

        // AI-DEDUPE-RESET-FIX: dedupe por (temporada, jornada).
        final currentSeason = gameState.currentSeason ?? '';
        final aiKey = '${currentSeason}_GW$newGameweek';
        if (_lastAIProcessedKey != aiKey) {
          await _teamAIManager.processAllCPUTeams(
            currentGameweek: newGameweek,
            userTeamId: userTeamId,
          );
          _lastAIProcessedKey = aiKey;
          debugPrint('🤖 AI procesado para jornada $newGameweek');
        }

        // Periodic AI transfers.
        // TEM-18-FIX: usar newGameweek (la jornada que EMPIEZA) en vez de
        // currentGameweek (la que se cierra) — antes los fichajes IA y las
        // ofertas al usuario se disparaban una jornada tarde.
        //
        // WINDOW-GATE-FIX: la IA ahora respeta la MISMA ventana de
        // transferencias que el usuario (TransferWindows). Antes fichaba y
        // ofertaba todo el año mientras el usuario estaba bloqueado a GW 1-8
        // y 22-26 → desbalance competitivo directo.
        if (newGameweek % 3 == 0 && TransferWindows.isOpen(newGameweek)) {
          onProgress?.call('Equipos realizando contrataciones...');
          await _aiTransferService.processAITransfers();

          if (math.Random().nextDouble() < 0.4) {
            await _newsGenerator.generateRandomWorldNews();
          }
        }
        // AI teams may send offers for user's players every 4 gameweeks.
        // WINDOW-GATE-FIX: sin ofertas fuera de ventana (antes nacían para
        // expirar sin poder responderse: buzón con ruido y promesa falsa).
        if (newGameweek % 4 == 0 && TransferWindows.isOpen(newGameweek)) {
          await _aiTransferService.processAIOffersToUser();
        }
      } catch (e) {
        // Log but don't fail gameweek
        debugPrint('⚠️  Warning: AI processing failed: $e');
      }

      onProgress?.call('¡Jornada completada!');
      return simulatedCount;
    } catch (e, stackTrace) {
      debugPrint('❌ ERROR CRÍTICO avanzando jornada: $e');
      debugPrint('STACK: $stackTrace');
      rethrow; // User will see error message
    } finally {
      // R4-FIX: liberar el guard de avance
      _isAdvancing = false;
      // Always clean up cache
      if (_currentGameweekCache != null) {
        _currentGameweekCache!.clear();
        _currentGameweekCache = null;
      }
    }
  }

  Future<void> _syncUserLeagueStatsToGameState(
    String leagueId,
    String userTeamId,
  ) async {
    if (leagueId.isEmpty || userTeamId.isEmpty) return;

    final entry = await _leagueRepo.getTeamLeagueEntry(leagueId, userTeamId);
    final gs = await _gameStateRepo.getGameState();
    if (entry == null || gs == null) return;

    await _gameStateRepo.updateGameState(
      db.GameStatesCompanion(
        id: drift.Value(gs.id),
        leaguePosition: drift.Value(entry.position),
        leaguePoints: drift.Value(entry.points),
        leagueWins: drift.Value(entry.wins),
        leagueDraws: drift.Value(entry.draws),
        leagueLosses: drift.Value(entry.losses),
        updatedAt: drift.Value(DateTime.now()),
      ),
    );
  }

  /// Evalúa dinámicamente el nivel de satisfacción y aprobación de la directiva (approvalPct)
  /// teniendo en cuenta posición liguera vs expectativas, estado financiero y cumplimiento de objetivos.
  Future<void> _updateBoardApproval(String userTeamId, String leagueId) async {
    try {
      final gs = await _gameStateRepo.getGameState();
      if (gs == null) return;

      int score = 75; // Puntuación base

      // 1. Rendimiento liguero vs expectativa de club
      final entry = await _leagueRepo.getTeamLeagueEntry(leagueId, userTeamId);
      final team = await _teamRepo.getTeam(userTeamId);
      final reputation = team?.reputation ?? (gs.clubReputation ?? 50);

      if (entry != null) {
        int expectedPosition = 10;
        if (reputation >= 85) {
          expectedPosition = 3;
        } else if (reputation >= 70) {
          expectedPosition = 6;
        } else if (reputation >= 55) {
          expectedPosition = 10;
        } else if (reputation >= 40) {
          expectedPosition = 14;
        } else {
          expectedPosition = 17;
        }

        final diff = expectedPosition - entry.position;
        // Si va mejor que lo esperado suma, si va peor resta
        score += (diff * 2).clamp(-25, 20);
      }

      // 2. Salud financiera
      if (gs.fundsMillions >= 40) {
        score += 6;
      } else if (gs.fundsMillions >= 15) {
        score += 2;
      } else if (gs.fundsMillions < 5 && gs.fundsMillions > 0) {
        score -= 8; // Peligro económico
      } else if (gs.fundsMillions <= 0) {
        score -= 22; // Crisis de deuda
      }

      // 3. Progresión de objetivos
      try {
        // OBJ-SEASON-FIX: solo objetivos completados de la TEMPORADA ACTUAL.
        // Antes se contaban los de todas las temporadas: tras 2-3 campañas
        // cualquier manager saturaba el +12 de aprobación permanente.
        final query = _database.select(_database.objectives)
          ..where((tbl) => tbl.status.equals('completed'));
        final currentSeason = gs.currentSeason;
        if (currentSeason != null && currentSeason.isNotEmpty) {
          query.where((tbl) => tbl.season.equals(currentSeason));
        }
        final activeObjectives = await query.get();
        if (activeObjectives.isNotEmpty) {
          score += (activeObjectives.length * 3).clamp(0, 12);
        }
      } catch (e) {
        // N2-FIX: la aprobación no debe romperse por esto, pero el fallo de
        // lectura de objetivos quedaba invisible.
        debugPrint('⚠️ Objetivos ilegibles para aprobación directiva: $e');
      }

      final finalApproval = score.clamp(10, 99);
      await _gameStateRepo.updateApproval(finalApproval);
      debugPrint('👔 Aprobación de la directiva actualizada a: $finalApproval%');
    } catch (e) {
      debugPrint('⚠️ Error actualizando aprobación de directiva: $e');
    }
  }

  /// Simula un partido CPU vs CPU de forma rápida
  ///
  /// OPTIMIZATION: Uses GameweekCache when available
  /// - With cache: ~100ms per match (no DB queries)
  /// - Without cache: ~500-1000ms per match (4 DB queries per match)
  /// - With 19 matches: 1.9s vs 9.5-19s (5-10x speedup)
  Future<MatchResult> _simulateCPUMatch(db.Matche match) async {
    try {
      // OPTIMIZATION: Try to use cached team/player data first
      db.Team? homeDbTeam;
      db.Team? awayDbTeam;
      List<db.Player> homePlayers = [];
      List<db.Player> awayPlayers = [];

      if (_currentGameweekCache != null) {
        homeDbTeam = _currentGameweekCache!.getDbTeam(match.homeTeamId);
        awayDbTeam = _currentGameweekCache!.getDbTeam(match.awayTeamId);
        homePlayers = _currentGameweekCache!.getPlayersByTeam(match.homeTeamId);
        awayPlayers = _currentGameweekCache!.getPlayersByTeam(match.awayTeamId);
      }

      // Fallback to database if cache not available
      if (homeDbTeam == null || homePlayers.isEmpty) {
        if (kDebugMode) {
          debugPrint(
            '   ⚠️ Cache miss: home team ${match.homeTeamId} — falling back to DB',
          );
        }
        final homeTeamWithPlayers = await _teamRepo.getTeamWithPlayers(
          match.homeTeamId,
          _playerRepo,
        );
        if (homeTeamWithPlayers != null) {
          homePlayers = homeTeamWithPlayers.players;
          homeDbTeam = await _teamRepo.getTeam(match.homeTeamId);
        }
      }
      if (awayDbTeam == null || awayPlayers.isEmpty) {
        if (kDebugMode) {
          debugPrint(
            '   ⚠️ Cache miss: away team ${match.awayTeamId} — falling back to DB',
          );
        }
        final awayTeamWithPlayers = await _teamRepo.getTeamWithPlayers(
          match.awayTeamId,
          _playerRepo,
        );
        if (awayTeamWithPlayers != null) {
          awayPlayers = awayTeamWithPlayers.players;
          awayDbTeam = await _teamRepo.getTeam(match.awayTeamId);
        }
      }

      // FIX-AUDIT-C3: los equipos CPU no alinean a sus lesionados. Antes la
      // plantilla completa (incluidos isInjured=true) entraba en la
      // simulación, inflando la fuerza de equipos con bajas.
      // Se filtra DESPUÉS de resolver cache/fallback y .where() crea listas
      // nuevas: no mutamos las listas cacheadas. Si un equipo se quedara sin
      // nadie disponible, el guard de abajo cae al fallback de marcador
      // aleatorio (comportamiento ya existente).
      homePlayers = homePlayers.where((p) => !p.isInjured).toList();
      awayPlayers = awayPlayers.where((p) => !p.isInjured).toList();

      if (homeDbTeam == null ||
          awayDbTeam == null ||
          homePlayers.isEmpty ||
          awayPlayers.isEmpty) {
        throw Exception(
          'No se pudieron cargar los equipos: home=${homeDbTeam?.name ?? match.homeTeamName} away=${awayDbTeam?.name ?? match.awayTeamName}',
        );
      }

      // Convert to TeamWithPlayers for simulation
      final homeTeam = TeamWithPlayers(
        team: Team(
          id: homeDbTeam.id,
          name: homeDbTeam.name,
          shortName: homeDbTeam.shortName,
          logoPath: homeDbTeam.badgeUrl ?? '',
          stadium: homeDbTeam.stadiumName ?? '',
          primaryColor: const Color(0xFF1E40AF),
          secondaryColor: const Color(0xFFFFFFFF),
          country: homeDbTeam.country ?? '',
          division: 'primera',
        ),
        players: homePlayers,
      );

      final awayTeam = TeamWithPlayers(
        team: Team(
          id: awayDbTeam.id,
          name: awayDbTeam.name,
          shortName: awayDbTeam.shortName,
          logoPath: awayDbTeam.badgeUrl ?? '',
          stadium: awayDbTeam.stadiumName ?? '',
          primaryColor: const Color(0xFF1E40AF),
          secondaryColor: const Color(0xFFFFFFFF),
          country: awayDbTeam.country ?? '',
          division: 'primera',
        ),
        players: awayPlayers,
      );

      debugPrint(
        '   🏟️ ${homeTeam.team.name}(${homeTeam.players.length}j) vs ${awayTeam.team.name}(${awayTeam.players.length}j)',
      );

      // 2. Obtener tácticas específicas para cada equipo
      final defaultTactic = _createDefaultTactic();

      // OPTIMIZATION: Use cached tactics
      db.Tactic homeTactic = defaultTactic;
      db.Tactic awayTactic = defaultTactic;

      if (_currentGameweekCache != null) {
        homeTactic = _currentGameweekCache!.getTactic(match.homeTeamId);
        awayTactic = _currentGameweekCache!.getTactic(match.awayTeamId);
      } else {
        homeTactic =
            await _tacticsRepo.getTacticByTeamId(match.homeTeamId) ??
            defaultTactic;
        awayTactic =
            await _tacticsRepo.getTacticByTeamId(match.awayTeamId) ??
            defaultTactic;
      }

      // 3. Simular partido en modo rápido
      // LINEUP-FIX: cargar la alineación guardada de cada equipo; si no hay,
      // el motor auto-selecciona el mejor XI por formación.
      final homeXI = await _tacticsRepo.getStartingPlayerIds(homeTactic.id);
      final awayXI = await _tacticsRepo.getStartingPlayerIds(awayTactic.id);

      final engine = MatchEngine.legacy();
      final result = await engine.simulateMatch(
        matchId: match.id,
        homeTeam: homeTeam,
        awayTeam: awayTeam,
        homeTactic: homeTactic,
        awayTactic: awayTactic,
        fastMode: true, // Simulación instantánea
        homeStartingXI: homeXI.isEmpty ? null : homeXI,
        awayStartingXI: awayXI.isEmpty ? null : awayXI,
        // Optimización de memoria: persiste eventos incrementalmente
        onEventsBatch: (matchId, events) async {
          await _matchRepo.batchInsertMatchEvents(matchId, events);
        },
      );

      // 4. Guardar resultado en BD
      await _matchRepo.saveMatchResult(result);

      return result;
    } catch (e) {
      // Fallback: simulación simplificada con marcador aleatorio
      debugPrint('   ⚠️ Simulación completa falló, usando fallback simple: $e');
      return await _simulateCPUMatchFallback(match);
    }
  }

  /// Fallback de simulación CPU: marcador aleatorio sin necesidad de jugadores
  Future<MatchResult> _simulateCPUMatchFallback(db.Matche match) async {
    final random = math.Random();
    final homeGoals = _randomGoals(random);
    final awayGoals = _randomGoals(random);

    // Actualizar partido en BD con resultado
    await _matchRepo.updateMatch(
      match.id,
      homeScore: homeGoals,
      awayScore: awayGoals,
      status: 'finished',
    );

    return MatchResult(
      matchId: match.id,
      homeTeamId: match.homeTeamId,
      awayTeamId: match.awayTeamId,
      homeTeamName: match.homeTeamName,
      awayTeamName: match.awayTeamName,
      homeScore: homeGoals,
      awayScore: awayGoals,
      homePossession: 50,
      awayPossession: 50,
      homeShots: homeGoals * 3 + random.nextInt(6),
      awayShots: awayGoals * 3 + random.nextInt(6),
      homeShotsOnTarget: homeGoals + random.nextInt(4),
      awayShotsOnTarget: awayGoals + random.nextInt(4),
      homePasses: 300 + random.nextInt(200),
      awayPasses: 300 + random.nextInt(200),
      homeCorners: random.nextInt(8),
      awayCorners: random.nextInt(8),
      homeFouls: 8 + random.nextInt(8),
      awayFouls: 8 + random.nextInt(8),
      homeYellowCards: random.nextInt(3),
      awayYellowCards: random.nextInt(3),
      homeRedCards: 0,
      awayRedCards: 0,
      events: const [],
      winner: MatchResult.determineWinner(homeGoals, awayGoals),
    );
  }

  int _randomGoals(math.Random random) {
    // Distribución realista de goles
    final p = random.nextDouble();
    if (p < 0.20) return 0;
    if (p < 0.50) return 1;
    if (p < 0.75) return 2;
    if (p < 0.90) return 3;
    return 4;
  }

  /// Crea una táctica por defecto para CPU
  db.Tactic _createDefaultTactic() {
    return db.Tactic(
      id: 'cpu_default',
      userId: 'cpu',
      name: 'Táctica CPU',
      formation: '4-3-3',
      mentalidad: 'equilibrada',
      presion: 0.5,
      amplitud: 0.5,
      ritmo: 0.5,
      isActive: true,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      isSynced: false,
    );
  }

  // NOTA: _processAIDecisions, _processTransferOffer y _processPlayerSale fueron
  // reemplazados por TeamAIManager.processAllCPUTeams(). Los métodos deprecated
  // fueron removidos para mantener el código limpio.

  /// Verifica si el jugador ha jugado su partido de esta jornada
  Future<bool> hasUserPlayedThisGameweek() async {
    try {
      final gameState = await _gameStateRepo.getGameState();
      if (gameState == null) return false;

      final teamId = gameState.teamId;
      final leagueId = gameState.leagueId;
      final currentGameweek = gameState.currentGameweek;
      if (teamId == null || leagueId == null) return false;

      // Obtener todos los partidos de la jornada actual
      final matches = await _matchRepo.getMatchesByGameweek(
        leagueId,
        currentGameweek,
      );

      if (matches.isEmpty) {
        debugPrint(
          '⚠️ hasUserPlayedThisGameweek: no matches found for GW$currentGameweek',
        );
        return false;
      }

      // Buscar el partido del usuario en esta jornada
      for (final m in matches) {
        if (m.homeTeamId == teamId || m.awayTeamId == teamId) {
          final played = m.status == 'finished';
          debugPrint(
            '🔍 User match GW$currentGameweek: ${m.homeTeamName} vs ${m.awayTeamName} → status=${m.status} played=$played',
          );
          return played;
        }
      }

      debugPrint(
        '⚠️ hasUserPlayedThisGameweek: user team $teamId not found in GW$currentGameweek',
      );
      return false;
    } catch (e) {
      debugPrint('❌ Error in hasUserPlayedThisGameweek: $e');
      return false;
    }
  }
}
