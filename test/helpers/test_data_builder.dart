/// Helpers para construir datos de prueba de manera fácil y consistente
library;

import 'package:flutter/material.dart';
import 'package:futbol_manager/models/player_model.dart';
import 'package:futbol_manager/models/team_model.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';
import 'package:futbol_manager/data/data_manager.dart';

/// Builder para crear jugadores de prueba con valores por defecto razonables
class TestPlayerBuilder {
  String _id = 'test_player_1';
  String _name = 'Test Player';
  String _teamId = 'test_team';
  String _userId = 'test_user';
  String _position = 'midfielder';
  String _positionDetail = 'CM';
  int _rating = 75;
  int _speed = 70;
  int _technique = 75;
  int _physical = 72;
  int _age = 25;
  double _salary = 50.0;
  int _morale = 80;
  int _fitnessLevel = 100;
  bool _isInjured = false;

  TestPlayerBuilder withId(String id) {
    _id = id;
    return this;
  }

  TestPlayerBuilder withName(String name) {
    _name = name;
    return this;
  }

  TestPlayerBuilder withTeam(String teamId) {
    _teamId = teamId;
    return this;
  }

  TestPlayerBuilder withUserId(String userId) {
    _userId = userId;
    return this;
  }

  TestPlayerBuilder withPosition(String position, String detail) {
    _position = position;
    _positionDetail = detail;
    return this;
  }

  TestPlayerBuilder withRating(int rating) {
    _rating = rating;
    _speed = rating - 5;
    _technique = rating;
    _physical = rating - 3;
    return this;
  }

  TestPlayerBuilder withStats({
    required int speed,
    required int technique,
    required int physical,
  }) {
    _speed = speed;
    _technique = technique;
    _physical = physical;
    return this;
  }

  TestPlayerBuilder withAge(int age) {
    _age = age;
    return this;
  }

  TestPlayerBuilder withSalary(double salary) {
    _salary = salary;
    return this;
  }

  TestPlayerBuilder withMorale(int morale) {
    _morale = morale;
    return this;
  }

  TestPlayerBuilder withFitness(int fitness) {
    _fitnessLevel = fitness;
    return this;
  }

  TestPlayerBuilder injured() {
    _isInjured = true;
    return this;
  }

  /// Construye un db.Player para usar con la base de datos
  db.Player buildDb() {
    final now = DateTime.now();
    return db.Player(
      id: _id,
      name: _name,
      imagePath: 'assets/images/players/default.png',
      nationality: 'Test Country',
      position: _position,
      positionDetail: _positionDetail,
      teamId: _teamId,
      salary: _salary.toInt(),
      rating: _rating,
      isFavourite: false,
      isHot: false,
      isInjured: _isInjured,
      isYoungPlayer: _age < 21,
      isGrayscale: false,
      speed: _speed,
      technique: _technique,
      physical: _physical,
      age: _age,
      birthDate: '${now.year - _age}-01-01',
      heightCm: 180,
      weightKg: 75,
      contractEndDate: '2027-06-30',
      contractYearsRemaining: 3,
      releaseClause: (_salary * 1000000).toInt(),
      marketValue: (_salary * 1000000).toInt(),
      transferStatus: 'not_for_sale',
      currentForm: 7.0,
      morale: _morale,
      fitnessLevel: _fitnessLevel,
      injuryWeeksRemaining: _isInjured ? 2 : 0,
      injuryType: _isInjured ? 'Muscle strain' : null,
      potential: _rating + 5,
      yearsAtClub: 2,
      appearances: 0,
      goals: 0,
      assists: 0,
      seasonGoals: 0, // SEASON-STATS-FIX (v11)
      seasonAssists: 0,
      userId: _userId,
      isSynced: false,
      createdAt: now,
      updatedAt: now,
      version: 1,
      isActive: true,
    );
  }

  /// Construye un Player del modelo para usar en lógica de negocio
  Player buildModel() {
    return Player(
      name: _name,
      imagePath: 'assets/images/players/default.png',
      nationality: '🏳️',
      position: _positionFromString(_position),
      positionDetail: _positionDetail,
      salary: _salary.toInt(),
      rating: _rating,
    );
  }

