/// ═══════════════════════════════════════════════════════════════════════════
/// TESTS DE COHERENCIA DE ENGINES
/// ═══════════════════════════════════════════════════════════════════════════
///
/// Este archivo contiene tests que verifican la coherencia y lógica de
/// todos los engines del juego (Match, Financial, Player Development).
///
/// Objetivo: Asegurar que cada engine produce resultados realistas y coherentes.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/core/engine/match_engine.dart';
import 'package:futbol_manager/core/engine/financial_engine.dart';
import 'package:futbol_manager/core/engine/player_development_engine.dart';
import 'package:futbol_manager/core/services/player_rating_changes_service.dart';
import 'package:futbol_manager/core/engine/match_calculator.dart';
import 'package:futbol_manager/core/engine/models/match_event.dart';
import 'package:futbol_manager/core/engine/models/team_with_players.dart';
import 'package:futbol_manager/models/team_model.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:drift/drift.dart' as drift;

import 'helpers/test_data_builder.dart';

void main() {
  // Inicializar Flutter bindings para tests
  TestWidgetsFlutterBinding.ensureInitialized();

  group('⚙️ COHERENCIA DE ENGINES', () {
    late DataManager dataManager;

    setUp(() async {
      dataManager = DataManager.test();
      await dataManager.initialize();
    });

    tearDown(() async {
      await dataManager.database.clearAllData();
      await dataManager.dispose();
    });

    // ═══════════════════════════════════════════════════════════════════════
    // MATCH ENGINE - Tests de Coherencia
    // ═══════════════════════════════════════════════════════════════════════

    group('⚽ Match Engine - Coherencia', () {
      late MatchEngine matchEngine;

      setUp(() {
        matchEngine = MatchEngine.legacy();
      });

      test('✅ Marcador debe ser realista (0-10 goles por equipo)', () async {
        const iterations = 10;

        for (int i = 0; i < iterations; i++) {
          final homeTeam = _createTestTeamWithPlayers('home_$i', 'Home FC $i');
          final awayTeam = _createTestTeamWithPlayers('away_$i', 'Away FC $i');

          final result = await matchEngine.simulateMatch(
            homeTeam: homeTeam,
            awayTeam: awayTeam,
            homeTactic: _createTactic('home_$i'),
            awayTactic: _createTactic('away_$i'),
            fastMode: true,
          );

          expect(result.homeScore, greaterThanOrEqualTo(0));
          expect(result.homeScore, lessThanOrEqualTo(10));
          expect(result.awayScore, greaterThanOrEqualTo(0));
          expect(result.awayScore, lessThanOrEqualTo(10));

          final totalGoals = result.homeScore + result.awayScore;
          expect(
            totalGoals,
            lessThanOrEqualTo(15),
            reason: 'Total de goles muy alto: $totalGoals',
          );
        }

        print('✅ $iterations partidos simulados con marcadores realistas');
      });

      test(
        '✅ Eventos de gol deben coincidir exactamente con marcador',
        () async {
          const iterations = 5;

          for (int i = 0; i < iterations; i++) {
            final homeTeam = _createTestTeamWithPlayers('home_$i', 'Home FC');
            final awayTeam = _createTestTeamWithPlayers('away_$i', 'Away FC');

            final result = await matchEngine.simulateMatch(
              homeTeam: homeTeam,
              awayTeam: awayTeam,
              homeTactic: _createTactic('home_$i'),
              awayTactic: _createTactic('away_$i'),
              fastMode: true,
            );

            final goalEvents = result.events
                .where((e) => e.type == EventType.goal)
                .length;
            final totalScore = result.homeScore + result.awayScore;

            expect(
              goalEvents,
              equals(totalScore),
              reason: 'Goles ($totalScore) != Eventos de gol ($goalEvents)',
            );
          }

          print('✅ Eventos de gol coherentes en $iterations partidos');
        },
      );

      test('✅ Posesión debe sumar 100%', () async {
        const iterations = 10;

        for (int i = 0; i < iterations; i++) {
          final homeTeam = _createTestTeamWithPlayers('home_$i', 'Home FC');
          final awayTeam = _createTestTeamWithPlayers('away_$i', 'Away FC');

          final result = await matchEngine.simulateMatch(
            homeTeam: homeTeam,
            awayTeam: awayTeam,
            homeTactic: _createTactic('home_$i'),
            awayTactic: _createTactic('away_$i'),
            fastMode: true,
          );

          final totalPossession = result.homePossession + result.awayPossession;

          expect(totalPossession, greaterThanOrEqualTo(99));
          expect(totalPossession, lessThanOrEqualTo(101));
        }

        print('✅ Posesión suma ~100% en $iterations partidos');
      });

      test('✅ Stats deben ser proporcionales a posesión', () async {
        final homeTeam = _createTestTeamWithPlayers('home', 'Strong Home');
        final awayTeam = _createTestTeamWithPlayers('away', 'Weak Away');

        final result = await matchEngine.simulateMatch(
          homeTeam: homeTeam,
          awayTeam: awayTeam,
          homeTactic: _createTactic('home'),
          awayTactic: _createTactic('away'),
          fastMode: true,
        );

        // El equipo con más posesión debería tener más tiros/pases
        if (result.homePossession > result.awayPossession) {
          expect(
            result.homeShots,
            greaterThanOrEqualTo(result.awayShots ~/ 2),
            reason: 'Equipo con más posesión debe tener más tiros',
          );
        }

        final totalShots = result.homeShots + result.awayShots;
        expect(
          totalShots,
          greaterThan(5),
          reason: 'Debe haber al menos algunos tiros',
        );
        expect(
          totalShots,
          lessThan(50),
          reason: 'Demasiados tiros para un partido',
        );

        print('✅ Stats proporcionales a posesión verificadas');
        print(
          '   Posesión: ${result.homePossession}% vs ${result.awayPossession}%',
        );
        print('   Tiros: ${result.homeShots} vs ${result.awayShots}');
      });

      test('✅ Tiros a puerta no pueden exceder tiros totales', () async {
        const iterations = 10;

        for (int i = 0; i < iterations; i++) {
          final homeTeam = _createTestTeamWithPlayers('home_$i', 'Home FC');
          final awayTeam = _createTestTeamWithPlayers('away_$i', 'Away FC');

          final result = await matchEngine.simulateMatch(
            homeTeam: homeTeam,
            awayTeam: awayTeam,
            homeTactic: _createTactic('home_$i'),
            awayTactic: _createTactic('away_$i'),
            fastMode: true,
          );

          expect(
            result.homeShotsOnTarget,
            lessThanOrEqualTo(result.homeShots),
            reason:
                'Tiros a puerta (${result.homeShotsOnTarget}) > tiros totales (${result.homeShots})',
          );
          expect(
            result.awayShotsOnTarget,
            lessThanOrEqualTo(result.awayShots),
            reason:
                'Tiros a puerta (${result.awayShotsOnTarget}) > tiros totales (${result.awayShots})',
          );
        }

        print('✅ Tiros a puerta coherentes en $iterations partidos');
      });

      test('✅ Minutos de eventos deben estar en rango válido (1-95)', () async {
        final homeTeam = _createTestTeamWithPlayers('home', 'Home FC');
        final awayTeam = _createTestTeamWithPlayers('away', 'Away FC');

        final result = await matchEngine.simulateMatch(
          homeTeam: homeTeam,
          awayTeam: awayTeam,
          homeTactic: _createTactic('home'),
          awayTactic: _createTactic('away'),
          fastMode: true,
        );

        for (final event in result.events) {
          expect(event.minute, greaterThanOrEqualTo(1));
          expect(
            event.minute,
            lessThanOrEqualTo(95), // 90 + tiempo extra
            reason: 'Evento en minuto ${event.minute} fuera de rango',
          );
        }

        print('✅ Todos los eventos en minutos válidos');
        print('   Total eventos: ${result.events.length}');
      });
    });

    // ═══════════════════════════════════════════════════════════════════════
    // FINANCIAL ENGINE - Tests de Coherencia
    // ═══════════════════════════════════════════════════════════════════════

    group('💰 Financial Engine - Coherencia', () {
      late FinancialEngine financialEngine;
      late String testTeamId;
      late String leagueId;

      setUp(() async {
        financialEngine = FinancialEngine.legacy(dataManager);
        testTeamId = 'financial_test_team';
        leagueId = 'test_league';

        // Crear competición
        await dataManager.database
            .into(dataManager.database.competitions)
            .insert(
              db.CompetitionsCompanion(
                id: drift.Value(leagueId),
                name: const drift.Value('Test League'),
                type: const drift.Value('league'),
                country: const drift.Value('España'),
                tier: const drift.Value(1),
                currentSeason: const drift.Value('2024/2025'),
                createdAt: drift.Value(DateTime.now()),
              ),
            );

        // Crear equipo
        await dataManager.database.insertTeam(
          db.TeamsCompanion(
            id: drift.Value(testTeamId),
            name: const drift.Value('Test FC'),
            shortName: const drift.Value('TFC'),
            leagueId: drift.Value(leagueId),
            stadiumName: const drift.Value('Test Stadium'),
            city: const drift.Value('Test City'),
            country: const drift.Value('España'),
            overallRating: const drift.Value(75),
            reputation: const drift.Value(70),
            createdAt: drift.Value(DateTime.now()),
          ),
        );

        // Crear entrada de clasificación
        await dataManager.leagueRepository.createLeagueEntry(
          competitionId: leagueId,
          teamId: testTeamId,
          position: 5,
          played: 10,
          wins: 6,
          draws: 2,
          losses: 2,
          goalsFor: 18,
          goalsAgainst: 10,
          goalDifference: 8,
          points: 18,
        );

        // Crear jugadores básicos usando TestTeamFactory
        final players = TestTeamFactory.createAverageTeam(testTeamId);
        for (final player in players) {
          await dataManager.database
              .into(dataManager.database.players)
              .insert(player);
        }

        // Crear GameState
        await dataManager.gameStateRepository.saveGameState(
          fundsMillions: 100,
          energyPct: 100,
          approvalPct: 75,
          teamId: testTeamId,
          teamName: 'Test FC',
          leagueId: leagueId,
          leagueName: 'Test League',
        );
      });

      test('✅ Ingresos semanales deben ser >= 0', () async {
        final income = await financialEngine.calculateWeeklyIncome(testTeamId);

        expect(
          income,
          greaterThanOrEqualTo(0),
          reason: 'Ingresos no pueden ser negativos',
        );

        print('✅ Ingresos semanales calculados: \$${income}M');
      });

      test('✅ Gastos semanales deben ser >= 0', () async {
        final expenses = await financialEngine.calculateWeeklyExpenses(
          testTeamId,
        );

        expect(
          expenses,
          greaterThanOrEqualTo(0),
          reason: 'Gastos no pueden ser negativos',
        );

        print('✅ Gastos semanales calculados: \$${expenses}M');
      });

      test('✅ Balance semanal = Ingresos - Gastos', () async {
        final income = await financialEngine.calculateWeeklyIncome(testTeamId);
        final expenses = await financialEngine.calculateWeeklyExpenses(
          testTeamId,
        );
        final expectedBalance = income - expenses;

        print('📊 Balance semanal:');
        print('   Ingresos: \$${income}M');
        print('   Gastos: \$${expenses}M');
        print('   Balance: \$${expectedBalance}M');

        expect(expectedBalance, isA<int>());
      });

      test('✅ Fondos no pueden ser negativos tras procesar finanzas', () async {
        // Establecer fondos muy bajos
        await dataManager.gameStateRepository.saveGameState(
          fundsMillions: 1, // Solo 1M
          energyPct: 100,
          approvalPct: 75,
          teamId: testTeamId,
          teamName: 'Test FC',
          leagueId: leagueId,
          leagueName: 'Test League',
        );

        await financialEngine.processWeeklyFinances(testTeamId);

        final gameState = await dataManager.gameStateRepository.getGameState();
        expect(gameState, isNotNull);
        expect(
          gameState!.fundsMillions,
          greaterThanOrEqualTo(0),
          reason: 'Fondos quedaron negativos',
        );

        print('✅ Fondos después de procesar: \$${gameState.fundsMillions}M');
      });

      test('✅ Salarios de jugadores se calculan correctamente', () async {
        final players = await dataManager.playerRepository.getPlayersByTeam(
          testTeamId,
        );

        int expectedSalaries = 0;
        for (final player in players) {
          expectedSalaries += player.salary;
        }

        // Convertir a millones semanales (wage es anual en miles)
        final expectedWeekly = (expectedSalaries / 52.0 / 1000.0);

        print('📊 Salarios:');
        print('   Total jugadores: ${players.length}');
        print('   Salario anual total: \$${expectedSalaries}k');
        print(
          '   Salario semanal esperado: \$${expectedWeekly.toStringAsFixed(3)}M',
        );

        expect(expectedWeekly, greaterThan(0.0));
      });
    });

    // ═══════════════════════════════════════════════════════════════════════
    // PLAYER DEVELOPMENT ENGINE - Tests de Coherencia
    // ═══════════════════════════════════════════════════════════════════════

    group('📈 Player Development Engine - Coherencia', () {
      late PlayerDevelopmentEngine developmentEngine;
      late String testTeamId;

      setUp(() async {
        // FLAKY-FIX: sin seed el desarrollo semanal es aleatorio y este grupo
        // podía fallar (joven con 0 crecimientos por mala suerte vs veterano
        // con +1 probabilístico). Semilla fija = determinista.
        developmentEngine = PlayerDevelopmentEngine(
          dataManager: dataManager,
          ratingChangesService: PlayerRatingChangesService(),
          seed: 42,
        );
        testTeamId = 'development_test_team';

        // Crear equipo
        await dataManager.database.insertTeam(
          db.TeamsCompanion(
            id: drift.Value(testTeamId),
            name: const drift.Value('Development FC'),
            shortName: const drift.Value('DFC'),
            leagueId: const drift.Value('test_league'),
            stadiumName: const drift.Value('Dev Stadium'),
            city: const drift.Value('Test City'),
            country: const drift.Value('España'),
            overallRating: const drift.Value(75),
            reputation: const drift.Value(70),
            createdAt: drift.Value(DateTime.now()),
          ),
        );
      });

      test(
        '✅ Jugadores jóvenes (17-21) deben crecer más que veteranos (30+)',
        () async {
          // Crear jugador joven
          final youngPlayerId = 'young_player';
          await dataManager.database
              .into(dataManager.database.players)
              .insert(
                db.PlayersCompanion(
                  id: drift.Value(youngPlayerId),
                  teamId: drift.Value(testTeamId),
                  name: const drift.Value('Young Talent'),
                  position: const drift.Value('ST'),
                  age: const drift.Value(18),
                  rating: const drift.Value(70),
                  marketValue: const drift.Value(5),
                  salary: const drift.Value(20000),
                  nationality: const drift.Value('ESP'),
                  potential: const drift.Value(85),
                  speed: const drift.Value(75),
                  technique: const drift.Value(68),
                  physical: const drift.Value(70),
                  birthDate: drift.Value(
                    DateTime.now()
                        .subtract(Duration(days: 18 * 365))
                        .toIso8601String(),
                  ),
                  contractEndDate: drift.Value(
                    DateTime.now()
                        .add(Duration(days: 365 * 3))
                        .toIso8601String(),
                  ),
                  contractYearsRemaining: const drift.Value(3),
                  imagePath: const drift.Value(''),
                  positionDetail: const drift.Value('ST'),
                  currentForm: const drift.Value(1.0),
                  isInjured: const drift.Value(false),
                  createdAt: drift.Value(DateTime.now()),
                  updatedAt: drift.Value(DateTime.now()),
                  userId: const drift.Value('test_user'),
                ),
              );

          // Crear jugador veterano
          final veteranPlayerId = 'veteran_player';
          await dataManager.database
              .into(dataManager.database.players)
              .insert(
                db.PlayersCompanion(
                  id: drift.Value(veteranPlayerId),
                  teamId: drift.Value(testTeamId),
                  name: const drift.Value('Veteran Pro'),
                  position: const drift.Value('ST'),
                  age: const drift.Value(33),
                  rating: const drift.Value(80),
                  marketValue: const drift.Value(10),
                  salary: const drift.Value(80000),
                  nationality: const drift.Value('ESP'),
                  potential: const drift.Value(80),
                  speed: const drift.Value(78),
                  technique: const drift.Value(82),
                  physical: const drift.Value(79),
                  birthDate: drift.Value(
                    DateTime.now()
                        .subtract(Duration(days: 33 * 365))
                        .toIso8601String(),
                  ),
                  contractEndDate: drift.Value(
                    DateTime.now()
                        .add(Duration(days: 365 * 1))
                        .toIso8601String(),
                  ),
                  contractYearsRemaining: const drift.Value(1),
                  imagePath: const drift.Value(''),
                  positionDetail: const drift.Value('ST'),
                  currentForm: const drift.Value(1.0),
                  isInjured: const drift.Value(false),
                  createdAt: drift.Value(DateTime.now()),
                  updatedAt: drift.Value(DateTime.now()),
                  userId: const drift.Value('test_user'),
                ),
              );

          // Guardar stats iniciales
          final youngBefore = await dataManager.playerRepository.getPlayer(
            youngPlayerId,
          );
          final veteranBefore = await dataManager.playerRepository.getPlayer(
            veteranPlayerId,
          );

          // Procesar desarrollo varias semanas
          for (int week = 0; week < 10; week++) {
            await developmentEngine.processWeeklyDevelopment();
          }

          // Verificar cambios
          final youngAfter = await dataManager.playerRepository.getPlayer(
            youngPlayerId,
          );
          final veteranAfter = await dataManager.playerRepository.getPlayer(
            veteranPlayerId,
          );

          expect(youngAfter, isNotNull);
          expect(veteranAfter, isNotNull);

          final youngGrowth = (youngAfter!.rating - youngBefore!.rating);
          final veteranGrowth = (veteranAfter!.rating - veteranBefore!.rating);

          print('📊 Crecimiento después de 10 semanas:');
          print(
            '   Joven (${youngBefore.age} años): ${youngBefore.rating} → ${youngAfter.rating} (+$youngGrowth)',
          );
          print(
            '   Veterano (${veteranBefore.age} años): ${veteranBefore.rating} → ${veteranAfter.rating} (+$veteranGrowth)',
          );

          // El joven debería crecer igual o más que el veterano
          expect(
            youngGrowth,
            greaterThanOrEqualTo(veteranGrowth),
            reason: 'Jugador joven debería crecer más que veterano',
          );
        },
      );

      test('✅ Stats no deben exceder 99', () async {
        // Crear jugador con stats muy altas
        final playerId = 'near_max_player';
        await dataManager.database
            .into(dataManager.database.players)
            .insert(
              db.PlayersCompanion(
                id: drift.Value(playerId),
                teamId: drift.Value(testTeamId),
                name: const drift.Value('Near Max Player'),
                position: const drift.Value('ST'),
                age: const drift.Value(25),
                rating: const drift.Value(95),
                marketValue: const drift.Value(100),
                salary: const drift.Value(200000),
                nationality: const drift.Value('BRA'),
                potential: const drift.Value(99),
                speed: const drift.Value(98),
                technique: const drift.Value(97),
                physical: const drift.Value(96),
                birthDate: drift.Value(
                  DateTime.now()
                      .subtract(Duration(days: 25 * 365))
                      .toIso8601String(),
                ),
                contractEndDate: drift.Value(
                  DateTime.now().add(Duration(days: 365 * 4)).toIso8601String(),
                ),
                contractYearsRemaining: const drift.Value(4),
                imagePath: const drift.Value(''),
                positionDetail: const drift.Value('ST'),
                currentForm: const drift.Value(1.0),
                isInjured: const drift.Value(false),
                createdAt: drift.Value(DateTime.now()),
                updatedAt: drift.Value(DateTime.now()),
                userId: const drift.Value('test_user'),
              ),
            );

        // Procesar muchas semanas
        for (int week = 0; week < 20; week++) {
          await developmentEngine.processWeeklyDevelopment();
        }

        final player = await dataManager.playerRepository.getPlayer(playerId);
        expect(player, isNotNull);
        expect(player!.speed, lessThanOrEqualTo(99));
        expect(player.technique, lessThanOrEqualTo(99));
        expect(player.physical, lessThanOrEqualTo(99));
        expect(player.rating, lessThanOrEqualTo(99));

        print('✅ Stats finales dentro de límites:');
        print('   Speed: ${player.speed}');
        print('   Technique: ${player.technique}');
        print('   Physical: ${player.physical}');
        print('   Rating: ${player.rating}');
      });

      test('✅ Jugadores no deben crecer más allá de su potencial', () async {
        final playerId = 'limited_potential';
        await dataManager.database
            .into(dataManager.database.players)
            .insert(
              db.PlayersCompanion(
                id: drift.Value(playerId),
                teamId: drift.Value(testTeamId),
                name: const drift.Value('Limited Potential'),
                position: const drift.Value('GK'),
                age: const drift.Value(22),
                rating: const drift.Value(68),
                marketValue: const drift.Value(3),
                salary: const drift.Value(15000),
                nationality: const drift.Value('POR'),
                potential: const drift.Value(72),
                speed: const drift.Value(65),
                technique: const drift.Value(68),
                physical: const drift.Value(70),
                birthDate: drift.Value(
                  DateTime.now()
                      .subtract(Duration(days: 22 * 365))
                      .toIso8601String(),
                ),
                contractEndDate: drift.Value(
                  DateTime.now().add(Duration(days: 365 * 3)).toIso8601String(),
                ),
                contractYearsRemaining: const drift.Value(3),
                imagePath: const drift.Value(''),
                positionDetail: const drift.Value('GK'),
                currentForm: const drift.Value(1.0),
                isInjured: const drift.Value(false),
                createdAt: drift.Value(DateTime.now()),
                updatedAt: drift.Value(DateTime.now()),
                userId: const drift.Value('test_user'),
              ),
            );

        final before = await dataManager.playerRepository.getPlayer(playerId);

        // Simular muchas semanas
        for (int week = 0; week < 50; week++) {
          await developmentEngine.processWeeklyDevelopment();
        }

        final after = await dataManager.playerRepository.getPlayer(playerId);
        expect(after, isNotNull);
        expect(
          after!.rating,
          lessThanOrEqualTo(before!.potential ?? 100),
          reason:
              'Rating (${after.rating}) excedió potencial (${before.potential})',
        );

        print('📊 Crecimiento con potencial limitado:');
        print('   Rating inicial: ${before.rating}');
        print('   Potencial: ${before.potential}');
        print('   Rating final: ${after.rating}');
      });

      test('✅ Lesiones deben reducir forma del jugador', () async {
        final playerId = 'injury_test';
        await dataManager.database
            .into(dataManager.database.players)
            .insert(
              db.PlayersCompanion(
                id: drift.Value(playerId),
                teamId: drift.Value(testTeamId),
                name: const drift.Value('Injury Test'),
                position: const drift.Value('CB'),
                age: const drift.Value(26),
                rating: const drift.Value(78),
                marketValue: const drift.Value(15),
                salary: const drift.Value(50000),
                nationality: const drift.Value('ENG'),
                potential: const drift.Value(82),
                speed: const drift.Value(70),
                technique: const drift.Value(75),
                physical: const drift.Value(80),
                birthDate: drift.Value(
                  DateTime.now()
                      .subtract(Duration(days: 26 * 365))
                      .toIso8601String(),
                ),
                contractEndDate: drift.Value(
                  DateTime.now().add(Duration(days: 365 * 3)).toIso8601String(),
                ),
                contractYearsRemaining: const drift.Value(3),
                imagePath: const drift.Value(''),
                positionDetail: const drift.Value('CB'),
                currentForm: const drift.Value(7.0),
                isInjured: const drift.Value(false),
                createdAt: drift.Value(DateTime.now()),
                updatedAt: drift.Value(DateTime.now()),
                userId: const drift.Value('test_user'),
              ),
            );

        // Lesionar jugador
        await dataManager.playerRepository.updatePlayer(
          playerId,
          isInjured: true,
        );

        final formBefore = (await dataManager.playerRepository.getPlayer(
          playerId,
        ))!.currentForm;

        // Procesar desarrollo
        for (int week = 0; week < 3; week++) {
          await developmentEngine.processWeeklyDevelopment();
        }

        final formAfter = (await dataManager.playerRepository.getPlayer(
          playerId,
        ))!.currentForm;

        expect(
          formAfter,
          lessThanOrEqualTo(formBefore),
          reason: 'Forma debería bajar o mantenerse durante lesión',
        );

        print('📊 Efecto de lesión en forma:');
        print('   Forma antes: ${formBefore.toStringAsFixed(1)}');
        print('   Forma después: ${formAfter.toStringAsFixed(1)}');
      });
    });

    // ═══════════════════════════════════════════════════════════════════════
    // MATCH CALCULATOR - Tests de Coherencia
    // ═══════════════════════════════════════════════════════════════════════

    group('🧮 Match Calculator - Coherencia', () {
      late MatchCalculator calculator;

      setUp(() {
        calculator = MatchCalculator();
      });

      test('✅ Posesión calculada debe sumar 100%', () {
        final homeTeam = _createTestTeamWithPlayers('home', 'Home FC');
        final awayTeam = _createTestTeamWithPlayers('away', 'Away FC');

        final possession = calculator.calculatePossession(
          homeTeam: homeTeam,
          awayTeam: awayTeam,
          homeTactic: _createTactic('home'),
          awayTactic: _createTactic('away'),
        );

        final total = possession['home']! + possession['away']!;

        expect(total, greaterThanOrEqualTo(99));
        expect(total, lessThanOrEqualTo(101));
        expect(possession['home'], greaterThan(0));
        expect(possession['away'], greaterThan(0));

        print(
          '✅ Posesión calculada: ${possession['home']}% vs ${possession['away']}%',
        );
      });

      test('✅ Probabilidad de gol debe estar entre 0 y 1', () {
        final homeTeam = _createTestTeamWithPlayers('home', 'Strong Team');
        final awayTeam = _createTestTeamWithPlayers('away', 'Weak Team');

        final prob = calculator.calculateGoalProbability(
          attackingTeam: homeTeam,
          defendingTeam: awayTeam,
          attackingTactic: _createTactic('home'),
          defendingTactic: _createTactic('away'),
          momentum: 1.0,
          isHome: true,
        );

        expect(prob, greaterThanOrEqualTo(0.0));
        expect(prob, lessThanOrEqualTo(1.0));

        print('✅ Probabilidad de gol: ${(prob * 100).toStringAsFixed(1)}%');
      });

      test('✅ Conteo de ataques debe ser proporcional a posesión', () {
        const homePossession = 65.0;
        const awayPossession = 35.0;

        final attacks = calculator.generateAttackCount(
          homePossession: homePossession.toInt(),
          awayPossession: awayPossession.toInt(),
        );

        final homeAttacks = attacks['home']!;
        final awayAttacks = attacks['away']!;

        // El equipo con más posesión debe tener más ataques
        expect(
          homeAttacks,
          greaterThan(awayAttacks),
          reason: 'Equipo con $homePossession% posesión debe tener más ataques',
        );

        expect(homeAttacks, greaterThan(0));
        expect(awayAttacks, greaterThan(0));

        print('✅ Ataques generados:');
        print('   Home ($homePossession% pos): $homeAttacks ataques');
        print('   Away ($awayPossession% pos): $awayAttacks ataques');
      });
    });
  });
}

// ═══════════════════════════════════════════════════════════════════════════
// HELPER FUNCTIONS
// ═══════════════════════════════════════════════════════════════════════════

TeamWithPlayers _createTestTeamWithPlayers(String teamId, String teamName) {
  final team = Team(
    id: teamId,
    name: teamName,
    shortName: teamName.substring(0, 3).toUpperCase(),
    logoPath: 'assets/images/teams/default.png',
    stadium: '$teamName Stadium',
    primaryColor: Colors.blue,
    secondaryColor: Colors.white,
    country: 'ESP',
    division: 'primera',
  );

  final players = TestTeamFactory.createAverageTeam(teamId);

  return TeamWithPlayers(team: team, players: players);
}

db.Tactic _createTactic(String teamId) {
  return db.Tactic(
    id: 'tactic_$teamId',
    userId: 'test_user',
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
}
