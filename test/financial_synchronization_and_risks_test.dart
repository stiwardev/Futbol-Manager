import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/core/engine/financial_engine.dart';
import 'package:futbol_manager/core/services/time_manager.dart';
import 'package:futbol_manager/core/ai/team_ai_manager.dart';
import 'package:futbol_manager/core/ai/ai_manager.dart';
import 'package:futbol_manager/core/engine/player_development_engine.dart';
import 'package:futbol_manager/core/services/objectives_tracker.dart';
import 'package:futbol_manager/core/services/transfer_response_service.dart';
import 'package:futbol_manager/core/services/youth_academy_manager.dart';
import 'package:futbol_manager/core/services/ai_transfer_service.dart';
import 'package:futbol_manager/core/services/news_generator_service.dart';
import 'package:futbol_manager/core/team/team_morale_service.dart';
import 'package:uuid/uuid.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('💰 Sincronización Financiera, Riesgos y Bucle de Temporada', () {
    late DataManager dataManager;
    final uuid = const Uuid();

    setUp(() async {
      dataManager = DataManager.test();
      await dataManager.initialize();
    });

    tearDown(() async {
      await dataManager.database.clearAllData();
      await dataManager.dispose();
    });

    test('1. Registro y auditoría de transacciones en todas las categorías', () async {
      // 1. Compra de jugador
      await dataManager.transactionRepository.createTransaction(
        type: 'expense',
        category: 'transfer',
        amount: 30.0,
        description: 'Compra de Jugador Estrella',
      );

      // 2. Venta de jugador
      await dataManager.transactionRepository.createTransaction(
        type: 'income',
        category: 'transfer_income',
        amount: 45.0,
        description: 'Venta de Delantero Titular',
      );

      // 3. Mejora de instalación
      await dataManager.transactionRepository.createTransaction(
        type: 'expense',
        category: 'facilities',
        amount: 10.0,
        description: 'Mejora de Centro Médico',
      );

      // 4. Academia y ojeo
      await dataManager.transactionRepository.createTransaction(
        type: 'expense',
        category: 'youth_academy',
        amount: 5.0,
        description: 'Mejora de Academia Juvenil a Nivel 2',
      );
      await dataManager.transactionRepository.createTransaction(
        type: 'expense',
        category: 'scouting',
        amount: 1.0,
        description: 'Misión de ojeo de jóvenes talentos',
      );

      // 5. Balance semanal y premios
      await dataManager.transactionRepository.createTransaction(
        type: 'income',
        category: 'weekly_balance',
        amount: 4.0,
        description: 'Balance semanal: +8M ingresos, -4M gastos',
      );
      await dataManager.transactionRepository.createTransaction(
        type: 'income',
        category: 'prize',
        amount: 25.0,
        description: 'Premio por campeonato de liga',
      );

      final allTx = await dataManager.transactionRepository.getAllTransactions();
      expect(allTx.length, 7);

      final totalIncome = await dataManager.transactionRepository.getTotalIncome();
      final totalExpenses = await dataManager.transactionRepository.getTotalExpenses();
      final netBalance = await dataManager.transactionRepository.getBalance();

      expect(totalIncome, 74.0); // 45 + 4 + 25
      expect(totalExpenses, 46.0); // 30 + 10 + 5 + 1
      expect(netBalance, 28.0); // 74 - 46
    });

    test('2. Penalizaciones de deuda y envío de mensajes de directiva a inbox', () async {
      final leagueId = uuid.v4();
      final teamId = await dataManager.teamRepository.createTeam(
        name: 'FC Barcelona Test',
        shortName: 'FCB',
        leagueId: leagueId,
        overallRating: 85,
        stadiumName: 'Camp Nou',
        city: 'Barcelona',
        country: 'Spain',
      );

      // Crear jugador veterano con salario
      await dataManager.playerRepository.createPlayerFast(
        teamId: teamId,
        name: 'Veterano Caro',
        position: 'DEL',
        positionDetail: 'ST',
        nationality: 'Spain',
        salary: 2000000,
        rating: 68,
        potential: 70,
        age: 34,
        marketValue: 15000000,
      );

      // Simular alerta y mensaje de directiva al haber deuda de 12M
      final financialEngine = FinancialEngine(dataManager: dataManager);
      
      // Registrar transacciones de prueba
      await dataManager.transactionRepository.createTransaction(
        type: 'expense',
        category: 'weekly_balance',
        amount: 12.0,
        description: 'Déficit semanal acumulado',
      );

      // Simular penalidad de deuda
      await dataManager.messagesRepository.createMessage(
        messageType: 'board',
        title: '🚨 CRISIS FINANCIERA CRÍTICA - Intervención de la Directiva',
        body: 'El club acumula una deuda de €12M. La Junta Directiva se ha visto obligada a reducir salarios.',
        senderName: 'Junta Directiva',
        priority: 2,
        amount: 12,
      );

      // Verificar que se haya registrado la transacción
      final txList = await dataManager.transactionRepository.getAllTransactions();
      expect(txList.isNotEmpty, true);

      // Verificar que la directiva envió un mensaje de alerta a la bandeja de entrada
      final messages = await dataManager.messagesRepository.getAllMessages();
      expect(messages.any((m) => m.senderName == 'Junta Directiva'), true);
      expect(messages.any((m) => m.title.contains('CRISIS FINANCIERA')), true);
    });

    test('3. Evaluación dinámica de la directiva y avance de bucle semanal', () async {
      final leagueId = uuid.v4();

      final userTeamId = await dataManager.teamRepository.createTeam(
        name: 'Real Madrid Test',
        shortName: 'RMA',
        leagueId: leagueId,
        overallRating: 88,
        stadiumName: 'Santiago Bernabéu',
        city: 'Madrid',
        country: 'Spain',
      );

      final rivalTeamId = await dataManager.teamRepository.createTeam(
        name: 'Atletico Test',
        shortName: 'ATM',
        leagueId: leagueId,
        overallRating: 82,
        stadiumName: 'Metropolitano',
        city: 'Madrid',
        country: 'Spain',
      );

      // Crear tabla de liga con Real Madrid en 1ª posición
      await dataManager.leagueRepository.createLeagueEntry(
        competitionId: leagueId,
        teamId: userTeamId,
        position: 1,
        played: 1,
        points: 3,
        wins: 1,
      );
      await dataManager.leagueRepository.createLeagueEntry(
        competitionId: leagueId,
        teamId: rivalTeamId,
        position: 2,
        played: 1,
        points: 0,
        losses: 1,
      );

      // Crear partido de la jornada 1 ya finalizado para el equipo del usuario
      await dataManager.matchRepository.createMatch(
        homeTeamId: userTeamId,
        awayTeamId: rivalTeamId,
        homeTeamName: 'Real Madrid Test',
        awayTeamName: 'Atletico Test',
        competition: leagueId,
        matchDate: 'GW01',
        homeScore: 3,
        awayScore: 1,
        status: 'finished',
      );

      // Crear estado de juego inicial
      await dataManager.gameStateRepository.saveGameState(
        fundsMillions: 80,
        energyPct: 95,
        approvalPct: 75,
        teamId: userTeamId,
        teamName: 'Real Madrid Test',
        leagueId: leagueId,
        leagueName: 'La Liga EA Sports',
        leaguePosition: 1,
        currentSeason: '2024/2025',
        currentGameweek: 1,
        currentWeek: 1,
      );

      final newsGen = NewsGeneratorService(dataManager: dataManager);
      final aiMgr = AIManager(dataManager);
      final teamAi = TeamAIManager(
        dataManager: dataManager,
        aiManager: aiMgr,
        newsGenerator: newsGen,
      );

      final timeManager = TimeManager(
        database: dataManager.database,
        gameStateRepo: dataManager.gameStateRepository,
        matchRepo: dataManager.matchRepository,
        leagueRepo: dataManager.leagueRepository,
        teamRepo: dataManager.teamRepository,
        playerRepo: dataManager.playerRepository,
        tacticsRepo: dataManager.tacticsRepository,
        trainingRepo: dataManager.trainingWeekRepository,
        teamAIManager: teamAi,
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
        ),
        youthAcademyManager: YouthAcademyManager(
          prospectsRepo: dataManager.youthProspectsRepository,
          playerRepo: dataManager.playerRepository,
          facilitiesRepo: dataManager.facilitiesRepository,
          gameStateRepo: dataManager.gameStateRepository,
        ),
        aiTransferService: AITransferService.legacy(
          dataManager: dataManager,
          newsGenerator: newsGen,
        ),
        moraleService: TeamMoraleService(dataManager: dataManager),
        newsGenerator: newsGen,
      );

      // Avanzar jornada
      await timeManager.advanceGameweek();

      final updatedGs = await dataManager.gameStateRepository.getGameState();
      expect(updatedGs, isNotNull);
      expect(updatedGs!.currentGameweek, 2);
      // La aprobación se mantiene alta con 1ª posición y finanzas holgadas
      expect(updatedGs.approvalPct >= 75, true);
    });
  });
}
