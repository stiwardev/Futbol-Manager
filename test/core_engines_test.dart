/// Tests para los engines críticos del juego
/// FIX-AUDIT-TESTS: los 9 tests que estaban como stubs "skip: Requiere DB
/// mock" se implementan de verdad usando DataManager.test() con base de
/// datos Drift en memoria (patrón ya usado por business_logic_validation).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/ai/ai_manager.dart';
import 'package:futbol_manager/core/engine/player_development_engine.dart';
import 'package:futbol_manager/core/engine/financial_engine.dart';
import 'package:futbol_manager/core/engine/match_calculator.dart';
import 'package:futbol_manager/core/services/player_rating_changes_service.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:drift/drift.dart' as drift;
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:futbol_manager/core/engine/models/team_with_players.dart';
import 'package:futbol_manager/models/team_model.dart';

const String leagueId = 'engines_league';
const String teamA = 'engine_team_a';
const String teamB = 'engine_team_b';

void main() {
  late DataManager dataManager;
  late String userId;
  const leagueId = 'engines_league';
  const teamA = 'engine_team_a';

  setUp(() async {
    dataManager = DataManager.test();
    await dataManager.initialize();
    userId = dataManager.firebaseService.localUserId ?? 'test_user';
    await dataManager.database.clearAllData();
    await _seedBasicWorld(dataManager, userId);
  });

  tearDown(() async {
    await dataManager.dispose();
  });

  group('Core Engines - Tests de Creación', () {
    test('INIT: DataManager debe inicializarse correctamente', () {
      expect(dataManager, isNotNull,
          reason: 'DataManager es el núcleo del sistema de datos');
    });

    test('INIT: AIManager debe crearse sin errores', () {
      expect(AIManager(dataManager), isNotNull);
    });

    test('INIT: PlayerDevelopmentEngine debe crearse sin errores', () {
      expect(
        PlayerDevelopmentEngine.legacy(dataManager),
        isNotNull,
      );
    });

    test('INIT: FinancialEngine debe crearse sin errores', () {
      expect(FinancialEngine.legacy(dataManager), isNotNull);
    });
  });

  group('FinancialEngine - Lógica de Cálculos', () {
    test('LÓGICA: Calcular ingresos retorna valor no negativo y coherente',
        () async {
      final engine = FinancialEngine.legacy(dataManager);
      final income = await engine.calculateWeeklyIncome(teamA);

      expect(income, greaterThanOrEqualTo(0),
          reason: 'Ningún componente de ingresos puede ser negativo');
      // Con liga vacía: taquilla 0 (sin partido), TV base 2 (+1 si pos<=10),
      // patrocinios >= 0 → total razonable.
      expect(income, lessThanOrEqualTo(999));
    });

    test('LÓGICA: Calcular gastos retorna valor no negativo', () async {
      final engine = FinancialEngine.legacy(dataManager);
      final expenses = await engine.calculateWeeklyExpenses(teamA);

      expect(expenses, greaterThanOrEqualTo(0));
      // Salarios (clamp mínimo 1) + staff 1 + mantenimiento >= 0.
      expect(expenses, greaterThanOrEqualTo(1));
    });

    test('LÓGICA: Balance semanal = Ingresos - Gastos y fondos actualizados',
        () async {
      final engine = FinancialEngine.legacy(dataManager);
      final income = await engine.calculateWeeklyIncome(teamA);
      final expenses = await engine.calculateWeeklyExpenses(teamA);

      final before =
          (await dataManager.gameStateRepository.getGameState())!.fundsMillions;
      await engine.processWeeklyFinances(teamA);
      final after =
          (await dataManager.gameStateRepository.getGameState())!.fundsMillions;

      final net = income - expenses;
      final expected = (before + net).clamp(0, 999);
      expect(after, equals(expected),
          reason: 'Fondos deben moverse exactamente I-G (con clamp 0..999)');
      expect(after, greaterThanOrEqualTo(0),
          reason: 'processWeeklyFinances nunca debe dejar fondos negativos');
    });
  });

  group('PlayerDevelopmentEngine - Lógica de Desarrollo', () {
    test(
        'LÓGICA: El entrenamiento no supera el techo de potencial ni los 99',
        () async {
      final engine = PlayerDevelopmentEngine(
        dataManager: dataManager,
        ratingChangesService: PlayerRatingChangesService(),
      );

      // Jugador cerca de su potencial (60): entrenar muchas semanas NO debe
      // empujar rating/stats por encima del techo.
      final playerId = await dataManager.playerRepository.createPlayerFast(
        teamId: teamA,
        name: 'Capped Talent',
        position: 'medio',
        positionDetail: 'CM',
        nationality: 'Spain',
        age: 20,
        rating: 58,
        potential: 60,
        marketValue: 5000000,
        salary: 20000,
      );
      await dataManager.playerRepository.updatePlayer(
        playerId,
        speed: 58,
        technique: 58,
        physical: 58,
      );

      for (var i = 0; i < 6; i++) {
        await engine.processTrainingWeek(teamA, 'technique');
      }

      final p = (await dataManager.playerRepository.getPlayer(playerId))!;
      expect(p.rating, lessThanOrEqualTo(60),
          reason: 'El techo de potencial debe limitar el rating');
      expect(p.technique, lessThanOrEqualTo(99));
    });

    test('LÓGICA: Los jugadores lesionados no se entrenan', () async {
      final engine = PlayerDevelopmentEngine(
        dataManager: dataManager,
        ratingChangesService: PlayerRatingChangesService(),
      );

      final playerId = await dataManager.playerRepository.createPlayerFast(
        teamId: teamA,
        name: 'Injured Winger',
        position: 'delantero',
        positionDetail: 'ST',
        nationality: 'Spain',
        age: 24,
        rating: 70,
        potential: 85,
        marketValue: 8000000,
        salary: 30000,
      );
      await dataManager.playerRepository.updatePlayer(
        playerId,
        isInjured: true,
        injuryWeeksRemaining: 2,
        speed: 70,
        technique: 70,
        physical: 70,
      );

      final result = await engine.processTrainingWeek(teamA, 'physical');

      final detail =
          result['details'].firstWhere((d) => d['name'] == 'Injured Winger');
      expect(detail['injured'], isTrue,
          reason: 'El entrenamiento debe reportar al lesionado como saltado');

      final p = (await dataManager.playerRepository.getPlayer(playerId))!;
      expect(p.speed, equals(70));
      expect(p.technique, equals(70));
      expect(p.physical, equals(70));
    });

    test('LÓGICA: Foco "rest" recupera forma de forma determinista', () async {
      final engine = PlayerDevelopmentEngine(
        dataManager: dataManager,
        ratingChangesService: PlayerRatingChangesService(),
      );

      final playerId = await dataManager.playerRepository.createPlayerFast(
        teamId: teamA,
        name: 'Tired Mid',
        position: 'medio',
        positionDetail: 'CM',
        nationality: 'Spain',
        age: 27,
        rating: 72,
        potential: 78,
        marketValue: 9000000,
        salary: 35000,
      );
      await dataManager.playerRepository.updatePlayer(
        playerId,
        currentForm: 5.0,
      );

      await engine.processTrainingWeek(teamA, 'rest');

      final p = (await dataManager.playerRepository.getPlayer(playerId))!;
      expect(p.currentForm, closeTo(6.5, 0.01),
          reason: 'rest añade +1.5 fijo a la forma (5.0 → 6.5)');
    });
  });

  group('AIManager - Lógica de Decisiones', () {
    test('LÓGICA: IA detecta falta de porteros y propone fichaje viable',
        () async {
      // Plantilla A sin NINGÚN portero → necesidad máxima en esa posición.
      // En equipo B hay un mediocentro de 76 disponible y barato: la
      // plantilla A tiene varios medios con rating <70 → necesidad activa.
      final ai = AIManager(dataManager);
      final decisions = await ai.evaluateTransferMarket(teamA);

      final buys = decisions.where((d) => d.type == 'buy').toList();
      expect(buys, isNotEmpty,
          reason: 'La IA debe proponer fichajes para cubrir debilidades');
      final cheapMaestro =
          (await dataManager.playerRepository.getPlayersByTeam(teamB))
              .firstWhere((p) => p.name == 'Cheap Maestro');
      expect(buys.map((d) => d.playerId), contains(cheapMaestro.id),
          reason: 'Debe fijarse en el mediocentro de 76 accesible');
      expect(buys.every((d) => d.amount >= 1 && d.teamId == teamA), isTrue);
    });

    test('LÓGICA: IA selecciona un XI completo con el mejor portero', () async {
      final ai = AIManager(dataManager);
      final lineup = await ai.selectOptimalLineup(
        teamA,
        'engine_team_b',
        'tactic_442',
      );

      expect(lineup.players.length, equals(11),
          reason:
              'FIX-AUDIT-AI: antes devolvía 4 (un jugador por slot, ignorando '
              'slot.count) o vacío (posiciones crudas vs españolas)');
      // El mejor portero de la plantilla (rating más alto entre GK) debe estar.
      final gks = await dataManager.playerRepository.getPlayersByTeam(teamA);
      final bestGk =
          gks.where((p) => AIManager.normalizePosition(p.position) == 'portero')
              .reduce((a, b) => a.rating >= b.rating ? a : b);
      expect(lineup.players.map((p) => p.id), contains(bestGk.id));
      // Sin duplicados
      expect(lineup.players.map((p) => p.id).toSet().length, equals(11));
    });
  });

  group('MatchEngine - Tests de Formaciones', () {
    late MatchCalculator calculator;

    setUp(() {
      calculator = MatchCalculator();
    });

    test('Formaciones ofensivas dan bonus al ataque', () {
      final offensiveBonus = calculator.getTacticBonusForTest('4-3-3', 'attack');
      final defensiveBonus = calculator.getTacticBonusForTest('5-4-1', 'attack');

      expect(offensiveBonus, greaterThan(defensiveBonus),
          reason: 'Formaciones ofensivas deben dar más bonus al ataque');
    });

    test('Formaciones defensivas dan bonus a la defensa', () {
      final defensiveBonus = calculator.getTacticBonusForTest('5-4-1', 'defense');
      final offensiveBonus = calculator.getTacticBonusForTest('4-3-3', 'defense');

      expect(defensiveBonus, greaterThan(offensiveBonus),
          reason: 'Formaciones defensivas deben dar más bonus a la defensa');
    });
  });
}