  PlayerPosition _positionFromString(String pos) {
    switch (pos) {
      case 'portero':
      case 'goalkeeper':
        return PlayerPosition.portero;
      case 'defensa':
      case 'defender':
        return PlayerPosition.defensa;
      case 'medio':
      case 'midfielder':
        return PlayerPosition.medio;
      case 'delantero':
      case 'attacker':
        return PlayerPosition.delantero;
      default:
        return PlayerPosition.medio;
    }
  }
}

/// Builder para crear equipos de prueba
class TestTeamBuilder {
  String _id = 'test_team';
  String _name = 'Test Team FC';
  String _leagueId = 'test_league';
  final String _logo = 'assets/images/teams/default.png';
  int _overallRating = 75;

  TestTeamBuilder withId(String id) {
    _id = id;
    return this;
  }

  TestTeamBuilder withName(String name) {
    _name = name;
    return this;
  }

  TestTeamBuilder withLeague(String leagueId) {
    _leagueId = leagueId;
    return this;
  }

  TestTeamBuilder withRating(int rating) {
    _overallRating = rating;
    return this;
  }

  /// Construye un db.Team
  db.Team buildDb() {
    final now = DateTime.now();
    return db.Team(
      id: _id,
      name: _name,
      shortName: _name.substring(0, 3).toUpperCase(),
      badgeUrl: _logo,
      leagueId: _leagueId,
      overallRating: _overallRating,
      reputation: _overallRating,
      budgetMillions: 50,
      stadiumName: 'Test Stadium',
      city: 'Test City',
      country: 'Test Country',
      createdAt: now,
      isActive: true, // ✅ Soft Delete flag
      version: 1,
    );
  }

  /// Construye un Team del modelo
  Team buildModel() {
    return Team(
      id: _id,
      name: _name,
      shortName: _name.substring(0, 3).toUpperCase(),
      logoPath: _logo,
      stadium: 'Test Stadium',
      primaryColor: const Color(0xFF0000FF),
      secondaryColor: const Color(0xFFFFFFFF),
      country: 'Test Country',
      division: 'primera',
    );
  }
}

/// Factory para crear equipos completos con plantillas predefinidas
class TestTeamFactory {
  /// Crea un equipo fuerte (rating ~85)
  static List<db.Player> createStrongTeam(String teamId) {
    return _createTeamWithRating(teamId, 85);
  }

  /// Crea un equipo promedio (rating ~75)
  static List<db.Player> createAverageTeam(String teamId) {
    return _createTeamWithRating(teamId, 75);
  }

  /// Crea un equipo débil (rating ~65)
  static List<db.Player> createWeakTeam(String teamId) {
    return _createTeamWithRating(teamId, 65);
  }

  /// Crea una plantilla completa con el rating especificado (23 jugadores)
  static List<db.Player> _createTeamWithRating(String teamId, int baseRating) {
    final players = <db.Player>[];

    // Porteros (3) - titular + 2 suplentes
    for (int i = 1; i <= 3; i++) {
      players.add(
        TestPlayerBuilder()
            .withId('${teamId}_gk$i')
            .withName('GK Test $i')
            .withTeam(teamId)
            .withPosition('portero', 'GK')
            .withRating(baseRating - (i - 1) * 3) // 1er GK mejor rated
            .buildDb(),
      );
    }

    // Defensas (8) - 4 titulares + 4 suplentes
    for (int i = 1; i <= 8; i++) {
      final positions = ['CB', 'CB', 'LB', 'RB', 'CB', 'CB', 'LB', 'RB'];
      players.add(
        TestPlayerBuilder()
            .withId('${teamId}_def$i')
            .withName('DEF Test $i')
            .withTeam(teamId)
            .withPosition('defensa', positions[i - 1])
            .withRating(baseRating - (i > 4 ? 5 : 0)) // Suplentes -5
            .buildDb(),
      );
    }

    // Mediocampistas (8) - 4 titulares + 4 suplentes
    for (int i = 1; i <= 8; i++) {
      final positions = ['CM', 'CM', 'LM', 'RM', 'CDM', 'CAM', 'CM', 'CM'];
      players.add(
        TestPlayerBuilder()
            .withId('${teamId}_mid$i')
            .withName('MID Test $i')
            .withTeam(teamId)
            .withPosition('medio', positions[i - 1])
            .withRating(baseRating - (i > 4 ? 5 : 0)) // Suplentes -5
            .buildDb(),
      );
    }

    // Delanteros (4) - 2 titulares + 2 suplentes
    for (int i = 1; i <= 4; i++) {
      final positions = ['ST', 'ST', 'LW', 'RW'];
      players.add(
        TestPlayerBuilder()
            .withId('${teamId}_fwd$i')
            .withName('FWD Test $i')
            .withTeam(teamId)
            .withPosition('delantero', positions[i - 1])
            .withRating(baseRating + 3 - (i > 2 ? 8 : 0)) // Suplentes -5
            .buildDb(),
      );
    }

    return players; // Total: 3 + 8 + 8 + 4 = 23 jugadores
  }

