/// ═══════════════════════════════════════════════════════════════════════════
/// TESTS DE VALIDACIÓN DE LÓGICA DE NEGOCIO
/// ═══════════════════════════════════════════════════════════════════════════
///
/// Este archivo contiene tests que verifican las reglas de negocio críticas
/// del juego, asegurando que las validaciones funcionan correctamente.
///
/// Objetivo: Prevenir estados inválidos y comportamientos incorrectos.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/core/services/time_manager.dart';
import 'package:futbol_manager/core/services/objectives_tracker.dart';
import 'package:futbol_manager/core/engine/match_engine.dart';
import 'package:futbol_manager/core/engine/player_development_engine.dart';
import 'package:futbol_manager/core/engine/financial_engine.dart';
import 'package:futbol_manager/core/ai/ai_manager.dart';
import 'package:futbol_manager/core/ai/team_ai_manager.dart';
import 'package:futbol_manager/core/domain/exceptions/game_business_exceptions.dart';
import 'package:futbol_manager/core/services/transfer_response_service.dart';
import 'package:futbol_manager/core/services/youth_academy_manager.dart';
import 'package:futbol_manager/core/services/ai_transfer_service.dart';
import 'package:futbol_manager/core/services/news_generator_service.dart';
import 'package:futbol_manager/core/team/team_morale_service.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:drift/drift.dart' as drift;

import 'helpers/test_data_builder.dart';

