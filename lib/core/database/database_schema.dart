import 'package:drift/drift.dart';

/// Tabla de Ligas
class Leagues extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get shortName => text().withLength(min: 1, max: 50)();
  TextColumn get country => text().withLength(min: 1, max: 50)();
  IntColumn get level =>
      integer()(); // 1 = primera división, 2 = segunda división
  TextColumn get season => text().withLength(min: 1, max: 20)();
  IntColumn get numberOfTeams => integer()();
}

/// Tabla de Equipos
class Teams extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get leagueId => integer().references(Leagues, #id)();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get shortName => text().withLength(min: 1, max: 50)();
  TextColumn get city => text().withLength(min: 1, max: 100)();
  TextColumn get stadium => text().withLength(min: 1, max: 100)();
  IntColumn get foundedYear => integer()();
  TextColumn get colors => text()(); // JSON array como string
}

/// Tabla de Jugadores
class Players extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get teamId => integer().references(Teams, #id)();
  TextColumn get firstName => text().withLength(min: 1, max: 100)();
  TextColumn get lastName => text().withLength(min: 1, max: 100)();
  IntColumn get age => integer()();
  TextColumn get nationality => text().withLength(min: 1, max: 50)();
  TextColumn get position => text().withLength(
    min: 2,
    max: 10,
  )(); // GK, CB, LB, RB, CDM, CM, CAM, LW, RW, ST
  IntColumn get overallRating => integer()();
  IntColumn get potential => integer()();
  IntColumn get marketValue => integer()(); // En euros
  IntColumn get salary => integer()(); // Salario semanal en euros

  // Atributos adicionales para gameplay futuro
  IntColumn get morale => integer().withDefault(const Constant(75))();
  IntColumn get fitness => integer().withDefault(const Constant(100))();
  BoolColumn get isInjured => boolean().withDefault(const Constant(false))();
  IntColumn get injuryDaysRemaining =>
      integer().withDefault(const Constant(0))();
}

/// Tabla de Partidas Guardadas
class SaveGames extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get saveName => text().withLength(min: 1, max: 100)();
  IntColumn get userTeamId => integer().nullable().references(Teams, #id)();
  DateTimeColumn get currentDate => dateTime()();
  TextColumn get currentSeason => text().withLength(min: 1, max: 20)();
  IntColumn get budget => integer().withDefault(const Constant(10000000))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get lastPlayedAt =>
      dateTime().withDefault(currentDateAndTime)();
  BoolColumn get isActive => boolean().withDefault(const Constant(false))();
}

/// Tabla de Contratos de Jugadores
class Contracts extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get playerId => integer().references(Players, #id)();
  IntColumn get teamId => integer().references(Teams, #id)();
  IntColumn get saveGameId => integer().references(SaveGames, #id)();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get endDate => dateTime()();
  IntColumn get weeklySalary => integer()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

/// Tabla de Partidos (para historial y simulación)
class Matches extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get saveGameId => integer().references(SaveGames, #id)();
  IntColumn get homeTeamId => integer().references(Teams, #id)();
  IntColumn get awayTeamId => integer().references(Teams, #id)();
  DateTimeColumn get matchDate => dateTime()();
  IntColumn get homeScore => integer().nullable()();
  IntColumn get awayScore => integer().nullable()();
  BoolColumn get isPlayed => boolean().withDefault(const Constant(false))();
  TextColumn get competition => text()(); // "League", "Cup", etc.
  IntColumn get weekNumber => integer().nullable()();
}

/// Tabla de Transferencias (historial de movimientos)
class Transfers extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get saveGameId => integer().references(SaveGames, #id)();
  IntColumn get playerId => integer().references(Players, #id)();
  IntColumn get fromTeamId => integer().nullable().references(Teams, #id)();
  IntColumn get toTeamId => integer().references(Teams, #id)();
  DateTimeColumn get transferDate => dateTime()();
  IntColumn get transferFee => integer()(); // 0 para free agents
  TextColumn get transferType => text()(); // "Signing", "Sale", "Loan", "Free"
}

/// Tabla de Estadísticas de Jugadores por temporada
class PlayerSeasonStats extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get saveGameId => integer().references(SaveGames, #id)();
  IntColumn get playerId => integer().references(Players, #id)();
  TextColumn get season => text().withLength(min: 1, max: 20)();
  IntColumn get appearances => integer().withDefault(const Constant(0))();
  IntColumn get goals => integer().withDefault(const Constant(0))();
  IntColumn get assists => integer().withDefault(const Constant(0))();
  IntColumn get yellowCards => integer().withDefault(const Constant(0))();
  IntColumn get redCards => integer().withDefault(const Constant(0))();
  IntColumn get minutesPlayed => integer().withDefault(const Constant(0))();
  RealColumn get averageRating => real().withDefault(const Constant(0.0))();
}