  /// Crea un equipo con jugadores lesionados para testing
  /// TODO: Implementar cuando se necesite para tests específicos
  static List<db.Player> createTeamWithInjuries(String teamId) {
    // Por ahora retorna equipo normal, implementar con valores específicos
    return _createTeamWithRating(teamId, 75);
  }

  /// Crea un equipo con jugadores de baja moral
  /// TODO: Implementar cuando se necesite para tests específicos
  static List<db.Player> createTeamWithLowMorale(String teamId) {
    return _createTeamWithRating(teamId, 75);
  }

  /// Crea un equipo con jugadores jóvenes
  /// TODO: Implementar cuando se necesite para tests específicos
  static List<db.Player> createYoungTeam(String teamId) {
    return _createTeamWithRating(teamId, 70);
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// HELPER CLASS - Métodos estáticos para tests rápidos
/// ═══════════════════════════════════════════════════════════════════════════

class TestDataBuilder {
  static const _uuid = Uuid();

  /// Crea un equipo de prueba y lo inserta en la base de datos
  static Future<db.Team> createTestTeam(
    DataManager dataManager,
    String name, {
    String? id,
    String? leagueId,
    int? budget,
    int? overall,
  }) async {
    final teamId = id ?? 'test_team_${_uuid.v4()}';
    final team = db.TeamsCompanion.insert(
      id: teamId,
      name: name,
      shortName: name
          .substring(0, name.length < 3 ? name.length : 3)
          .toUpperCase(),
      badgeUrl: drift.Value('assets/images/teams/default.png'),
      leagueId: drift.Value(leagueId ?? 'test_league'),
      overallRating: drift.Value(overall ?? 75),
      reputation: drift.Value(overall ?? 75),
      budgetMillions: drift.Value(budget ?? 50000000),
      stadiumName: drift.Value('Test Stadium'),
      city: drift.Value('Test City'),
      country: drift.Value('Test Country'),
      createdAt: DateTime.now(),
    );

    await dataManager.database.into(dataManager.database.teams).insert(team);
    final created = await dataManager.database.getTeam(teamId);
    return created!;
  }

  /// Crea un jugador de prueba y lo inserta en la base de datos
  static Future<db.Player> createTestPlayer(
    DataManager dataManager, {
    String? id,
    required String teamId,
    String? name,
    String? position,
    int? overall,
    int? age,
    int? potential,
    int? value,
    int? salary,
  }) async {
    final playerId = id ?? 'test_player_${_uuid.v4()}';
    final playerName = name ?? 'Test Player ${_uuid.v4().substring(0, 8)}';
    final pos = position ?? 'CM';
    final ovr = overall ?? 75;
    final now = DateTime.now();

    final player = db.PlayersCompanion.insert(
      id: playerId,
      name: playerName,
      imagePath: drift.Value('assets/images/players/default.png'),
      nationality: drift.Value('Test Country'),
      position: _getPositionCategory(pos),
      positionDetail: drift.Value(pos),
      teamId: teamId,
      salary: salary ?? 50000,
      rating: ovr,
      isFavourite: const drift.Value(false),
      isHot: const drift.Value(false),
      isInjured: const drift.Value(false),
      isYoungPlayer: drift.Value(age != null && age < 21),
      isGrayscale: const drift.Value(false),
      age: age ?? 25,
      birthDate: drift.Value('${now.year - (age ?? 25)}-01-01'),
      heightCm: const drift.Value(180),
      weightKg: const drift.Value(75),
      contractEndDate: drift.Value('2027-06-30'),
      contractYearsRemaining: const drift.Value(3),
      releaseClause: drift.Value(value ?? (ovr * 1000000)),
      marketValue: value ?? (ovr * 1000000),
      transferStatus: const drift.Value('not_for_sale'),
      currentForm: const drift.Value(7.0),
      morale: const drift.Value(80),
      fitnessLevel: const drift.Value(100),
      injuryWeeksRemaining: const drift.Value(0),
      potential: drift.Value(potential ?? (ovr + 5)),
      yearsAtClub: const drift.Value(2),
      appearances: const drift.Value(0),
      goals: const drift.Value(0),
      assists: const drift.Value(0),
      userId: drift.Value('test_user'),
      isSynced: const drift.Value(false),
      createdAt: now,
      updatedAt: now,
      // Atributos detallados
      pace: drift.Value(ovr - 3),
      shooting: drift.Value(ovr - 2),
      passing: drift.Value(ovr),
      dribbling: drift.Value(ovr - 1),
      defending: drift.Value(ovr - 5),
      physical: drift.Value(ovr - 2),
      positioning: drift.Value(ovr),
      finishing: drift.Value(ovr - 2),
      vision: drift.Value(ovr),
      crossing: drift.Value(ovr - 2),
      shortPassing: drift.Value(ovr + 1),
      longPassing: drift.Value(ovr - 1),
      ballControl: drift.Value(ovr),
      composure: drift.Value(ovr - 1),
      heading: drift.Value(ovr - 3),
      tackling: drift.Value(ovr - 5),
      technique: drift.Value(ovr - 1),
      speed: drift.Value(ovr - 3),
      acceleration: drift.Value(ovr - 2),
      stamina: drift.Value(ovr - 1),
      strength: drift.Value(ovr - 2),
      aggression: drift.Value(ovr - 3),
    );

    await dataManager.database
        .into(dataManager.database.players)
        .insert(player);
    final created = await dataManager.database.getPlayer(playerId);
    return created!;
  }

  static Future<db.Tactic> createTestTactic(
    DataManager dataManager,
    String teamId, {
    String? id,
    String? formation,
    String? mentalidad,
  }) async {
    final tacticId = id ?? 'test_tactic_${_uuid.v4()}';
    final now = DateTime.now();

    final tactic = db.TacticsCompanion.insert(
      id: tacticId,
      userId: 'test_user',
      name: 'Test Tactic',
      formation: drift.Value(formation ?? '4-3-3'),
      mentalidad: drift.Value(mentalidad ?? 'equilibrada'),
      presion: const drift.Value(0.5),
      ritmo: const drift.Value(0.5),
      amplitud: const drift.Value(0.5),
      isActive: const drift.Value(true),
      isSynced: const drift.Value(false),
      createdAt: now,
      updatedAt: now,
    );

    await dataManager.database
        .into(dataManager.database.tactics)
        .insert(tactic);
    final created = await dataManager.database.getTactic(tacticId);
    return created!;
  }

  static String _getPositionCategory(String positionDetail) {
    if (positionDetail == 'GK') return 'portero';
    if (['CB', 'LB', 'RB', 'LWB', 'RWB'].contains(positionDetail)) {
      return 'defensa';
    }
    if (['CM', 'CDM', 'CAM', 'LM', 'RM'].contains(positionDetail)) {
      return 'medio';
    }
    return 'delantero';
  }

  /// Convierte db.Team a Team modelo para usar con TeamWithPlayers
  static Team dbTeamToModel(db.Team dbTeam) {
    return Team(
      id: dbTeam.id,
      name: dbTeam.name,
      shortName: dbTeam.shortName,
      logoPath: dbTeam.badgeUrl ?? '',
      stadium: dbTeam.stadiumName ?? '',
      primaryColor: const Color(0xFF1E40AF), // Default blue
      secondaryColor: const Color(0xFFFFFFFF), // Default white
      country: dbTeam.country ?? '',
      division: 'primera', // Default
    );
  }
}