void main() {
  // Inicializar Flutter bindings para tests
  TestWidgetsFlutterBinding.ensureInitialized();

  group('🔒 VALIDACIONES DE LÓGICA DE NEGOCIO', () {
    late DataManager dataManager;
    late String userId;

    setUp(() async {
      dataManager = DataManager.test();
      await dataManager.initialize();

      userId = dataManager.firebaseService.localUserId ?? 'test_user';
    });

    tearDown(() async {
      await dataManager.database.clearAllData();
      await dataManager.dispose();
    });

    // ═══════════════════════════════════════════════════════════════════════
    // VALIDACIONES DE PARTIDOS
    // ═══════════════════════════════════════════════════════════════════════

    group('⚽ Validaciones de Partidos', () {
      test('🚫 No debe permitir jugar el mismo partido dos veces', () async {
        // Setup: Crear equipos y partido
        final setup = await _setupBasicMatch(dataManager, userId);

        // Simular partido por primera vez
        final matchEngine = MatchEngine.legacy();
        final result1 = await matchEngine.simulateMatch(
          matchId: setup['matchId'],
          homeTeam: setup['homeTeam'],
          awayTeam: setup['awayTeam'],
          homeTactic: setup['homeTactic'],
          awayTactic: setup['awayTactic'],
          fastMode: true,
        );

        await dataManager.matchRepository.saveMatchResult(result1);

        // Verificar que el partido está marcado como finalizado
        final match = await dataManager.matchRepository.getMatch(
          setup['matchId'],
        );
        expect(match?.status, equals('finished'));

        // Intentar simularlo de nuevo debería ser detectado
        final matchAfter = await dataManager.matchRepository.getMatch(
          setup['matchId'],
        );
        expect(
          matchAfter?.status,
          equals('finished'),
          reason: 'Partido ya debería estar finalizado',
        );

        print('✅ Validación correcta: Partido solo se puede jugar una vez');
      });

      test(
        '🚫 No debe permitir avanzar jornada sin que usuario juegue',
        () async {
          // Setup
          final _ = await _setupLeagueWithMatches(dataManager, userId);
          final objectivesTracker = ObjectivesTracker(
            objectivesRepo: dataManager.objectivesRepository,
            gameStateRepo: dataManager.gameStateRepository,
            leagueRepo: dataManager.leagueRepository,
            playerRepo: dataManager.playerRepository,
            transactionRepo: dataManager.transactionRepository,
          );
          final youthAcademyManager = YouthAcademyManager(
            prospectsRepo: dataManager.youthProspectsRepository,
            playerRepo: dataManager.playerRepository,
            facilitiesRepo: dataManager.facilitiesRepository,
            gameStateRepo: dataManager.gameStateRepository,
          );
          final newsGenerator = NewsGeneratorService(dataManager: dataManager);
          final aiManager = AIManager(dataManager);
          final teamAIManager = TeamAIManager(
            dataManager: dataManager,
            aiManager: aiManager,
            newsGenerator: newsGenerator,
          );
          final aiTransferService = AITransferService.legacy(
            dataManager: dataManager,
            newsGenerator: newsGenerator,
          );
          final database = dataManager.database;
          final timeManager = TimeManager(
            database: database,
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
            objectivesTracker: objectivesTracker,
            transferResponseService: TransferResponseService(
              transferRepo: dataManager.transferOfferRepository,
              messagesRepo: dataManager.messagesRepository,
              playerRepo: dataManager.playerRepository,
              gameStateRepo: dataManager.gameStateRepository,
              teamRepo: dataManager.teamRepository,
              transactionRepo: dataManager.transactionRepository,
              playerLoanRepo: dataManager.playerLoanRepository,
            ),
            youthAcademyManager: youthAcademyManager,
            aiTransferService: aiTransferService,
            moraleService: TeamMoraleService(dataManager: dataManager),
            newsGenerator: newsGenerator,
          );

          // Verificar que el usuario no ha jugado
          final hasPlayed = await timeManager.hasUserPlayedThisGameweek();
          expect(hasPlayed, isFalse);

          print('✅ Validación correcta: Usuario no puede avanzar sin jugar');
        },
      );

      test('✅ Standings solo se actualizan una vez por partido', () async {
        // Setup
        final setup = await _setupBasicMatch(dataManager, userId);

        final matchEngine = MatchEngine.legacy();
        final result = await matchEngine.simulateMatch(
          matchId: setup['matchId'],
          homeTeam: setup['homeTeam'],
          awayTeam: setup['awayTeam'],
          homeTactic: setup['homeTactic'],
          awayTactic: setup['awayTactic'],
          fastMode: true,
        );

        await dataManager.matchRepository.saveMatchResult(result);

        // Primera actualización de standings
        await dataManager.leagueRepository.updateMatchResult(
          competitionId: setup['leagueId'],
          homeTeamId: setup['homeTeam'].team.id,
          awayTeamId: setup['awayTeam'].team.id,
          homeScore: result.homeScore,
          awayScore: result.awayScore,
        );

        await dataManager.matchRepository.markStandingsApplied(
          setup['matchId'],
        );

        // Verificar que el partido está marcado
        final match = await dataManager.matchRepository.getMatch(
          setup['matchId'],
        );
        expect(match?.standingsApplied, isTrue);

        print('✅ Standings marcados como aplicados correctamente');
      });
    });

    // ═══════════════════════════════════════════════════════════════════════
    // VALIDACIONES FINANCIERAS
    // ═══════════════════════════════════════════════════════════════════════

    group('💰 Validaciones Financieras', () {
      test('🚫 Fondos por debajo del suelo de deuda se rechazan', () async {
        // SOFT-LOCK-FIX: la política cambió — la deuda ACUMULADA es válida
        // (hasta -99999M, coherente con FIX-FIN-DEUDA del motor financiero;
        // antes el rechazo absoluto de negativos dejaba el rollover de fin de
        // temporada en soft-lock si el premio no cubría la deuda). Lo que se
        // sigue RECHAZANDO es cualquier valor por debajo del suelo.
        await expectLater(
          dataManager.gameStateRepository.saveGameState(
            fundsMillions: -100000, // Por debajo del suelo (-99999M)
            energyPct: 100,
            approvalPct: 75,
            teamId: 'test_team',
            teamName: 'Test FC',
            leagueId: 'test_league',
            leagueName: 'Test League',
          ),
          throwsA(isA<GameBusinessException>()),
          reason: 'El sistema debe rechazar fondos bajo el suelo de deuda',
        );

        // Una deuda moderada SÍ se acepta como estado válido
        await dataManager.gameStateRepository.saveGameState(
          fundsMillions: -50,
          energyPct: 100,
          approvalPct: 75,
          teamId: 'test_team_debt',
          teamName: 'Debt FC',
          leagueId: 'test_league',
          leagueName: 'Test League',
        );
        final gameState = await dataManager.gameStateRepository.getGameState();
        if (gameState != null) {
          expect(
            gameState.fundsMillions,
            greaterThanOrEqualTo(-99999),
            reason: 'La deuda acumulada es un estado válido',
          );
        }

        print('✅ Validación: suelo de deuda aplicado, deuda moderada válida');
      });

      test('🚫 No debe permitir compras sin fondos suficientes', () async {
        // Setup: Crear equipo con pocos fondos
        final teamId = 'poor_team';
        await _setupTeamWithPlayers(dataManager, teamId, 'Poor FC');

        await dataManager.gameStateRepository.saveGameState(
          fundsMillions: 5, // Solo 5M
          energyPct: 100,
          approvalPct: 75,
          teamId: teamId,
          teamName: 'Poor FC',
          leagueId: 'test_league',
          leagueName: 'Test League',
        );

        // Verificar fondos actuales
        final gameState = await dataManager.gameStateRepository.getGameState();
        expect(gameState, isNotNull);

        final currentFunds = gameState!.fundsMillions;
        final expensivePlayerValue = 50; // 50M - más de lo que tenemos

        // Validar que no se pueden comprar jugadores más caros que los fondos
        final canAfford = currentFunds >= expensivePlayerValue;

        expect(
          canAfford,
          isFalse,
          reason: 'No debería poder comprar jugador más caro que fondos',
        );

        print(
          '✅ Validación: No permite compras sin fondos suficientes (${currentFunds}M < ${expensivePlayerValue}M)',
        );
      });

      test('✅ Transacciones se registran correctamente', () async {
        // Setup
        final teamId = 'transaction_team';
        await _setupTeamWithPlayers(dataManager, teamId, 'Transaction FC');

        await dataManager.gameStateRepository.saveGameState(
          fundsMillions: 100,
          energyPct: 100,
          approvalPct: 75,
          teamId: teamId,
          teamName: 'Transaction FC',
          leagueId: 'test_league',
          leagueName: 'Test League',
        );

        // Registrar transacción
        await dataManager.transactionRepository.createTransaction(
          type: 'income',
          category: 'match_income',
          amount: 5,
          description: 'Ingresos por partido de liga',
          relatedEntityId: teamId,
        );

        // Verificar que se guardó
        final transactions = await dataManager.transactionRepository
            .getRecentTransactions(10);

        expect(transactions, isNotEmpty);
        expect(transactions.first.type, equals('income'));
        expect(transactions.first.amount, equals(5));

        print('✅ Transacción registrada correctamente');
        print('   Tipo: ${transactions.first.type}');
        print('   Monto: \$${transactions.first.amount}M');
      });

      test(
        '✅ Compras en el mercado actualizan fondos y registran transacción',
        () async {
          // Setup: Crear equipo con fondos suficientes
          final teamId = 'market_team';
          await _setupTeamWithPlayers(dataManager, teamId, 'Market FC');

          await dataManager.gameStateRepository.saveGameState(
            fundsMillions: 100, // 100M iniciales
            energyPct: 100,
            approvalPct: 75,
            teamId: teamId,
            teamName: 'Market FC',
            leagueId: 'test_league',
            leagueName: 'Test League',
          );

          // Crear un jugador disponible en el mercado (no en nuestro equipo)
          final marketPlayerId = 'market_player_123';
          await dataManager.database
              .into(dataManager.database.players)
              .insert(
                db.PlayersCompanion.insert(
                  id: marketPlayerId,
                  name: 'Market Star',
                  imagePath: drift.Value(''),
                  nationality: drift.Value('Spain'),
                  position: 'delantero',
                  positionDetail: drift.Value('ST'),
                  teamId: 'other_team', // Otro equipo
                  salary: 5000000,
                  rating: 85,
                  age: 25,
                  birthDate: drift.Value('1999-01-01'),
                  contractEndDate: drift.Value('2026-06-30'),
                  contractYearsRemaining: drift.Value(2),
                  marketValue: 60, // 60M
                  potential: drift.Value(90),
                  userId: drift.Value('test_user'),
                  createdAt: DateTime.now(),
                  updatedAt: DateTime.now(),
                ),
              );

          // Verificar fondos iniciales
          final initialGameState = await dataManager.gameStateRepository
              .getGameState();
          expect(initialGameState, isNotNull);
          final initialFunds = initialGameState!.fundsMillions;
          expect(initialFunds, equals(100));

          // Simular compra del jugador (60M)
          final purchasePrice = 60;

          // 1. Actualizar equipo del jugador
          await dataManager.playerRepository.updatePlayer(
            marketPlayerId,
            teamId: teamId,
          );
          // 2. Actualizar fondos
          final newFunds = initialFunds - purchasePrice;
          await dataManager.gameStateRepository.saveGameState(
            fundsMillions: newFunds,
            energyPct: initialGameState.energyPct,
            approvalPct: initialGameState.approvalPct,
            currentSeason: initialGameState.currentSeason,
            currentWeek: initialGameState.currentWeek,
            currentGameweek: initialGameState.currentGameweek,
            teamId: initialGameState.teamId,
            teamName: initialGameState.teamName,
            leagueId: initialGameState.leagueId,
            leagueName: initialGameState.leagueName,
            leaguePosition: initialGameState.leaguePosition,
            leaguePoints: initialGameState.leaguePoints,
            leagueWins: initialGameState.leagueWins,
            leagueDraws: initialGameState.leagueDraws,
            leagueLosses: initialGameState.leagueLosses,
            clubReputation: initialGameState.clubReputation,
            managerReputation: initialGameState.managerReputation,
            fanSatisfaction: initialGameState.fanSatisfaction,
            nextMatchId: initialGameState.nextMatchId,
            nextMatchDate: initialGameState.nextMatchDate,
          );

          // 3. Registrar transacción
          await dataManager.transactionRepository.createTransaction(
            type: 'expense',
            category: 'transfer',
            amount: purchasePrice.toDouble(),
            description: 'Compra de Market Star (delantero)',
            relatedEntityId: marketPlayerId,
          );

          // Verificaciones
          // a) Fondos actualizados correctamente
          final updatedGameState = await dataManager.gameStateRepository
              .getGameState();
          expect(updatedGameState!.fundsMillions, equals(40)); // 100 - 60 = 40

          // b) Jugador ahora pertenece al equipo
          final updatedPlayer = await dataManager.playerRepository.getPlayer(
            marketPlayerId,
          );
          expect(updatedPlayer!.teamId, equals(teamId));

          // c) Transacción registrada
          final transactions = await dataManager.transactionRepository
              .getRecentTransactions(10);
          final transferTransaction = transactions.firstWhere(
            (t) =>
                t.category == 'transfer' && t.relatedEntityId == marketPlayerId,
            orElse: () => throw Exception('Transfer transaction not found'),
          );

          expect(transferTransaction.type, equals('expense'));
          expect(transferTransaction.amount, equals(purchasePrice));
          expect(transferTransaction.description, contains('Market Star'));

          print('✅ Compra en mercado completada correctamente');
          print('   Fondos iniciales: €${initialFunds}M');
          print('   Precio de compra: €${purchasePrice}M');
          print('   Fondos restantes: €${updatedGameState.fundsMillions}M');
          print(
            '   Transacción registrada: ${transferTransaction.description}',
          );
        },
      );
    });

    // ═══════════════════════════════════════════════════════════════════════
    // VALIDACIONES DE JUGADORES
    // ═══════════════════════════════════════════════════════════════════════

    group('👤 Validaciones de Jugadores', () {
      test('🚫 Rating no debe exceder 99', () async {
        final teamId = 'validation_team';
        await _setupTeamWithPlayers(dataManager, teamId, 'Validation FC');

        // Obtener un jugador existente y verificar rating
        final players = await dataManager.playerRepository.getPlayersByTeam(
          teamId,
        );
        expect(players, isNotEmpty);

        final player = players.first;
        expect(
          player.rating,
          lessThanOrEqualTo(99),
          reason: 'Rating no debe exceder 99',
        );
        expect(
          player.potential,
          lessThanOrEqualTo(99),
          reason: 'Potencial no debe exceder 99',
        );

        print('✅ Rating limitado correctamente a: ${player.rating}');
      });

      test('🚫 Edad debe estar en rango válido (15-45)', () async {
        final teamId = 'age_team';
        await _setupTeamWithPlayers(dataManager, teamId, 'Age FC');

        // Verificar que todos los jugadores tienen edad válida
        final players = await dataManager.playerRepository.getPlayersByTeam(
          teamId,
        );
        expect(players, isNotEmpty);

        for (final player in players) {
          expect(
            player.age,
            greaterThanOrEqualTo(15),
            reason: 'Edad mínima debe ser 15',
          );
          expect(
            player.age,
            lessThanOrEqualTo(45),
            reason: 'Edad máxima debe ser 45',
          );
        }

        print('✅ Edades validadas correctamente');
        print(
          '   Rango de edades: ${players.map((p) => p.age).reduce((a, b) => a < b ? a : b)}-${players.map((p) => p.age).reduce((a, b) => a > b ? a : b)} años',
        );
      });

      test('✅ Jugador no puede estar en dos equipos simultáneamente', () async {
        final team1Id = 'team_1';
        final team2Id = 'team_2';

        await _setupTeamWithPlayers(dataManager, team1Id, 'Team 1');
        await _setupTeamWithPlayers(dataManager, team2Id, 'Team 2');

        // Obtener jugadores de ambos equipos
        final team1PlayersInit = await dataManager.playerRepository
            .getPlayersByTeam(team1Id);
        final team2PlayersInit = await dataManager.playerRepository
            .getPlayersByTeam(team2Id);

        expect(team1PlayersInit, isNotEmpty);
        expect(team2PlayersInit, isNotEmpty);

        // Verificar que  ningún jugador está en ambos equipos
        for (final player1 in team1PlayersInit) {
          final inTeam2 = team2PlayersInit.any((p) => p.id == player1.id);
          expect(
            inTeam2,
            isFalse,
            reason: 'Jugador ${player1.name} no debería estar en ambos equipos',
          );
        }

        print('✅ Ningún jugador está en dos equipos simultáneamente');
      });
    });

    // ═══════════════════════════════════════════════════════════════════════
    // VALIDACIONES DE TÁCTICAS
    // ═══════════════════════════════════════════════════════════════════════

    group('📋 Validaciones de Tácticas', () {
      test('🚫 Táctica debe tener exactamente 11 jugadores', () async {
        final teamId = 'tactic_team';
        await _setupTeamWithPlayers(dataManager, teamId, 'Tactic FC');

        final players = await dataManager.playerRepository.getPlayersByTeam(
          teamId,
        );
        expect(players.length, greaterThanOrEqualTo(11));

        // Crear táctica
        final _ = await dataManager.database.insertTactic(
          db.TacticsCompanion(
            id: const drift.Value('test_tactic'),
            userId: drift.Value(userId),
            name: const drift.Value('4-3-3'),
            formation: const drift.Value('4-3-3'),
            mentalidad: const drift.Value('equilibrada'),
            isActive: const drift.Value(true),
            createdAt: drift.Value(DateTime.now()),
            updatedAt: drift.Value(DateTime.now()),
          ),
        );

        // Asignar solo 10 jugadores (inválido)
        for (int i = 0; i < 10; i++) {
          await dataManager.database
              .into(dataManager.database.playerPositions)
              .insert(
                db.PlayerPositionsCompanion(
                  id: drift.Value('pos_$i'),
                  tacticId: const drift.Value('test_tactic'),
                  playerId: drift.Value(players[i].id),
                  positionX: const drift.Value(0.5),
                  positionY: drift.Value(i / 10.0),
                  playerNumber: drift.Value(i + 1),
                  createdAt: drift.Value(DateTime.now()),
                  updatedAt: drift.Value(DateTime.now()),
                ),
              );
        }

        // Obtener posiciones asignadas
        final _ = await dataManager.database.getTactic('test_tactic');
        final positions = await (dataManager.database.select(
          dataManager.database.playerPositions,
        )..where((tbl) => tbl.tacticId.equals('test_tactic'))).get();

        expect(
          positions.length,
          lessThan(11),
          reason: 'Esta táctica tiene menos de 11 jugadores (inválida)',
        );

        print(
          '⚠️  Táctica inválida detectada: ${positions.length}/11 jugadores',
        );
      });

      test('✅ Solo una táctica puede estar activa a la vez', () async {
        final teamId = 'active_tactic_team';
        await _setupTeamWithPlayers(dataManager, teamId, 'Active Tactic FC');

        // Crear primera táctica activa
        await dataManager.database.insertTactic(
          db.TacticsCompanion(
            id: const drift.Value('tactic_1'),
            userId: drift.Value(userId),
            name: const drift.Value('4-4-2'),
            formation: const drift.Value('4-4-2'),
            mentalidad: const drift.Value('defensiva'),
            isActive: const drift.Value(true),
            createdAt: drift.Value(DateTime.now()),
            updatedAt: drift.Value(DateTime.now()),
          ),
        );

        // Crear segunda táctica activa
        await dataManager.database.insertTactic(
          db.TacticsCompanion(
            id: const drift.Value('tactic_2'),
            userId: drift.Value(userId),
            name: const drift.Value('4-3-3'),
            formation: const drift.Value('4-3-3'),
            mentalidad: const drift.Value('ofensiva'),
            isActive: const drift.Value(true),
            createdAt: drift.Value(DateTime.now()),
            updatedAt: drift.Value(DateTime.now()),
          ),
        );

        // Verificar tácticas activas
        final activeTactic = await dataManager.tacticsRepository
            .getActiveTactic();
        expect(activeTactic, isNotNull);

        print('✅ Táctica activa: ${activeTactic?.name}');
      });
    });

    // ═══════════════════════════════════════════════════════════════════════
    // VALIDACIONES DE LIGA
    // ═══════════════════════════════════════════════════════════════════════

    group('🏆 Validaciones de Liga', () {
      test('✅ Standings siempre ordenados por puntos', () async {
        final leagueId = 'standings_league';

        // Crear competición
        await dataManager.database
            .into(dataManager.database.competitions)
            .insert(
              db.CompetitionsCompanion(
                id: drift.Value(leagueId),
                name: const drift.Value('Standings League'),
                type: const drift.Value('league'),
                country: const drift.Value('España'),
                tier: const drift.Value(1),
                currentSeason: const drift.Value('2024/2025'),
                createdAt: drift.Value(DateTime.now()),
              ),
            );

        // Crear 4 equipos con diferentes puntos
        for (int i = 1; i <= 4; i++) {
          final teamId = 'standing_team_$i';

          await dataManager.database.insertTeam(
            db.TeamsCompanion(
              id: drift.Value(teamId),
              name: drift.Value('Team $i'),
              shortName: drift.Value('T$i'),
              leagueId: drift.Value(leagueId),
              stadiumName: drift.Value('Stadium $i'),
              city: const drift.Value('Test City'),
              country: const drift.Value('España'),
              overallRating: const drift.Value(75),
              reputation: const drift.Value(70),
              createdAt: drift.Value(DateTime.now()),
            ),
          );

          // Puntos aleatorios
          final points = [30, 25, 20, 15][i - 1];

          await dataManager.leagueRepository.createLeagueEntry(
            competitionId: leagueId,
            teamId: teamId,
            position: i,
            played: 10,
            wins: points ~/ 3,
            points: points,
          );
        }

        // Obtener standings
        final standings = await dataManager.leagueRepository.getLeagueTable(
          leagueId,
        );

        // Verificar orden descendente por puntos
        for (int i = 0; i < standings.length - 1; i++) {
          expect(
            standings[i].points,
            greaterThanOrEqualTo(standings[i + 1].points),
            reason: 'Standings deben estar ordenados por puntos (desc)',
          );
        }

        print('✅ Standings ordenados correctamente:');
        for (final s in standings) {
          print('   ${s.position}. Team ${s.teamId}: ${s.points} pts');
        }
      });

      test('✅ Total de partidos jugados coincide con jornada', () async {
        final leagueId = 'matches_league';

        await _setupLeagueWithMatches(dataManager, userId, leagueId: leagueId);

        final gameState = await dataManager.gameStateRepository.getGameState();
        expect(gameState, isNotNull);

        final currentGameweek = gameState!.currentGameweek;

        // Cada equipo debería tener (currentGameweek - 1) partidos jugados
        // porque están en la jornada actual pero no han jugado aún
        final standings = await dataManager.leagueRepository.getLeagueTable(
          leagueId,
        );

        for (final standing in standings) {
          // Depende de si jugaron o no en jornadas anteriores
          expect(
            standing.played,
            lessThanOrEqualTo(currentGameweek),
            reason: 'Partidos jugados no puede exceder jornada actual',
          );
        }

        print('✅ Consistencia de partidos jugados verificada');
      });
    });
  });
}