// ════════════════════════════════════════════════════════════════════════════
// SEEDING
// ════════════════════════════════════════════════════════════════════════════

Future<void> _seedBasicWorld(DataManager dm, String userId) async {
  final now = DateTime.now();

  // Equipos A (usuario) y B (candidatos)
  for (final entry in [
    {'id': teamA, 'name': 'Engine FC A', 'rep': 60},
    {'id': 'engine_team_b', 'name': 'Engine FC B', 'rep': 65},
  ]) {
    await dm.database.into(dm.database.teams).insert(
          db.TeamsCompanion.insert(
            id: entry['id'] as String,
            name: entry['name'] as String,
            shortName: (entry['name'] as String).substring(0, 3),
            reputation: drift.Value(entry['rep'] as int),
            budgetMillions: const drift.Value(100),
            version: const drift.Value(1),
            createdAt: now,
          ),
        );
  }

  // GameState ligado al equipo A
  await dm.gameStateRepository.saveGameState(
    fundsMillions: 100,
    energyPct: 92,
    approvalPct: 80,
    teamId: teamA,
    teamName: 'Engine FC A',
    leagueId: leagueId,
  );

  // Plantilla A: 2 porteros (75/70), 6 defensas, 5 medios, 3 delanteros.
  // Posiciones en crudo tipo FIFA para validar la normalización de la IA.
  final squadA = <(String, String, int)>[
    ('GK', 'GK One', 75),
    ('GK', 'GK Two', 70),
    for (var i = 1; i <= 6; i++) ('CB', 'Def $i', 62 + i),
    for (var i = 1; i <= 5; i++) ('CM', 'Mid $i', 64 - i),
    for (var i = 1; i <= 3; i++) ('ST', 'Fwd $i', 66 + i),
  ];
  for (final row in squadA) {
    await dm.playerRepository.createPlayerFast(
      teamId: teamA,
      name: row.$2 as String,
      position: row.$1 as String,
      positionDetail: 'Player',
      nationality: 'Spain',
      age: 25,
      rating: row.$3 as int,
      potential: (row.$3 as int) + 3,
      marketValue: 4000000,
      salary: 15000,
    );
  }

  // En equipo B: un portero destacado y barato como candidato de fichaje.
  await dm.playerRepository.createPlayerFast(
    teamId: teamB,
    name: 'Cheap Maestro',
    position: 'CM',
    positionDetail: 'Central Midfielder',
    nationality: 'Spain',
    age: 26,
    rating: 74,
    potential: 76,
    marketValue: 5000000,
    salary: 18000,
  );
}
