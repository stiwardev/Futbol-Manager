import 'package:drift/drift.dart';
import 'connection/connection_stub.dart'
    if (dart.library.js_interop) 'connection/connection_web.dart'
    if (dart.library.ffi) 'connection/connection_native.dart';

part 'database.g.dart';

// ── Players ───────────────────────────────────────────────────────────────────

class Players extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get imagePath => text().nullable()();
  TextColumn get nationality => text().nullable()();
  TextColumn get position => text()();
  TextColumn get positionDetail => text().nullable()();
  TextColumn get teamId => text().references(Teams, #id)(); // FK → Teams
  TextColumn get userId => text().nullable()();
  IntColumn get salary => integer()();
  IntColumn get rating => integer()();
  IntColumn get age => integer()();
  IntColumn get marketValue => integer()();
  RealColumn get currentForm => real().withDefault(const Constant(7.0))();
  IntColumn get potential => integer().nullable()();
  IntColumn get morale => integer().nullable()();
  BoolColumn get isHot => boolean().withDefault(const Constant(false))();
  BoolColumn get isFavourite => boolean().withDefault(const Constant(false))();
  BoolColumn get isYoungPlayer =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get isInjured => boolean().withDefault(const Constant(false))();
  TextColumn get injuryType => text().nullable()();
  IntColumn get injuryWeeksRemaining => integer().nullable()();
  IntColumn get fitnessLevel => integer().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  BoolColumn get isGrayscale => boolean().withDefault(const Constant(false))();
  TextColumn get transferStatus => text().nullable()();
  IntColumn get releaseClause => integer().nullable()();
  TextColumn get contractEndDate => text().nullable()();
  IntColumn get contractYearsRemaining => integer().nullable()();
  IntColumn get yearsAtClub => integer().nullable()();
  TextColumn get birthDate => text().nullable()();
  IntColumn get heightCm => integer().nullable()();
  IntColumn get weightKg => integer().nullable()();
  IntColumn get goals => integer().withDefault(const Constant(0))();
  IntColumn get assists => integer().withDefault(const Constant(0))();
  IntColumn get appearances => integer().withDefault(const Constant(0))();
  IntColumn get pace => integer().nullable()();
  IntColumn get shooting => integer().nullable()();
  IntColumn get passing => integer().nullable()();
  IntColumn get dribbling => integer().nullable()();
  IntColumn get defending => integer().nullable()();
  IntColumn get physical => integer().nullable()();
  IntColumn get speed => integer().nullable()();
  IntColumn get stamina => integer().nullable()();
  IntColumn get strength => integer().nullable()();
  IntColumn get aggression => integer().nullable()();
  IntColumn get acceleration => integer().nullable()();
  IntColumn get ballControl => integer().nullable()();
  IntColumn get finishing => integer().nullable()();
  IntColumn get crossing => integer().nullable()();
  IntColumn get heading => integer().nullable()();
  IntColumn get longPassing => integer().nullable()();
  IntColumn get shortPassing => integer().nullable()();
  IntColumn get technique => integer().nullable()();
  IntColumn get positioning => integer().nullable()();
  IntColumn get composure => integer().nullable()();
  IntColumn get vision => integer().nullable()();
  IntColumn get tackling => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()(); // ✅ Soft Delete
  BoolColumn get isActive =>
      boolean().withDefault(const Constant(true))(); // ✅ Soft Delete flag

  @override
  Set<Column> get primaryKey => {id};
}

// ── Teams ─────────────────────────────────────────────────────────────────────

class Teams extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get shortName => text()();
  TextColumn get badgeUrl => text().nullable()();
  TextColumn get leagueId => text().nullable()();
  TextColumn get city => text().nullable()();
  TextColumn get country => text().nullable()();
  TextColumn get stadiumName => text().nullable()();
  IntColumn get overallRating => integer().nullable()();
  IntColumn get reputation => integer().withDefault(const Constant(50))();
  IntColumn get budgetMillions => integer().withDefault(const Constant(50))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()(); // ✅ Soft Delete
  BoolColumn get isActive =>
      boolean().withDefault(const Constant(true))(); // ✅ Soft Delete flag

  @override
  Set<Column> get primaryKey => {id};
}

// ── GameStates ────────────────────────────────────────────────────────────────

class GameStates extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  IntColumn get fundsMillions => integer()();
  IntColumn get energyPct => integer().withDefault(const Constant(92))();
  IntColumn get approvalPct => integer().withDefault(const Constant(88))();
  TextColumn get currentSeason => text().nullable()();
  IntColumn get currentWeek => integer().withDefault(const Constant(1))();
  IntColumn get currentGameweek => integer().withDefault(const Constant(1))();
  TextColumn get teamId => text().nullable()();
  TextColumn get teamName => text().nullable()();
  TextColumn get clubBadgeUrl => text().nullable()();
  TextColumn get leagueId => text().nullable()();
  TextColumn get leagueName => text().nullable()();
  IntColumn get leaguePosition => integer().nullable()();
  IntColumn get leaguePoints => integer().nullable()();
  IntColumn get leagueWins => integer().nullable()();
  IntColumn get leagueDraws => integer().nullable()();
  IntColumn get leagueLosses => integer().nullable()();
  IntColumn get clubReputation => integer().nullable()();
  IntColumn get managerReputation => integer().nullable()();
  IntColumn get fanSatisfaction => integer().nullable()();
  TextColumn get nextMatchId => text().nullable()();
  TextColumn get nextMatchDate => text().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── TransferOffers ────────────────────────────────────────────────────────────