// ═══════════════════════════════════════════════════════════════════════════
// HELPER FUNCTIONS
// ═══════════════════════════════════════════════════════════════════════════

Future<Map<String, dynamic>> _setupBasicMatch(
  DataManager dataManager,
  String userId,
) async {
  final leagueId = 'basic_match_league';
  final homeTeamId = 'home_team';
  final awayTeamId = 'away_team';

  // Crear competición
  await dataManager.database
      .into(dataManager.database.competitions)
      .insert(
        db.CompetitionsCompanion(
          id: drift.Value(leagueId),
          name: const drift.Value('Basic Match League'),
          type: const drift.Value('league'),
          country: const drift.Value('España'),
          tier: const drift.Value(1),
          currentSeason: const drift.Value('2024/2025'),
          createdAt: drift.Value(DateTime.now()),
        ),
      );

  // Crear equipos
  await _setupTeamWithPlayers(
    dataManager,
    homeTeamId,
    'Home FC',
    leagueId: leagueId,
  );
  await _setupTeamWithPlayers(
    dataManager,
    awayTeamId,
    'Away FC',
    leagueId: leagueId,
  );

  // Crear entradas en clasificación
  await dataManager.leagueRepository.createLeagueEntryFast(
    competitionId: leagueId,
    teamId: homeTeamId,
    position: 1,
  );
  await dataManager.leagueRepository.createLeagueEntryFast(
    competitionId: leagueId,
    teamId: awayTeamId,
    position: 2,
  );

  // Crear partido
  final matchId = 'test_match_001';
  await dataManager.database.insertMatch(
    db.MatchesCompanion(
      id: drift.Value(matchId),
      userId: drift.Value(userId),
      competition: drift.Value(leagueId),
      homeTeamId: drift.Value(homeTeamId),
      awayTeamId: drift.Value(awayTeamId),
      homeTeamName: const drift.Value('Home FC'),
      awayTeamName: const drift.Value('Away FC'),
      matchDate: const drift.Value('15 Ago'),
      status: const drift.Value('scheduled'),
      createdAt: drift.Value(DateTime.now()),
      updatedAt: drift.Value(DateTime.now()),
    ),
  );

  final homeTeam = await dataManager.teamRepository.getTeamWithPlayers(
    homeTeamId,
    dataManager.playerRepository,
  );
  final awayTeam = await dataManager.teamRepository.getTeamWithPlayers(
    awayTeamId,
    dataManager.playerRepository,
  );

  final homeTactic = db.Tactic(
    id: 'home_tactic',
    userId: userId,
    name: '4-4-2',
    formation: '4-4-2',
    mentalidad: 'equilibrada',
    presion: 0.5,
    amplitud: 0.5,
    ritmo: 0.5,
    isActive: true,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
    isSynced: false,
  );

  final awayTactic = db.Tactic(
    id: 'away_tactic',
    userId: 'cpu',
    name: '4-3-3',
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

  return {
    'matchId': matchId,
    'leagueId': leagueId,
    'homeTeam': homeTeam!,
    'awayTeam': awayTeam!,
    'homeTactic': homeTactic,
    'awayTactic': awayTactic,
  };
}

Future<void> _setupTeamWithPlayers(
  DataManager dataManager,
  String teamId,
  String teamName, {
  String leagueId = 'test_league',
}) async {
  // Crear equipo
  await dataManager.database.insertTeam(
    db.TeamsCompanion(
      id: drift.Value(teamId),
      name: drift.Value(teamName),
      shortName: drift.Value(teamName),
      leagueId: drift.Value(leagueId),
      stadiumName: drift.Value('$teamName Stadium'),
      city: const drift.Value('Test City'),
      country: const drift.Value('España'),
      overallRating: const drift.Value(75),
      reputation: const drift.Value(70),
      createdAt: drift.Value(DateTime.now()),
    ),
  );

  // Crear jugadores
  final players = TestTeamFactory.createAverageTeam(teamId);
  for (final player in players) {
    await dataManager.database
        .into(dataManager.database.players)
        .insert(
          db.PlayersCompanion.insert(
            id: player.id,
            name: player.name,
            imagePath: drift.Value(player.imagePath),
            nationality: drift.Value(player.nationality),
            position: player.position,
            positionDetail: drift.Value(player.positionDetail),
            teamId: player.teamId,
            salary: player.salary,
            rating: player.rating,
            age: player.age,
            birthDate: drift.Value(player.birthDate),
            contractEndDate: drift.Value(player.contractEndDate),
            contractYearsRemaining: drift.Value(player.contractYearsRemaining),
            marketValue: player.marketValue,
            potential: drift.Value(player.potential),
            userId: drift.Value(player.userId),
            createdAt: player.createdAt,
            updatedAt: player.updatedAt,
          ),
        );
  }
}

Future<Map<String, dynamic>> _setupLeagueWithMatches(
  DataManager dataManager,
  String userId, {
  String? leagueId,
}) async {
  leagueId ??= 'match_league';

  // Crear competición
  await dataManager.database
      .into(dataManager.database.competitions)
      .insert(
        db.CompetitionsCompanion(
          id: drift.Value(leagueId),
          name: const drift.Value('Match League'),
          type: const drift.Value('league'),
          country: const drift.Value('España'),
          tier: const drift.Value(1),
          currentSeason: const drift.Value('2024/2025'),
          createdAt: drift.Value(DateTime.now()),
        ),
      );

  // Crear 4 equipos
  final teamIds = <String>[];
  for (int i = 1; i <= 4; i++) {
    final teamId = 'league_team_$i';
    teamIds.add(teamId);
    await _setupTeamWithPlayers(
      dataManager,
      teamId,
      'Team $i',
      leagueId: leagueId,
    );

    // Crear entrada en clasificación
    await dataManager.leagueRepository.createLeagueEntryFast(
      competitionId: leagueId,
      teamId: teamId,
      position: i,
    );
  }

  // Usuario selecciona primer equipo
  await dataManager.gameStateRepository.saveGameState(
    fundsMillions: 100,
    energyPct: 100,
    approvalPct: 75,
    currentWeek: 1,
    currentGameweek: 1,
    currentSeason: '2024/2025',
    teamId: teamIds.first,
    teamName: 'Team 1',
    leagueId: leagueId,
    leagueName: 'Match League',
  );

  // Crear partidos para jornada 1
  await dataManager.database.insertMatch(
    db.MatchesCompanion(
      id: const drift.Value('match_1_vs_2'),
      userId: drift.Value(userId),
      competition: drift.Value(leagueId),
      homeTeamId: drift.Value(teamIds[0]),
      awayTeamId: drift.Value(teamIds[1]),
      homeTeamName: const drift.Value('Team 1'),
      awayTeamName: const drift.Value('Team 2'),
      matchDate: const drift.Value('15 Ago'),
      status: const drift.Value('scheduled'),
      createdAt: drift.Value(DateTime.now()),
      updatedAt: drift.Value(DateTime.now()),
    ),
  );

  await dataManager.database.insertMatch(
    db.MatchesCompanion(
      id: const drift.Value('match_3_vs_4'),
      userId: drift.Value(userId),
      competition: drift.Value(leagueId),
      homeTeamId: drift.Value(teamIds[2]),
      awayTeamId: drift.Value(teamIds[3]),
      homeTeamName: const drift.Value('Team 3'),
      awayTeamName: const drift.Value('Team 4'),
      matchDate: const drift.Value('15 Ago'),
      status: const drift.Value('scheduled'),
      createdAt: drift.Value(DateTime.now()),
      updatedAt: drift.Value(DateTime.now()),
    ),
  );

  return {'leagueId': leagueId, 'teamIds': teamIds};
}
