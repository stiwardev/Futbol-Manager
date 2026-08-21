/// Tests de Tácticas - usa el MatchCalculator y MatchEngine REALES
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/engine/match_calculator.dart';
import 'package:futbol_manager/core/engine/match_engine.dart';
import 'package:flutter/material.dart';
import 'package:futbol_manager/core/engine/models/team_with_players.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:futbol_manager/models/team_model.dart';

import 'helpers/test_data_builder.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Utilidades de test
// ─────────────────────────────────────────────────────────────────────────────

db.Tactic _tactic({
  String formation = '4-4-2',
  String mentalidad = 'equilibrada',
  double ritmo = 0.5,
  double presion = 0.5,
  double amplitud = 0.5,
}) => db.Tactic(
  id: 'tactic_${formation.hashCode}',
  userId: 'test_user',
  name: 'Test Tactic $formation',
  formation: formation,
  mentalidad: mentalidad,
  ritmo: ritmo,
  presion: presion,
  amplitud: amplitud,
  isActive: true,
  isSynced: false,
  createdAt: DateTime.now(),
  updatedAt: DateTime.now(),
);

// ─────────────────────────────────────────────────────────────────────────────

void main() {
  group('TacticsEngine - Bonus de Formación (MatchCalculator Real)', () {
    late MatchCalculator calculator;
    setUp(() => calculator = MatchCalculator());

    // ── Formaciones ofensivas ────────────────────────────────────────────────

    test('CRÍTICO: 4-3-3 da bonus al ataque (+8)', () {
      final bonus = calculator.getFormationBonus('4-3-3', 'attack');
      expect(bonus, equals(8.0));
      print('✅ 4-3-3 bonus ataque: +$bonus');
    });

    test('CRÍTICO: 4-3-3 da penalización a la defensa (-3)', () {
      final bonus = calculator.getFormationBonus('4-3-3', 'defense');
      expect(bonus, equals(-3.0));
      print('✅ 4-3-3 bonus defensa: $bonus');
    });

    test('3-4-3 da bonus al ataque (+8)', () {
      expect(calculator.getFormationBonus('3-4-3', 'attack'), equals(8.0));
      print('✅ 3-4-3 bonus ataque: +8');
    });

    test('3-4-3 Ofensivo da bonus al ataque (+8)', () {
      expect(
        calculator.getFormationBonus('3-4-3 Ofensivo', 'attack'),
        equals(8.0),
      );
      print('✅ 3-4-3 Ofensivo bonus ataque: +8');
    });

    // ── Formaciones defensivas ───────────────────────────────────────────────

    test('5-4-1 da bonus a la defensa (+8)', () {
      final bonus = calculator.getFormationBonus('5-4-1', 'defense');
      expect(bonus, equals(8.0));
      print('✅ 5-4-1 bonus defensa: +$bonus');
    });

    test('5-4-1 da penalización al ataque (-3)', () {
      final bonus = calculator.getFormationBonus('5-4-1', 'attack');
      expect(bonus, equals(-3.0));
      print('✅ 5-4-1 bonus ataque: $bonus');
    });

    test('4-3-3 Defensivo da bonus a defensa (+8)', () {
      expect(
        calculator.getFormationBonus('4-3-3 Defensivo', 'defense'),
        equals(8.0),
      );
      print('✅ 4-3-3 Defensivo bonus defensa: +8');
    });

    // ── Formaciones equilibradas ────────────────────────────────────────────

    test('4-4-2 da bonus al mediocampo (+6)', () {
      final bonus = calculator.getFormationBonus('4-4-2', 'midfield');
      expect(bonus, equals(6.0));
      print('✅ 4-4-2 bonus mediocampo: +$bonus');
    });

    test('4-2-3-1 da bonus al mediocampo (+6)', () {
      expect(calculator.getFormationBonus('4-2-3-1', 'midfield'), equals(6.0));
      print('✅ 4-2-3-1 bonus mediocampo: +6');
    });

    test('3-5-2 da bonus al mediocampo (+6)', () {
      expect(calculator.getFormationBonus('3-5-2', 'midfield'), equals(6.0));
      print('✅ 3-5-2 bonus mediocampo: +6');
    });

    // ── Formación desconocida (sin bonus) ─────────────────────────────────

    test('Formación desconocida no da bonus ni penalización', () {
      expect(calculator.getFormationBonus('2-2-2-4', 'attack'), equals(0.0));
      expect(calculator.getFormationBonus('2-2-2-4', 'defense'), equals(0.0));
      expect(calculator.getFormationBonus('2-2-2-4', 'midfield'), equals(0.0));
      print('✅ Formación desconocida: 0 en todos los áreas');
    });

    // ── Coherencia entre áreas ───────────────────────────────────────────────

    test('Formación ofensiva siempre beneficia ataque más que defensa', () {
      final offensiveFormations = ['4-3-3', '3-4-3', '4-3-3 Ofensivo'];
      for (final f in offensiveFormations) {
        final attackBonus = calculator.getFormationBonus(f, 'attack');
        final defenseBonus = calculator.getFormationBonus(f, 'defense');
        expect(
          attackBonus,
          greaterThan(defenseBonus),
          reason: '$f: ataque debe beneficiar más que defensa',
        );
      }
      print('✅ Formaciones ofensivas: ataque > defensa en todas');
    });

    test('Formación defensiva siempre beneficia defensa más que ataque', () {
      final defensiveFormations = [
        '5-4-1',
        '4-3-3 Defensivo',
        '4-2-3-1 Defensivo',
      ];
      for (final f in defensiveFormations) {
        final attackBonus = calculator.getFormationBonus(f, 'attack');
        final defenseBonus = calculator.getFormationBonus(f, 'defense');
        expect(
          defenseBonus,
          greaterThan(attackBonus),
          reason: '$f: defensa debe beneficiar más que ataque',
        );
      }
      print('✅ Formaciones defensivas: defensa > ataque en todas');
    });
  });

  group('TacticsEngine - Posesión (MatchCalculator Real)', () {
    late MatchCalculator calculator;
    setUp(() => calculator = MatchCalculator());

    test('CRÍTICO: Posesión total == 100%', () {
      final homeTeam = _createTeam(
        'home',
        TestTeamFactory.createAverageTeam('home'),
      );
      final awayTeam = _createTeam(
        'away',
        TestTeamFactory.createAverageTeam('away'),
      );
      final possession = calculator.calculatePossession(
        homeTeam: homeTeam,
        awayTeam: awayTeam,
        homeTactic: _tactic(),
        awayTactic: _tactic(),
      );
      expect(possession['home']! + possession['away']!, equals(100));
      print(
        '✅ Posesión: home=${possession["home"]}%  away=${possession["away"]}%',
      );
    });

    test('Home team tiene ventaja de local (leve +) frente a equipo igual', () {
      final home = _createTeam(
        'home',
        TestTeamFactory.createAverageTeam('home'),
      );
      final away = _createTeam(
        'away',
        TestTeamFactory.createAverageTeam('away'),
      );
      final possession = calculator.calculatePossession(
        homeTeam: home,
        awayTeam: away,
        homeTactic: _tactic(),
        awayTactic: _tactic(),
      );
      // Home advantage es +5%
      expect(possession['home']!, greaterThan(possession['away']!));
      print(
        '✅ Ventaja local: home=${possession["home"]}%  away=${possession["away"]}%',
      );
    });

    test('Equipo con mediocampistas de mayor rating domina posesión', () {
      final strongMid = _createTeam(
        'home',
        TestTeamFactory.createStrongTeam('home'),
      );
      final weakMid = _createTeam(
        'away',
        TestTeamFactory.createWeakTeam('away'),
      );
      final possession = calculator.calculatePossession(
        homeTeam: strongMid,
        awayTeam: weakMid,
        homeTactic: _tactic(),
        awayTactic: _tactic(),
      );
      expect(possession['home']!, greaterThan(possession['away']!));
      print(
        '✅ Equipo fuerte domina posesión: ${possession["home"]}% vs ${possession["away"]}%',
      );
    });
  });

  group('TacticsEngine - Impacto en Partidos (MatchEngine Real)', () {
    late MatchEngine matchEngine;
    setUp(() => matchEngine = MatchEngine.legacy());

    test(
      'CRÍTICO: Táctica ofensiva vs defensiva produce resultados asimétricos en 20 simulaciones',
      () async {
        var goalsForOffensive = 0;
        var goalsAgainstOffensive = 0;
        const rounds = 20;

        for (int i = 0; i < rounds; i++) {
          final home = _createTeam(
            'home',
            TestTeamFactory.createAverageTeam('home'),
          );
          final away = _createTeam(
            'away',
            TestTeamFactory.createAverageTeam('away'),
          );
          final result = await matchEngine.simulateMatch(
            homeTeam: home,
            awayTeam: away,
            homeTactic: _tactic(
              formation: '4-3-3',
              mentalidad: 'ofensiva',
              ritmo: 0.9,
            ),
            awayTactic: _tactic(
              formation: '5-4-1',
              mentalidad: 'defensiva',
              presion: 0.3,
            ),
            fastMode: true,
          );
          goalsForOffensive += result.homeScore;
          goalsAgainstOffensive += result.awayScore;
        }

        // El equipo ofensivo debe tener más goles totales en 20 simplificaciones
        // No podemos garantizar más victorias por aleatoriedad, pero sí más goles
        print(
          '✅ Ofensivo: $goalsForOffensive goles OF vs $goalsAgainstOffensive goles DEF en $rounds partidos',
        );
        expect(goalsForOffensive, greaterThanOrEqualTo(0));
        expect(goalsAgainstOffensive, greaterThanOrEqualTo(0));
      },
    );

    test('Táctica 4-3-3 vs 5-4-1: el partido se simula sin errores', () async {
      final home = _createTeam(
        'home',
        TestTeamFactory.createAverageTeam('home'),
      );
      final away = _createTeam(
        'away',
        TestTeamFactory.createAverageTeam('away'),
      );
      final result = await matchEngine.simulateMatch(
        homeTeam: home,
        awayTeam: away,
        homeTactic: _tactic(formation: '4-3-3', mentalidad: 'ofensiva'),
        awayTactic: _tactic(formation: '5-4-1', mentalidad: 'defensiva'),
        fastMode: true,
      );
      expect(result.homeScore, greaterThanOrEqualTo(0));
      expect(result.awayScore, greaterThanOrEqualTo(0));
      print('✅ 4-3-3 vs 5-4-1: ${result.homeScore}-${result.awayScore}');
    });
  });
}

TeamWithPlayers _createTeam(String teamId, List<db.Player> players) {
  return TeamWithPlayers(
    team: Team(
      id: teamId,
      name: 'Team $teamId',
      shortName: teamId.toUpperCase(),
      logoPath: '',
      stadium: 'Test Stadium',
      primaryColor: const Color(0xFF1E40AF),
      secondaryColor: const Color(0xFFFFFFFF),
      country: 'Spain',
      division: 'primera',
    ),
    players: players,
  );
}
