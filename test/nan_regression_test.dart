/// ═══════════════════════════════════════════════════════════════════════════
/// NaN REGRESSION TESTS - Futbol Manager
/// ═══════════════════════════════════════════════════════════════════════════
///
/// Cubre los sitios de división por cero del informe de bugs (#19 y bajos):
///   - MatchCalculator.calculatePossession (denominador total)
///   - MatchCalculator.calculateGoalProbability (attack + defense)
/// Con datos corruptos (ratings 0) o plantillas vacías, `.round()` sobre NaN
/// lanza UnsupportedError en plena simulación.
/// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/engine/match_calculator.dart';
import 'package:futbol_manager/core/engine/models/team_with_players.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:futbol_manager/models/team_model.dart';

import 'helpers/test_data_builder.dart';

TeamWithPlayers _makeTeam(
  String teamId,
  String name,
  List<db.Player> players,
) {
  final model = Team(
    id: teamId,
    name: name,
    shortName: name.substring(0, 3).toUpperCase(),
    logoPath: '',
    stadium: 'Test Stadium',
    primaryColor: const Color(0xFF1E40AF),
    secondaryColor: const Color(0xFFFFFFFF),
    country: 'Test',
    division: 'primera',
  );
  return TeamWithPlayers(team: model, players: players);
}

db.Tactic _makeTactic(String id) {
  final now = DateTime.now();
  return db.Tactic(
    id: id,
    userId: 'test_user',
    name: 'Test Tactic',
    formation: '4-3-3',
    mentalidad: 'equilibrada',
    presion: 0.5,
    ritmo: 0.5,
    amplitud: 0.5,
    isActive: true,
    isSynced: false,
    createdAt: now,
    updatedAt: now,
  );
}

List<db.Player> _corruptedSquad(String prefix) {
  // Datos "corruptos": todos los ratings en 0.
  return [
    TestPlayerBuilder().withId('${prefix}_gk').withName('GK Zero')
        .withPosition('portero', 'Por').withRating(0).buildDb(),
    TestPlayerBuilder().withId('${prefix}_df').withName('DF Zero')
        .withPosition('defensa', 'Cen').withRating(0).buildDb(),
    TestPlayerBuilder().withId('${prefix}_mf').withName('MF Zero')
        .withPosition('medio', 'MC').withRating(0).buildDb(),
    TestPlayerBuilder().withId('${prefix}_fw').withName('FW Zero')
        .withPosition('delantero', 'DC').withRating(0).buildDb(),
  ];
}

void main() {
  late MatchCalculator calculator;

  setUp(() {
    calculator = MatchCalculator();
  });

  group('🧮 Regresión NaN - divisiones por cero', () {
    test(
      'posesión no lanza ni produce valores inválidos con ratings en 0',
      () {
        final home = _makeTeam('home', 'Home FC', _corruptedSquad('h'));
        final away = _makeTeam('away', 'Away FC', _corruptedSquad('a'));

        final possession = calculator.calculatePossession(
          homeTeam: home,
          awayTeam: away,
          homeTactic: _makeTactic('t1'),
          awayTactic: _makeTactic('t2'),
        );

        expect(possession['home']! + possession['away']!, equals(100));
      },
    );

    test(
      'posesión funciona con plantillas completamente vacías',
      () {
        final home = _makeTeam('home', 'Home FC', []);
        final away = _makeTeam('away', 'Away FC', []);

        final possession = calculator.calculatePossession(
          homeTeam: home,
          awayTeam: away,
          homeTactic: _makeTactic('t1'),
          awayTactic: _makeTactic('t2'),
        );

        expect(possession['home']! + possession['away']!, equals(100));
      },
    );

    test(
      'probabilidad de gol es finita y acotada con ratings en 0',
      () {
        final attack = _makeTeam('att', 'Attack FC', _corruptedSquad('at'));
        final defense = _makeTeam('def', 'Defense FC', _corruptedSquad('df'));

        final prob = calculator.calculateGoalProbability(
          attackingTeam: attack,
          defendingTeam: defense,
          attackingTactic: _makeTactic('t1'),
          defendingTactic: _makeTactic('t2'),
          momentum: 0.5,
          isHome: true,
        );

        expect(prob.isNaN, isFalse);
        expect(prob.isInfinite, isFalse);
        expect(prob, inInclusiveRange(0.0, 1.0));
      },
    );

    test(
      'probabilidad de gol es finita y acotada con plantillas vacías',
      () {
        final attack = _makeTeam('att', 'Attack FC', []);
        final defense = _makeTeam('def', 'Defense FC', []);

        final prob = calculator.calculateGoalProbability(
          attackingTeam: attack,
          defendingTeam: defense,
          attackingTactic: _makeTactic('t1'),
          defendingTactic: _makeTactic('t2'),
          momentum: 0.5,
          isHome: false,
        );

        expect(prob.isNaN, isFalse);
        expect(prob.isInfinite, isFalse);
        expect(prob, inInclusiveRange(0.0, 1.0));
      },
    );
  });
}