class TransferOffers extends Table {
  TextColumn get id => text()();
  TextColumn get playerId => text()();
  TextColumn get userId => text()();
  TextColumn get fromClubId => text().references(Teams, #id)(); // FK → Teams
  TextColumn get fromClubName => text()();
  TextColumn get toClubId =>
      text().nullable().references(Teams, #id)(); // FK → Teams (nullable)
  TextColumn get toClubName => text().nullable()();
  IntColumn get transferFee => integer()();
  IntColumn get proposedSalary => integer().nullable()();
  TextColumn get offerDate => text().nullable()();
  TextColumn get expiryDate => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get daysUntilResponse => integer().withDefault(const Constant(3))();
  TextColumn get clubResponse => text().nullable()();
  TextColumn get clubResponseDate => text().nullable()();
  TextColumn get playerResponse => text().nullable()();
  TextColumn get playerResponseDate => text().nullable()();
  IntColumn get matchesProcessed => integer().withDefault(const Constant(0))();
  IntColumn get counterOfferAmount => integer().nullable()();
  TextColumn get bonuses => text().nullable()();
  TextColumn get offerType => text().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()(); // ✅ Soft Delete
  BoolColumn get isActive =>
      boolean().withDefault(const Constant(true))(); // ✅ Soft Delete flag

  @override
  Set<Column> get primaryKey => {id};
}

// ── PlayerLoans (Préstamos) ────────────────────────────────────────────────

class PlayerLoans extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get playerId => text().references(Players, #id)(); // FK → Players
  TextColumn get fromTeamId => text().references(Teams, #id)(); // FK → Teams
  TextColumn get toTeamId => text().references(Teams, #id)(); // FK → Teams
  IntColumn get originalSalary => integer()();
  IntColumn get loanSalary => integer()();
  TextColumn get startSeason => text()();
  TextColumn get endSeason => text()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()(); // ✅ Soft Delete
  BoolColumn get isActive =>
      boolean().withDefault(const Constant(true))(); // ✅ Soft Delete flag
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

// ── Messages ──────────────────────────────────────────────────────────────────

class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get messageType => text()();
  TextColumn get title => text()();
  TextColumn get body => text()();
  TextColumn get senderName => text().nullable()();
  TextColumn get senderClubId => text().nullable()();
  TextColumn get relatedEntityId => text().nullable()();
  BoolColumn get requiresResponse =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get isRead => boolean().withDefault(const Constant(false))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  IntColumn get priority => integer().withDefault(const Constant(0))();
  IntColumn get amount => integer().nullable()();
  TextColumn get expiryDate => text().nullable()();
  TextColumn get sentDate => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── Leagues ───────────────────────────────────────────────────────────────────

class Leagues extends Table {
  TextColumn get id => text()();
  TextColumn get competitionId =>
      text().references(Competitions, #id)(); // FK → Competitions
  TextColumn get teamId => text().references(Teams, #id)(); // FK → Teams
  IntColumn get position => integer().withDefault(const Constant(1))();
  IntColumn get played => integer().withDefault(const Constant(0))();
  IntColumn get wins => integer().withDefault(const Constant(0))();
  IntColumn get draws => integer().withDefault(const Constant(0))();
  IntColumn get losses => integer().withDefault(const Constant(0))();
  IntColumn get goalsFor => integer().withDefault(const Constant(0))();
  IntColumn get goalsAgainst => integer().withDefault(const Constant(0))();
  IntColumn get points => integer().withDefault(const Constant(0))();
  IntColumn get goalDifference => integer().withDefault(const Constant(0))();
  TextColumn get form => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()(); // ✅ Soft Delete
  BoolColumn get isActive =>
      boolean().withDefault(const Constant(true))(); // ✅ Soft Delete flag

  @override
  Set<Column> get primaryKey => {id};
}

// ── Matches ───────────────────────────────────────────────────────────────────

class Matches extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get homeTeamId => text().references(Teams, #id)(); // FK → Teams
  TextColumn get awayTeamId => text().references(Teams, #id)(); // FK → Teams
  TextColumn get homeTeamName => text()();
  TextColumn get awayTeamName => text()();
  IntColumn get homeScore => integer().nullable()();
  IntColumn get awayScore => integer().nullable()();
  TextColumn get matchDate =>
      text()(); // Changed to TextColumn para almacenar "GW01", "GW02", etc.
  IntColumn get gameweek => integer().nullable()(); // Added gameweek field
  TextColumn get status => text().withDefault(const Constant('scheduled'))();
  TextColumn get competition => text().nullable()();
  IntColumn get attendance => integer().nullable()();
  BoolColumn get standingsApplied =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()(); // ✅ Soft Delete
  BoolColumn get isActive =>
      boolean().withDefault(const Constant(true))(); // ✅ Soft Delete flag

  @override
  Set<Column> get primaryKey => {id};
}

// ── MatchEvents ───────────────────────────────────────────────────────────────

class MatchEvents extends Table {
  TextColumn get id => text()();
  TextColumn get matchId => text()();
  IntColumn get minute => integer()();
  TextColumn get eventType => text()();
  TextColumn get playerId => text().nullable()();
  TextColumn get secondaryPlayerId => text().nullable()();
  TextColumn get description => text().nullable()();
  IntColumn get half => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── MatchStats ────────────────────────────────────────────────────────────────

class MatchStats extends Table {
  TextColumn get id => text()();
  TextColumn get matchId => text()();
  TextColumn get teamSide => text()();
  RealColumn get possession => real().withDefault(const Constant(50.0))();
  IntColumn get shots => integer().withDefault(const Constant(0))();
  IntColumn get shotsOnTarget => integer().withDefault(const Constant(0))();
  IntColumn get corners => integer().withDefault(const Constant(0))();
  IntColumn get fouls => integer().withDefault(const Constant(0))();
  IntColumn get yellowCards => integer().withDefault(const Constant(0))();
  IntColumn get redCards => integer().withDefault(const Constant(0))();
  IntColumn get offsides => integer().withDefault(const Constant(0))();
  IntColumn get passes => integer().withDefault(const Constant(0))();
  RealColumn get passAccuracy => real().withDefault(const Constant(75.0))();
  RealColumn get expectedGoals => real().withDefault(const Constant(0.0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── Competitions ──────────────────────────────────────────────────────────────

class Competitions extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type => text()();
  TextColumn get country => text().nullable()();
  IntColumn get tier => integer().withDefault(const Constant(1))();
  TextColumn get currentSeason => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── Contracts ─────────────────────────────────────────────────────────────────

class Contracts extends Table {
  TextColumn get id => text()();
  TextColumn get playerId => text()();
  TextColumn get userId => text()();
  IntColumn get salaryWeekly => integer()();
  IntColumn get bonusSignature => integer().nullable()();
  TextColumn get bonusPerformance => text().nullable()();
  IntColumn get durationYears => integer().withDefault(const Constant(1))();
  TextColumn get startDate => text().nullable()();
  TextColumn get endDate => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get releaseClause => integer().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── Facilities ────────────────────────────────────────────────────────────────

class Facilities extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get facilityType => text()();
  TextColumn get name => text()();
  IntColumn get level => integer().withDefault(const Constant(1))();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get capacity => integer().nullable()();
  RealColumn get efficiency => real().nullable()();
  IntColumn get upgradeCostMillions => integer().nullable()();
  IntColumn get upgradeTimeRemaining => integer().nullable()();
  TextColumn get nextLevelBenefit => text().nullable()();
  IntColumn get progressPct => integer().nullable()();
  TextColumn get progressLabel => text().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── Objectives ────────────────────────────────────────────────────────────────

class Objectives extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get objectiveType => text()();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  TextColumn get season => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get targetValue => integer().nullable()();
  IntColumn get currentValue => integer().nullable()();
  TextColumn get reward => text().nullable()();
  DateTimeColumn get deadline => dateTime().nullable()();
  IntColumn get priority => integer().withDefault(const Constant(0))();
  RealColumn get progressPct => real().withDefault(const Constant(0.0))();
  BoolColumn get rewardClaimed =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── NewsItems ─────────────────────────────────────────────────────────────────

class NewsItems extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get newsType => text()();
  TextColumn get category => text()();
  TextColumn get title => text()();
  TextColumn get body => text()();
  DateTimeColumn get publishDate => dateTime().nullable()();
  BoolColumn get isRead => boolean().withDefault(const Constant(false))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  TextColumn get imageUrl => text().nullable()();
  TextColumn get relatedEntityId => text().nullable()();
  IntColumn get priority => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── YouthProspects ────────────────────────────────────────────────────────────

class YouthProspects extends Table {
  TextColumn get id => text()();
  TextColumn get playerId => text()();
  TextColumn get userId => text()();
  IntColumn get potentialRating => integer()();
  IntColumn get currentRating => integer()();
  IntColumn get scoutRating => integer().nullable()();
  IntColumn get developmentSpeed => integer().nullable()();
  TextColumn get recruitmentSource => text().nullable()();
  IntColumn get yearsInAcademy => integer().withDefault(const Constant(0))();
  IntColumn get promotionReadyPct => integer().withDefault(const Constant(0))();

  // ── NUEVAS CARACTERÍSTICAS PROFESIONALES (como FIFA/FM) ──
  TextColumn get secondaryPosition =>
      text().nullable()(); // Posición alternativa (ej: ST->CF)
  TextColumn get targetPosition =>
      text().nullable()(); // Posición objetivo a largo plazo
  TextColumn get preferredFoot => text().nullable()(); // left, right, either
  IntColumn get height => integer().nullable()(); // Altura en cm (160-200)
  TextColumn get personality =>
      text().nullable()(); // Ambicioso, Profesional, Temperamental, etc.
  TextColumn get workRate =>
      text().nullable()(); // High/High, Med/Med, Low/High, etc.

  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── Tactics ───────────────────────────────────────────────────────────────────

class Tactics extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get name => text()();
  TextColumn get formation =>
      text().withDefault(const Constant('4-3-3'))(); // 4-3-3, 4-4-2, etc.
  TextColumn get mentalidad => text().withDefault(
    const Constant('equilibrada'),
  )(); // defensiva/equilibrada/ofensiva
  RealColumn get presion =>
      real().withDefault(const Constant(0.5))(); // 0.0 a 1.0
  RealColumn get ritmo =>
      real().withDefault(const Constant(0.5))(); // 0.0 a 1.0
  RealColumn get amplitud =>
      real().withDefault(const Constant(0.5))(); // 0.0 a 1.0
  BoolColumn get isActive => boolean().withDefault(const Constant(false))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  // TACTICS-FIX: capitán y lanzadores de balón parado (IDs separados por coma).
  TextColumn get captainId => text().nullable()();
  TextColumn get setPieceTakers => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── PlayerPositions ───────────────────────────────────────────────────────────

class PlayerPositions extends Table {
  TextColumn get id => text()();
  TextColumn get tacticId => text()();
  TextColumn get playerId => text()();
  RealColumn get positionX => real().withDefault(const Constant(0.0))();
  RealColumn get positionY => real().withDefault(const Constant(0.0))();
  TextColumn get customRole => text().nullable()();
  IntColumn get playerNumber => integer().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── Transactions ──────────────────────────────────────────────────────────────

class Transactions extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get type => text()();
  TextColumn get category => text()();
  RealColumn get amount => real()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get transactionDate => dateTime()();
  TextColumn get relatedEntityId => text().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── UserProfiles ──────────────────────────────────────────────────────────────

class UserProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get selectedTeamId => text()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── PlayerSkills ──────────────────────────────────────────────────────────────

class PlayerSkills extends Table {
  TextColumn get id => text()();
  TextColumn get playerId => text()();
  IntColumn get pace => integer().withDefault(const Constant(50))();
  IntColumn get shooting => integer().withDefault(const Constant(50))();
  IntColumn get passing => integer().withDefault(const Constant(50))();
  IntColumn get dribbling => integer().withDefault(const Constant(50))();
  IntColumn get defending => integer().withDefault(const Constant(50))();
  IntColumn get physical => integer().withDefault(const Constant(50))();
  IntColumn get acceleration => integer().withDefault(const Constant(50))();
  IntColumn get stamina => integer().withDefault(const Constant(50))();
  IntColumn get strength => integer().withDefault(const Constant(50))();
  IntColumn get aggression => integer().withDefault(const Constant(50))();
  IntColumn get ballControl => integer().withDefault(const Constant(50))();
  IntColumn get finishing => integer().withDefault(const Constant(50))();
  IntColumn get crossing => integer().withDefault(const Constant(50))();
  IntColumn get heading => integer().withDefault(const Constant(50))();
  IntColumn get longPassing => integer().withDefault(const Constant(50))();
  IntColumn get shortPassing => integer().withDefault(const Constant(50))();
  IntColumn get positioning => integer().withDefault(const Constant(50))();
  IntColumn get composure => integer().withDefault(const Constant(50))();
  IntColumn get vision => integer().withDefault(const Constant(50))();
  IntColumn get tackling => integer().withDefault(const Constant(50))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── PlayerRelationships ───────────────────────────────────────────────────────

class PlayerRelationships extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get player1Id => text()();
  TextColumn get player2Id => text()();
  TextColumn get relationshipType => text()();
  IntColumn get strength => integer().withDefault(const Constant(50))();
  TextColumn get recordDate => text().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── PlayerMorale ──────────────────────────────────────────────────────────────

@DataClassName('PlayerMoraleData')
class PlayerMorale extends Table {
  TextColumn get id => text()();
  TextColumn get playerId => text()();
  TextColumn get userId => text()();
  IntColumn get morale => integer().withDefault(const Constant(75))();
  IntColumn get confidence => integer().withDefault(const Constant(75))();
  IntColumn get contractHappiness =>
      integer().withDefault(const Constant(75))();
  IntColumn get playingTimeHappiness =>
      integer().withDefault(const Constant(75))();
  IntColumn get managerConfidence =>
      integer().withDefault(const Constant(75))();
  IntColumn get formRating => integer().withDefault(const Constant(75))();
  TextColumn get events => text().nullable()();
  TextColumn get lastUpdated => text().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── TeamMorale ────────────────────────────────────────────────────────────────

@DataClassName('TeamMoraleData')
class TeamMorale extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  IntColumn get overallMorale => integer().withDefault(const Constant(75))();
  IntColumn get chemistryCohesion =>
      integer().withDefault(const Constant(75))();
  IntColumn get trainingAtmosphere =>
      integer().withDefault(const Constant(75))();
  IntColumn get managerConfidence =>
      integer().withDefault(const Constant(75))();
  TextColumn get recordDate => text()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── TrainingDays ─────────────────────────────────────────────────────────────
class TrainingDays extends Table {
  TextColumn get id => text()();
  TextColumn get teamId => text()();
  TextColumn get userId => text()();
  DateTimeColumn get date => dateTime()();
  TextColumn get focus => text().nullable()(); // 'training' | 'rest'
  BoolColumn get applied => boolean().withDefault(const Constant(false))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── TrainingWeeks ─────────────────────────────────────────────────────────────

class TrainingWeeks extends Table {
  TextColumn get id => text()();
  TextColumn get teamId => text()();
  TextColumn get userId => text()();
  IntColumn get gameweek => integer()();
  TextColumn get trainingFocus => text().nullable()();
  BoolColumn get applied => boolean().withDefault(const Constant(false))();
  DateTimeColumn get appliedDate => dateTime().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── SeasonPlayerRatings ──────────────────────────────────────────────────────

/// Snapshot de rating por jugador al inicio de una temporada.
///
/// Se usa para poder medir objetivos del tipo "player_development" (ej. +5 OVR).
class SeasonPlayerRatings extends Table {
  TextColumn get userId => text()();
  TextColumn get season => text()();
  TextColumn get playerId => text()();
  IntColumn get baselineRating => integer()();
  // OBJ-FIX: apariciones acumuladas del jugador al iniciar la temporada.
  // Permite medir "minutos a canteranos" por temporada (current - baseline)
  // en vez de usar el total de carrera. Nullable para compatibilidad con
  // filas creadas antes de v10 (se rellena al primer uso).
  IntColumn get baselineAppearances => integer().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {userId, season, playerId};
}

// ── YouthPromotions ──────────────────────────────────────────────────────────

/// Registro de promociones de canteranos al primer equipo (OBJ-FIX).
///
/// Se inserta desde YouthAcademyManager.promoteToFirstTeam y permite medir
/// objetivos tipo "Promover N canteranos" contando promociones REALES de la
/// temporada, en lugar de contar cualquier jugador joven de la plantilla
/// (incluidos los comprados en el mercado).
class YouthPromotions extends Table {
  TextColumn get userId => text()();
  TextColumn get season => text()();
  TextColumn get playerId => text()();
  TextColumn get playerName => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {userId, season, playerId};
}

// ── PlayerPersonalities ───────────────────────────────────────────────────────

/// Personality traits for players affecting transfers, morale, and chemistry
class PlayerPersonalities extends Table {
  TextColumn get id => text()();
  TextColumn get playerId => text()();
  TextColumn get traitsJson => text()(); // JSON array of trait names
  IntColumn get ambitionLevel => integer().withDefault(const Constant(50))();
  IntColumn get loyaltyLevel => integer().withDefault(const Constant(50))();
  IntColumn get professionalismLevel =>
      integer().withDefault(const Constant(50))();
  IntColumn get temperamentLevel => integer().withDefault(const Constant(50))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── ScoutReports ──────────────────────────────────────────────────────────────

/// Scouting reports generated by teams for players
class ScoutReports extends Table {
  TextColumn get id => text()();
  TextColumn get teamId => text()();
  TextColumn get playerId => text()();
  IntColumn get scoutSkill => integer()();
  IntColumn get estimatedRating => integer()();
  IntColumn get ratingAccuracy => integer()();
  IntColumn get estimatedPotential => integer()();
  IntColumn get estimatedMarketValue => integer()();
  TextColumn get injuryRisk => text()(); // 'Low', 'Normal', 'Medium', 'High'
  TextColumn get personalityHintsJson => text().nullable()(); // JSON array
  TextColumn get strengthsJson => text().nullable()(); // JSON array
  TextColumn get weaknessesJson => text().nullable()(); // JSON array
  TextColumn get recommendation => text()(); // 'Buy', 'Monitor', 'Avoid'
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── TransferBids ──────────────────────────────────────────────────────────────

/// Transfer bidding war tracking
class TransferBids extends Table {
  TextColumn get id => text()();
  TextColumn get playerId => text()();
  TextColumn get teamId => text()();
  IntColumn get bidAmount => integer()();
  IntColumn get round => integer()();
  TextColumn get status => text()(); // 'active', 'withdrawn', 'won', 'lost'
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── SeasonHistory ─────────────────────────────────────────────────────────────

/// Historical records of league seasons
class SeasonHistory extends Table {
  TextColumn get id => text()();
  TextColumn get season => text()();
  TextColumn get leagueId => text()();
  TextColumn get championTeamId => text()();
  TextColumn get championTeamName => text()();
  IntColumn get championPoints => integer()();
  TextColumn get topScorerId => text().nullable()();
  TextColumn get topScorerName => text().nullable()();
  IntColumn get topScorerGoals => integer().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── ClubLegends ───────────────────────────────────────────────────────────────

/// Players who became club legends
class ClubLegends extends Table {
  TextColumn get id => text()();
  TextColumn get playerId => text()();
  TextColumn get playerName => text()();
  TextColumn get teamId => text()();
  TextColumn get teamName => text()();
  IntColumn get totalGoals => integer()();
  IntColumn get totalAssists => integer()();
  IntColumn get totalAppearances => integer()();
  IntColumn get yearsAtClub => integer()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── Milestones ────────────────────────────────────────────────────────────────

/// Player career milestones (100 goals, 200 appearances, etc.)
class Milestones extends Table {
  TextColumn get id => text()();
  TextColumn get playerId => text()();
  TextColumn get playerName => text()();
  TextColumn get milestoneType => text()(); // 'goals', 'appearances', 'years'
  IntColumn get milestoneValue => integer()();
  TextColumn get description => text()();
  TextColumn get achievedDate => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── Sponsorships ──────────────────────────────────────────────────────────────

/// Team sponsorship deals for seasonal income
class Sponsorships extends Table {
  TextColumn get id => text()();
  TextColumn get teamId => text()();
  TextColumn get sponsorType => text()(); // 'shirt', 'stadium', 'league'
  TextColumn get sponsorName => text()();
  IntColumn get annualIncome => integer()(); // Income in millions per year
  TextColumn get startSeason => text()();
  TextColumn get endSeason => text()();
  TextColumn get currentSeason => text().nullable()();
  IntColumn get durationYears => integer()();
  TextColumn get status => text().withDefault(
    const Constant('active'),
  )(); // 'active', 'terminated', 'expired'
  TextColumn get bonusCondition =>
      text().nullable()(); // 'Finish top 4', 'Win league', etc.
  IntColumn get bonusAmount =>
      integer().nullable()(); // Bonus in millions if condition met
  BoolColumn get bonusEarned => boolean().withDefault(const Constant(false))();
  TextColumn get userId => text().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── TicketRevenueConfigs ──────────────────────────────────────────────────────

/// Stadium ticket revenue configuration per team
class TicketRevenueConfigs extends Table {
  TextColumn get id => text()();
  TextColumn get teamId => text()();
  IntColumn get stadiumCapacity => integer()();
  IntColumn get baseTicketPrice => integer()(); // Base price in currency
  RealColumn get popularityFactor => real()(); // 0.5 to 1.5 multiplier
  RealColumn get avgAttendanceRate => real()(); // 0.0 to 1.0 (percentage)
  TextColumn get userId => text().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ── AppDatabase ───────────────────────────────────────────────────────────────

@DriftDatabase(
  tables: [
    Players,
    Teams,
    GameStates,
    TransferOffers,
    PlayerLoans,
    Messages,
    Leagues,
    Matches,
    MatchEvents,
    MatchStats,
    Competitions,
    Contracts,
    Facilities,
    Objectives,
    NewsItems,
    YouthProspects,
    Tactics,
    PlayerPositions,
    Transactions,
    UserProfiles,
    PlayerSkills,
    PlayerRelationships,
    PlayerMorale,
    TeamMorale,
    TrainingWeeks,
    TrainingDays,
    SeasonPlayerRatings,
    PlayerPersonalities,
    ScoutReports,
    TransferBids,
    SeasonHistory,
    ClubLegends,
    Milestones,
    Sponsorships,
    TicketRevenueConfigs,
    YouthPromotions,
  ],
)
class AppDatabase extends _$AppDatabase {
  // Singleton pattern para evitar múltiples instancias de la base de datos
  static AppDatabase? _instance;
  static AppDatabase? _memoryInstance;

  // Constructor privado
  AppDatabase._internal() : super(_openConnection());
  AppDatabase._memory() : super(openMemoryConnection());

  // Factory constructors públicos
  factory AppDatabase() {
    _instance ??= AppDatabase._internal();
    return _instance!;
  }

  factory AppDatabase.memory() {
    _memoryInstance ??= AppDatabase._memory();
    return _memoryInstance!;
  }

  /// Creates a completely fresh in-memory database for each test instance.
  /// Unlike [AppDatabase.memory], this does NOT use the shared singleton,
  /// so each call returns an independent connection that can be closed
  /// without affecting other test instances.
  factory AppDatabase.freshMemory() => AppDatabase._memory();

  /// Alias for [freshMemory] - used by test suite
  factory AppDatabase.test() => AppDatabase.freshMemory();

  // Método para resetear las instancias (útil para tests)
  static void resetInstances() {
    _instance?.close();
    _memoryInstance?.close();
    _instance = null;
    _memoryInstance = null;
  }

  @override
  int get schemaVersion => 10;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      // v2 introduced training weeks/days persistence.
      if (from < 2) {
        if (!await _tableExists('training_weeks')) {
          await m.createTable(trainingWeeks);
        }
        if (!await _tableExists('training_days')) {
          await m.createTable(trainingDays);
        }
      }
      // v3 introduced rewardClaimed field in objectives.
      if (from < 3) {
        await m.addColumn(objectives, objectives.rewardClaimed);
      }

      // v4 introduced season player rating baselines.
      if (from < 4) {
        if (!await _tableExists('season_player_ratings')) {
          await m.createTable(seasonPlayerRatings);
        }
      }

      // v5 introduced player loans persistence.
      if (from < 5) {
        if (!await _tableExists('player_loans')) {
          await m.createTable(playerLoans);
        }
      }

      // v6 introduced gameplay expansion systems.
      if (from < 6) {
        if (!await _tableExists('player_personalities')) {
          await m.createTable(playerPersonalities);
        }
        if (!await _tableExists('scout_reports')) {
          await m.createTable(scoutReports);
        }
        if (!await _tableExists('transfer_bids')) {
          await m.createTable(transferBids);
        }
        if (!await _tableExists('season_history')) {
          await m.createTable(seasonHistory);
        }
        if (!await _tableExists('club_legends')) {
          await m.createTable(clubLegends);
        }
        if (!await _tableExists('milestones')) {
          await m.createTable(milestones);
        }
      }

      // v7 introduced matches.gameweek (jornada para dashboard/próximo
      // partido). La columna se añadió a la definición de la tabla SIN
      // migración: una instalación existente (BD creada antes) abría con un
      // esquema que no la tenía y Drift (validateDatabaseSchema en beforeOpen)
      // lanzaba MissingGeneratedColumnInTableException → crash al arrancar.
      if (from < 7) {
        if (await _tableExists('matches') &&
            !await _columnExists('matches', 'gameweek')) {
          await m.addColumn(matches, matches.gameweek);
        }
      }

      // v8 introduced soft-delete/version columns on existing tables y las
      // tablas de sponsorships/ticket_revenue. Instalaciones creadas antes
      // de esas columnas/tablas crasheaban al abrir
      // (MissingGeneratedColumnInTableException). Migración defensiva con
      // guardas por tabla/columna (DAT-01-FIX).
      if (from < 8) {
        Future<void> addColIfMissing(
          TableInfo table,
          GeneratedColumn col,
        ) async {
          final tableName = table.actualTableName;
          if (await _tableExists(tableName) &&
              !await _columnExists(tableName, col.name)) {
            await m.addColumn(table, col);
          }
        }

        Future<void> addTableIfMissing(TableInfo table) async {
          if (!await _tableExists(table.actualTableName)) {
            await m.createTable(table);
          }
        }

        await addColIfMissing(players, players.isActive);
        await addColIfMissing(players, players.deletedAt);
        await addColIfMissing(players, players.version);
        await addColIfMissing(teams, teams.isActive);
        await addColIfMissing(teams, teams.deletedAt);
        await addColIfMissing(teams, teams.version);
        await addColIfMissing(transferOffers, transferOffers.isActive);
        await addColIfMissing(transferOffers, transferOffers.deletedAt);
        await addColIfMissing(transferOffers, transferOffers.version);
        await addColIfMissing(leagues, leagues.isActive);
        await addColIfMissing(leagues, leagues.deletedAt);
        await addColIfMissing(leagues, leagues.version);
        await addColIfMissing(matches, matches.isActive);
        await addColIfMissing(matches, matches.deletedAt);
        await addColIfMissing(matches, matches.version);
        await addColIfMissing(playerLoans, playerLoans.isActive);
        await addColIfMissing(playerLoans, playerLoans.deletedAt);
        await addColIfMissing(playerLoans, playerLoans.version);
        await addColIfMissing(gameStates, gameStates.version);
        await addColIfMissing(userProfiles, userProfiles.version);
        await addColIfMissing(youthProspects, youthProspects.preferredFoot);
        await addColIfMissing(youthProspects, youthProspects.height);
        await addTableIfMissing(sponsorships);
        await addTableIfMissing(ticketRevenueConfigs);
      }

      // v9 introduced tactics captain/set-piece takers (TACTICS-FIX).
      if (from < 9) {
        Future<void> addColIfMissingV9(
          TableInfo table,
          GeneratedColumn col,
        ) async {
          final tableName = table.actualTableName;
          if (await _tableExists(tableName) &&
              !await _columnExists(tableName, col.name)) {
            await m.addColumn(table, col);
          }
        }
        await addColIfMissingV9(tactics, tactics.captainId);
        await addColIfMissingV9(tactics, tactics.setPieceTakers);
      }

      // v10: OBJ-FIX — baselineAppearances en season_player_ratings (objetivos
      // "minutos a canteranos" por temporada) y tabla youth_promotions
      // (objetivos "promover canteranos" medidos por el evento real).
      if (from < 10) {
        if (await _tableExists('season_player_ratings') &&
            !await _columnExists('season_player_ratings', 'baseline_appearances')) {
          await m.addColumn(
            seasonPlayerRatings,
            seasonPlayerRatings.baselineAppearances,
          );
        }
        if (!await _tableExists('youth_promotions')) {
          await m.createTable(youthPromotions);
        }
      }
    },
  );

  Future<bool> _tableExists(String tableName) async {
    final rows = await customSelect(
      'SELECT name FROM sqlite_master WHERE type = \'table\' AND name = ?',
      variables: [Variable<String>(tableName)],
    ).get();
    return rows.isNotEmpty;
  }

  Future<bool> _columnExists(String tableName, String columnName) async {
    final rows = await customSelect(
      'PRAGMA table_info($tableName)',
    ).get();
    return rows.any((r) => r.data['name'] == columnName);
  }

  static QueryExecutor _openConnection() {
    return openConnection('futbol_manager_db');
  }

  // ── Players ────────────────────────────────────────────────────────────────

  Future<List<Player>> getAllPlayers() => select(players).get();

  // DAT-05-FIX: los getters por ID deben filtrar soft-deleted (isActive=false);
  // antes devolvían registros borrados que reaparecían en IA, scouts, tabla y
  // stats de carrera.
  Future<Player?> getPlayer(String id) => (select(players)
        ..where((t) => t.id.equals(id) & t.isActive.equals(true)))
      .getSingleOrNull();

  /// SYNC-FIX-1: igual que [getPlayer] pero SIN filtrar soft-deleted. La fase
  /// de descarga del sync necesita ver la fila física para decidir
  /// insert-vs-update; con el getter filtrado, un jugador borrado localmente
  /// (pero presente en cloud) re-insertaba y lanzaba UNIQUE constraint.
  Future<Player?> getPlayerIncludingDeleted(String id) =>
      (select(players)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertPlayer(PlayersCompanion player) =>
      into(players).insert(player);

  // R1-FIX: `replace()` reseteaba a default/NULL todas las columnas ausentes
  // del companion (drift 2.31.0 update.dart:102-155): cada updatePlayer
  // resucitaba jugadores soft-eliminados (isActive→true) y borraba 19
  // atributos. `write()` solo escribe los campos presentes (semántica de
  // actualización parcial que los repositorios ya intentan), con `where` por
  // clave primaria. Patrón idéntico al de updateGameState.
  Future<int> updatePlayer(PlayersCompanion player) {
    if (!player.id.present) {
      throw ArgumentError('id field is required for updating Player');
    }
    return (update(players)..where((t) => t.id.equals(player.id.value))).write(
      player,
    );
  }

  Future<int> deletePlayer(String id) =>
      (delete(players)..where((t) => t.id.equals(id))).go();

  Future<PlayerSkill?> getPlayerSkills(String playerId) => (select(
    playerSkills,
  )..where((t) => t.playerId.equals(playerId))).getSingleOrNull();

  Future<int> insertPlayerSkills(PlayerSkillsCompanion s) =>
      into(playerSkills).insert(s);

  Future<int> updatePlayerSkills(PlayerSkillsCompanion s) {
    if (!s.id.present) {
      throw ArgumentError('id field is required for updating PlayerSkills');
    }
    return (update(playerSkills)..where((t) => t.id.equals(s.id.value))).write(
      s,
    );
  }

  Future<int> deletePlayerSkills(String playerId) =>
      (delete(playerSkills)..where((t) => t.playerId.equals(playerId))).go();

  // ── Teams ──────────────────────────────────────────────────────────────────

  Future<List<Team>> getAllTeams() => select(teams).get();

  // DAT-05-FIX: filtrar soft-deleted (isActive=false) en el getter por ID.
  Future<Team?> getTeam(String id) => (select(teams)
        ..where((t) => t.id.equals(id) & t.isActive.equals(true)))
      .getSingleOrNull();

  Future<int> insertTeam(TeamsCompanion team) => into(teams).insert(team);

  Future<int> updateTeam(TeamsCompanion team) {
    if (!team.id.present) {
      throw ArgumentError('id field is required for updating Team');
    }
    return (update(teams)..where((t) => t.id.equals(team.id.value))).write(
      team,
    );
  }

  Future<int> deleteTeam(String id) =>
      (delete(teams)..where((t) => t.id.equals(id))).go();

  // ── GameStates ─────────────────────────────────────────────────────────────

  Future<GameState?> getGameState(String userId) => (select(
    gameStates,
  )..where((t) => t.userId.equals(userId))).getSingleOrNull();

  Future<int> insertGameState(GameStatesCompanion gs) =>
      into(gameStates).insert(gs);

  Future<int> updateGameState(GameStatesCompanion gs) {
    if (!gs.id.present) {
      throw ArgumentError('id field is required for updating GameState');
    }
    return (update(
      gameStates,
    )..where((t) => t.id.equals(gs.id.value))).write(gs);
  }

  // ── TransferOffers ─────────────────────────────────────────────────────────

  Future<List<TransferOffer>> getAllTransferOffers() =>
      select(transferOffers).get();

  // DAT-05-FIX: filtrar soft-deleted (isActive=false) en el getter por ID.
  Future<TransferOffer?> getTransferOffer(String id) => (select(transferOffers)
        ..where((t) => t.id.equals(id) & t.isActive.equals(true)))
      .getSingleOrNull();

  Future<int> insertTransferOffer(TransferOffersCompanion o) =>
      into(transferOffers).insert(o);

  Future<int> updateTransferOffer(TransferOffersCompanion o) {
    if (!o.id.present) {
      throw ArgumentError('id field is required for updating TransferOffer');
    }
    return (update(transferOffers)..where((t) => t.id.equals(o.id.value))).write(
      o,
    );
  }

  Future<int> deleteTransferOffer(String id) =>
      (delete(transferOffers)..where((t) => t.id.equals(id))).go();

  Future<int> updateClubResponse(
    String id,
    String response, {
    int? counterOffer,
  }) {
    return (update(transferOffers)..where((t) => t.id.equals(id))).write(
      TransferOffersCompanion(
        clubResponse: Value(response),
        counterOfferAmount: counterOffer != null
            ? Value(counterOffer)
            : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> updatePlayerResponse(String id, String response) {
    return (update(transferOffers)..where((t) => t.id.equals(id))).write(
      TransferOffersCompanion(
        playerResponse: Value(response),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> incrementMatchesProcessed(String id) {
    return customUpdate(
      'UPDATE transfer_offers SET matches_processed = matches_processed + 1,'
      ' updated_at = ? WHERE id = ?',
      variables: [Variable(DateTime.now()), Variable(id)],
    );
  }

  // ── Messages ───────────────────────────────────────────────────────────────

  Future<List<Message>> getAllMessages() => select(messages).get();

  Future<Message?> getMessage(String id) =>
      (select(messages)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertMessage(MessagesCompanion m) => into(messages).insert(m);

  Future<int> updateMessage(MessagesCompanion m) {
    if (!m.id.present) {
      throw ArgumentError('id field is required for updating Message');
    }
    return (update(messages)..where((t) => t.id.equals(m.id.value))).write(m);
  }

  Future<int> deleteMessage(String id) =>
      (delete(messages)..where((t) => t.id.equals(id))).go();

  // ── Leagues ────────────────────────────────────────────────────────────────

  Future<List<League>> getAllLeagues() => select(leagues).get();

  Future<League?> getLeague(String id) =>
      (select(leagues)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertLeague(LeaguesCompanion l) => into(leagues).insert(l);

  Future<int> updateLeague(LeaguesCompanion l) {
    if (!l.id.present) {
      throw ArgumentError('id field is required for updating League');
    }
    return (update(leagues)..where((t) => t.id.equals(l.id.value))).write(l);
  }

  Future<int> deleteLeague(String id) =>
      (delete(leagues)..where((t) => t.id.equals(id))).go();

  // ── Matches ────────────────────────────────────────────────────────────────

  // DAT-05-FIX: filtrar soft-deleted (isActive=false) en el getter por ID.
  Future<Matche?> getMatchData(String id) => (select(matches)
        ..where((t) => t.id.equals(id) & t.isActive.equals(true)))
      .getSingleOrNull();

  Future<int> insertMatch(MatchesCompanion m) => into(matches).insert(m);

  // R1-FIX: antes, `updateMatch` borraba `gameweek` (→NULL) en cada guardado
  // de resultado (por eso el dashboard mostraba siempre "Jornada 1/38") y
  // resucitaba partidos soft-eliminados. Con `write()` el gameweek se
  // conserva.
  Future<int> updateMatch(MatchesCompanion m) {
    if (!m.id.present) {
      throw ArgumentError('id field is required for updating Match');
    }
    return (update(matches)..where((t) => t.id.equals(m.id.value))).write(m);
  }

  Future<int> deleteMatch(String id) =>
      (delete(matches)..where((t) => t.id.equals(id))).go();

  Future<int> insertMatchEvent(MatchEventsCompanion e) =>
      into(matchEvents).insert(e);

  Future<int> insertMatchStats(MatchStatsCompanion s) =>
      into(matchStats).insert(s);

  // ── Competitions ───────────────────────────────────────────────────────────

  Future<Competition?> getCompetition(String id) =>
      (select(competitions)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertCompetition(CompetitionsCompanion c) =>
      into(competitions).insert(c);

  Future<int> updateCompetition(CompetitionsCompanion c) {
    if (!c.id.present) {
      throw ArgumentError('id field is required for updating Competition');
    }
    return (update(competitions)..where((t) => t.id.equals(c.id.value))).write(
      c,
    );
  }

  Future<int> deleteCompetition(String id) =>
      (delete(competitions)..where((t) => t.id.equals(id))).go();

  // ── Contracts ──────────────────────────────────────────────────────────────

  Future<Contract?> getContract(String id) =>
      (select(contracts)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertContract(ContractsCompanion c) => into(contracts).insert(c);

  Future<int> updateContract(ContractsCompanion c) {
    if (!c.id.present) {
      throw ArgumentError('id field is required for updating Contract');
    }
    return (update(contracts)..where((t) => t.id.equals(c.id.value))).write(c);
  }

  Future<int> deleteContract(String id) =>
      (delete(contracts)..where((t) => t.id.equals(id))).go();

  // ── Facilities ─────────────────────────────────────────────────────────────

  Future<Facility?> getFacility(String id) =>
      (select(facilities)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertFacility(FacilitiesCompanion f) =>
      into(facilities).insert(f);

  Future<int> updateFacility(FacilitiesCompanion f) {
    if (!f.id.present) {
      throw ArgumentError('id field is required for updating Facility');
    }
    return (update(facilities)..where((t) => t.id.equals(f.id.value))).write(f);
  }

  Future<int> deleteFacility(String id) =>
      (delete(facilities)..where((t) => t.id.equals(id))).go();

  // ── Objectives ─────────────────────────────────────────────────────────────

  Future<Objective?> getObjective(String id) =>
      (select(objectives)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertObjective(ObjectivesCompanion o) =>
      into(objectives).insert(o);

  // R1-FIX: antes, `updateObjective` reseteaba `rewardClaimed`→false en cada
  // actualización semanal → la recompensa de un objetivo se podía reclamar
  // en bucle (dinero infinito). Con `write()` el flag se conserva.
  Future<int> updateObjective(ObjectivesCompanion o) {
    if (!o.id.present) {
      throw ArgumentError('id field is required for updating Objective');
    }
    return (update(objectives)..where((t) => t.id.equals(o.id.value))).write(o);
  }

  Future<int> deleteObjective(String id) =>
      (delete(objectives)..where((t) => t.id.equals(id))).go();

  // ── News ───────────────────────────────────────────────────────────────────

  Future<NewsItem?> getNews(String id) =>
      (select(newsItems)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertNews(NewsItemsCompanion n) => into(newsItems).insert(n);

  Future<int> updateNews(NewsItemsCompanion n) {
    if (!n.id.present) {
      throw ArgumentError('id field is required for updating NewsItem');
    }
    return (update(newsItems)..where((t) => t.id.equals(n.id.value))).write(n);
  }

  Future<int> deleteNews(String id) =>
      (delete(newsItems)..where((t) => t.id.equals(id))).go();

  // ── YouthProspects ─────────────────────────────────────────────────────────

  Future<YouthProspect?> getYouthProspect(String id) =>
      (select(youthProspects)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertYouthProspect(YouthProspectsCompanion p) =>
      into(youthProspects).insert(p);

  Future<int> updateYouthProspect(YouthProspectsCompanion p) {
    if (!p.id.present) {
      throw ArgumentError('id field is required for updating YouthProspect');
    }
    return (update(youthProspects)..where((t) => t.id.equals(p.id.value))).write(
      p,
    );
  }

  Future<int> deleteYouthProspect(String id) =>
      (delete(youthProspects)..where((t) => t.id.equals(id))).go();

  // ── Tactics ────────────────────────────────────────────────────────────────

  Future<Tactic?> getTactic(String id) =>
      (select(tactics)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertTactic(TacticsCompanion t) => into(tactics).insert(t);

  Future<int> updateTactic(TacticsCompanion t) {
    if (!t.id.present) {
      throw ArgumentError('id field is required for updating Tactic');
    }
    return (update(tactics)..where((x) => x.id.equals(t.id.value))).write(t);
  }

  Future<int> deleteTactic(String id) =>
      (delete(tactics)..where((t) => t.id.equals(id))).go();

  Future<int> insertPlayerPosition(PlayerPositionsCompanion p) =>
      into(playerPositions).insert(p);

  Future<int> updatePlayerPosition(PlayerPositionsCompanion p) {
    if (!p.id.present) {
      throw ArgumentError('id field is required for updating PlayerPosition');
    }
    return (update(playerPositions)..where((t) => t.id.equals(p.id.value))).write(
      p,
    );
  }

  Future<int> deletePlayerPosition(String id) =>
      (delete(playerPositions)..where((t) => t.id.equals(id))).go();

  // ── Transactions ───────────────────────────────────────────────────────────

  Future<Transaction?> getTransaction(String id) =>
      (select(transactions)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertTransaction(TransactionsCompanion t) =>
      into(transactions).insert(t);

  Future<int> deleteTransaction(String id) =>
      (delete(transactions)..where((t) => t.id.equals(id))).go();

  // ── UserProfiles ───────────────────────────────────────────────────────────

  Future<UserProfile?> getUserProfile(String userId) => (select(
    userProfiles,
  )..where((t) => t.userId.equals(userId))).getSingleOrNull();

  Future<int> insertUserProfile(UserProfilesCompanion p) =>
      into(userProfiles).insert(p);

  // R1-FIX: antes, `updateUserProfile` reseteaba `version`→1 en cada cambio
  // (conflicto de sync indetectable). Con `write()` la versión se conserva.
  Future<int> updateUserProfile(UserProfilesCompanion p) {
    if (!p.id.present) {
      throw ArgumentError('id field is required for updating UserProfile');
    }
    return (update(userProfiles)..where((t) => t.id.equals(p.id.value))).write(
      p,
    );
  }

  // ── PlayerMorale ───────────────────────────────────────────────────────────

  Future<int> insertPlayerMorale(PlayerMoraleCompanion m) =>
      into(playerMorale).insert(m);

  Future<int> updatePlayerMorale(PlayerMoraleCompanion m) {
    if (!m.id.present) {
      throw ArgumentError('id field is required for updating PlayerMorale');
    }
    return (update(playerMorale)..where((t) => t.id.equals(m.id.value))).write(
      m,
    );
  }

  // ── TeamMorale ─────────────────────────────────────────────────────────────

  Future<int> insertTeamMorale(TeamMoraleCompanion m) =>
      into(teamMorale).insert(m);

  Future<int> updateTeamMorale(TeamMoraleCompanion m) {
    if (!m.id.present) {
      throw ArgumentError('id field is required for updating TeamMorale');
    }
    return (update(teamMorale)..where((t) => t.id.equals(m.id.value))).write(m);
  }

  // ── PlayerRelationships ────────────────────────────────────────────────────

  Future<int> insertPlayerRelationship(PlayerRelationshipsCompanion r) =>
      into(playerRelationships).insert(r);

  Future<int> updatePlayerRelationship(PlayerRelationshipsCompanion r) {
    if (!r.id.present) {
      throw ArgumentError('id field is required for updating PlayerRelationship');
    }
    return (update(
      playerRelationships,
    )..where((t) => t.id.equals(r.id.value))).write(r);
  }

  Future<int> deletePlayerRelationship(String id) =>
      (delete(playerRelationships)..where((t) => t.id.equals(id))).go();

  // ── Sync Helpers ───────────────────────────────────────────────────────────

  /// BUG25-FIX: filtra por userId. Antes devolvía jugadores de TODAS las
  /// carreras locales y el sync podía mezclar plantillas entre cuentas.
  Future<List<Player>> getUnsyncedPlayers(String userId) =>
      (select(players)
            ..where((t) => t.userId.equals(userId) & t.isSynced.equals(false)))
          .get();

  /// SYNC-FIX-3: escribe SOLO el flag isSynced. Antes releía la fila y la
  /// reescribía COMPLETA (toCompanion(true)) fuera del lock: si otro flujo
  /// (desarrollo semanal, stats de partido) actualizó al jugador entre la
  /// subida del snapshot y esta escritura, se pisaba con datos obsoletos.
  ///
  /// [snapshotUpdatedAt]: timestamp de la fila cuando se serializó para
  /// subir. Si la fila cambió después (updatedAt más nuevo), NO se marca
  /// sincronizada: quedará sucia y subirá en el próximo syncAll.
  Future<void> markPlayerSynced(String id, {DateTime? snapshotUpdatedAt}) async {
    if (snapshotUpdatedAt != null) {
      final current = await getPlayerIncludingDeleted(id);
      if (current == null) return;
      if (current.updatedAt.isAfter(snapshotUpdatedAt)) {
        return; // Cambió durante la subida → sigue sucio, se re-subirá.
      }
    }
    await (update(players)..where((t) => t.id.equals(id))).write(
      const PlayersCompanion(isSynced: Value(true)),
    );
  }

  Future<GameState?> getUnsyncedGameState(String userId) =>
      (select(gameStates)
            ..where((t) => t.userId.equals(userId) & t.isSynced.equals(false))
            ..limit(1))
          .getSingleOrNull();

  Future<void> markGameStateSynced(String id) async {
    final gs = await (select(
      gameStates,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (gs == null) return;
    await (update(gameStates)..where((t) => t.id.equals(id))).write(
      const GameStatesCompanion(isSynced: Value(true)),
    );
  }

  Future<UserProfile?> getUnsyncedUserProfile(String userId) =>
      (select(userProfiles)
            ..where((t) => t.userId.equals(userId) & t.isSynced.equals(false))
            ..limit(1))
          .getSingleOrNull();

  Future<void> markUserProfileSynced(String id) async {
    await (update(userProfiles)..where((t) => t.id.equals(id))).write(
      const UserProfilesCompanion(isSynced: Value(true)),
    );
  }

  // ── Sync Helpers (SYNC-15: tácticas, instalaciones, objetivos, transacciones)

  Future<List<Tactic>> getUnsyncedTactics(String userId) =>
      (select(tactics)
            ..where((t) => t.userId.equals(userId) & t.isSynced.equals(false)))
          .get();

  /// Todas las tácticas del usuario (para forcePushAll / backup completo).
  Future<List<Tactic>> getAllTactics(String userId) =>
      (select(tactics)..where((t) => t.userId.equals(userId))).get();

  Future<void> markTacticSynced(String id) async {
    await (update(tactics)..where((t) => t.id.equals(id))).write(
      const TacticsCompanion(isSynced: Value(true)),
    );
  }

  /// SYNC-FIX-2: marca la táctica como sucia cuando cambia su ALINEACIÓN.
  /// Antes ningún método de posiciones tocaba isSynced → las posiciones
  /// nuevas nunca subían al cloud y la fase de descarga las reemplazaba con
  /// la alineación obsoleta embebida en el doc remoto. Bump de updatedAt para
  /// que el LWW de la descarga nunca considere el doc cloud más nuevo.
  Future<void> markTacticUnsynced(String id) async {
    await (update(tactics)..where((t) => t.id.equals(id))).write(
      TacticsCompanion(isSynced: const Value(false), updatedAt: Value(DateTime.now())),
    );
  }

  Future<Tactic?> getTacticById(String id) =>
      (select(tactics)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<List<PlayerPosition>> getPlayerPositionsForTactic(String tacticId) =>
      (select(playerPositions)
            ..where((t) => t.tacticId.equals(tacticId)))
          .get();

  Future<int> deletePlayerPositionsForTactic(String tacticId) =>
      (delete(playerPositions)..where((t) => t.tacticId.equals(tacticId))).go();

  Future<List<Facility>> getUnsyncedFacilities(String userId) =>
      (select(facilities)
            ..where((t) => t.userId.equals(userId) & t.isSynced.equals(false)))
          .get();

  Future<List<Facility>> getAllFacilities(String userId) =>
      (select(facilities)..where((t) => t.userId.equals(userId))).get();

  Future<void> markFacilitySynced(String id) async {
    await (update(facilities)..where((t) => t.id.equals(id))).write(
      const FacilitiesCompanion(isSynced: Value(true)),
    );
  }

  Future<Facility?> getFacilityById(String id) =>
      (select(facilities)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<List<Objective>> getUnsyncedObjectives(String userId) =>
      (select(objectives)
            ..where((t) => t.userId.equals(userId) & t.isSynced.equals(false)))
          .get();

  Future<List<Objective>> getAllObjectives(String userId) =>
      (select(objectives)..where((t) => t.userId.equals(userId))).get();

  Future<void> markObjectiveSynced(String id) async {
    await (update(objectives)..where((t) => t.id.equals(id))).write(
      const ObjectivesCompanion(isSynced: Value(true)),
    );
  }

  Future<Objective?> getObjectiveById(String id) =>
      (select(objectives)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Las transacciones son un ledger append-only: solo interesa saber si ya
  /// existen en el cloud (no hay conflicto que resolver).
  Future<List<Transaction>> getUnsyncedTransactions(String userId) =>
      (select(transactions)
            ..where((t) => t.userId.equals(userId) & t.isSynced.equals(false)))
          .get();

  Future<List<Transaction>> getAllTransactionsForUser(String userId) =>
      (select(transactions)..where((t) => t.userId.equals(userId))).get();

  Future<void> markTransactionSynced(String id) async {
    await (update(transactions)..where((t) => t.id.equals(id))).write(
      const TransactionsCompanion(isSynced: Value(true)),
    );
  }

  Future<Transaction?> getTransactionById(String id) =>
      (select(transactions)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Stub: no SyncQueue table – returns empty list.
  Future<List<SyncQueueData>> getPendingSyncItems() async => [];

  /// Stub: no-op since there's no SyncQueue table.
  Future<void> removeSyncQueueItem(String id) async {}

  /// Stub: no-op since there's no SyncQueue table.
  Future<void> incrementSyncRetry(String id) async {}

  // ── TrainingWeeks ──────────────────────────────────────────────────────────

  Future<TrainingWeek?> getTrainingWeek(String id) =>
      (select(trainingWeeks)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertTrainingWeek(TrainingWeeksCompanion t) =>
      into(trainingWeeks).insert(t);

  Future<int> updateTrainingWeek(TrainingWeeksCompanion t) {
    if (!t.id.present) {
      throw ArgumentError('id field is required for updating TrainingWeek');
    }
    return (update(trainingWeeks)..where((x) => x.id.equals(t.id.value))).write(
      t,
    );
  }

  Future<int> deleteTrainingWeek(String id) =>
      (delete(trainingWeeks)..where((t) => t.id.equals(id))).go();

  // ── Utilities ──────────────────────────────────────────────────────────────

  Future<void> clearAllData() async {
    await delete(players).go();
    await delete(teams).go();
    await delete(gameStates).go();
    await delete(transferOffers).go();
    await delete(messages).go();
    await delete(leagues).go();
    await delete(matches).go();
    await delete(matchEvents).go();
    await delete(matchStats).go();
    await delete(competitions).go();
    await delete(contracts).go();
    await delete(facilities).go();
    await delete(objectives).go();
    await delete(newsItems).go();
    await delete(youthProspects).go();
    await delete(tactics).go();
    await delete(playerPositions).go();
    await delete(transactions).go();
    await delete(userProfiles).go();
    await delete(playerSkills).go();
    await delete(playerRelationships).go();
    await delete(playerMorale).go();
    await delete(teamMorale).go();
    await delete(trainingWeeks).go();
    await delete(trainingDays).go();
    await delete(playerLoans).go();
    await delete(seasonPlayerRatings).go();
    await delete(sponsorships).go();
    await delete(ticketRevenueConfigs).go();
    // FM2-18-FIX: las 6 tablas que clearAllData no borraba (datos residuales
    // entre partidas: leyendas, records, personalidades, informes, pujas).
    await delete(scoutReports).go();
    await delete(transferBids).go();
    await delete(playerPersonalities).go();
    await delete(seasonHistory).go();
    await delete(clubLegends).go();
    await delete(milestones).go();
    // SYNC-FIX-CLEAR: youth_promotions (v10) no se borraba → al reiniciar
    // carrera los objetivos de "promover N canteranos" contaban promociones
    // de la partida anterior (countYouthPromotions filtra solo por
    // userId+season y la temporada inicial está hardcodeada).
    await delete(youthPromotions).go();
  }
}

// ── SyncQueueData ─────────────────────────────────────────────────────────────
// Simple data class used by SyncService to represent a pending sync operation.
// (No corresponding Drift table – operations are queued in memory only.)

class SyncQueueData {
  final String id;
  final String entityType;
  final String entityId;
  final String operation;
  final String data;
  final int retryCount;

  const SyncQueueData({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.data,
    this.retryCount = 0,
  });
}

