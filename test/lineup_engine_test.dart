import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/engine/match_engine.dart';
import 'package:futbol_manager/core/engine/models/team_with_players.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:futbol_manager/models/team_model.dart';

import 'helpers/test_data_builder.dart';

TeamWithPlayers _makeTeam(String teamId, String name, List<db.Player> players) {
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

/// Plantilla de 16 (XI + 5 suplentes identificables por nombre "Sub N").
List<db.Player> _squadOf16(String prefix) {
  final players = <db.Player>[];
  var i = 0;

  db.Player make(String position, int rating, [String? name]) =>
      TestPlayerBuilder()
          .withId('${prefix}_${i++}')
          .withName(name ?? '$prefix Player $i')
          .withPosition(position, 'Det')
          .withRating(rating)
          .buildDb();

  players.add(make('portero', 80, '$prefix GK'));
  for (var d = 0; d < 4; d++) {
    players.add(make('defensa', 78 - d, '$prefix DF$d'));
  }
  for (var m = 0; m < 3; m++) {
    players.add(make('medio', 80 + m, '$prefix MF$m'));
  }
  for (var f = 0; f < 3; f++) {
    players.add(make('delantero', 82 + f, '$prefix FW$f'));
  }
  // Suplentes: quedan fuera del XI explícito.
  players.add(make('medio', 60, '$prefix Sub 1'));
  players.add(make('delantero', 60, '$prefix Sub 2'));
  players.add(make('defensa', 60, '$prefix Sub 3'));
  players.add(make('portero', 60, '$prefix Sub 4'));
  players.add(make('delantero', 60, '$prefix Sub 5'));
  return players;
}

void main() {
  group('⚽ LINEUP-FIX - el motor respeta el once inicial', () {
    test(
      'con XI explícito, ninguna jugada involucra a los suplentes',
      () async {
        const homeId = 'home_team';
        const awayId = 'away_team';
        final homeSquad = _squadOf16('H');
        final awaySquad = _squadOf16('A');

        // El motor arma los ids de eventos como '${teamId}_Nombre_Con_Guiones'.
        String eventId(String teamId, db.Player p) =>
            '${teamId}_${p.name.replaceAll(' ', '_')}';

        final homeXI = homeSquad.take(11).map((p) => p.id).toSet();
        final awayXI = awaySquad.take(11).map((p) => p.id).toSet();
        final validEventPlayerIds = {
          ...homeSquad.take(11).map((p) => eventId(homeId, p)),
          ...awaySquad.take(11).map((p) => eventId(awayId, p)),
        };

        final engine = MatchEngine.legacy(seed: 42);

        final result = await engine.simulateMatch(
          matchId: 'lineup_test_match',
          homeTeam: _makeTeam(homeId, 'Home FC', homeSquad),
          awayTeam: _makeTeam(awayId, 'Away FC', awaySquad),
          homeTactic: _makeTactic('t_home'),
          awayTactic: _makeTactic('t_away'),
          fastMode: true,
          homeStartingXI: homeXI,
          awayStartingXI: awayXI,
        );

        final eventPlayerIds = result.events
            .where((e) => e.playerId != null)
            .map((e) => e.playerId!)
            .toSet();

        expect(eventPlayerIds, isNotEmpty,
            reason: 'el partido debe generar eventos con jugadores');

        final intruders =
            eventPlayerIds.where((id) => !validEventPlayerIds.contains(id));
        expect(
          intruders,
          isEmpty,
          reason:
              'Estos jugadores NO estaban en el XI pero participaron: $intruders',
        );
      },
    );

    test(
      'sin XI explícito en plantilla de 16, el auto-XI excluye a los peores',
      () async {
        const homeId = 'home_auto';
        final homeSquad = _squadOf16('HA');
        final awaySquad = _squadOf16('AA');

        // Los suplentes (rating 60) no deberían salir en las jugadas si el
        // auto-pick funciona: su nombre contiene "Sub".
        final engine = MatchEngine.legacy(seed: 7);

        final result = await engine.simulateMatch(
          matchId: 'auto_lineup_test',
          homeTeam: _makeTeam(homeId, 'Home Auto FC', homeSquad),
          awayTeam: _makeTeam('away_auto', 'Away Auto FC', awaySquad),
          homeTactic: _makeTactic('t_h'),
          awayTactic: _makeTactic('t_a'),
          fastMode: true,
        );

        // Los suplentes (rating 60) no deberían salir en las jugadas si el
        // auto-pick funciona: su nombre contiene "Sub".
        String eventId(String teamId, db.Player p) =>
            '${teamId}_${p.name.replaceAll(' ', '_')}';

        final subEventIds = {
          ...homeSquad
              .where((p) => p.name.contains('Sub'))
              .map((p) => eventId(homeId, p)),
          ...awaySquad
              .where((p) => p.name.contains('Sub'))
              .map((p) => eventId('away_auto', p)),
        };
        final eventPlayerIds = result.events
            .where((e) => e.playerId != null)
            .map((e) => e.playerId!)
            .toSet();

        final subsInPlay = eventPlayerIds.where(subEventIds.contains);
        expect(
          subsInPlay,
          isEmpty,
          reason:
              'Los suplentes no deberían participar con un auto-XI sano: $subsInPlay',
        );
      },
    );
  });
}
