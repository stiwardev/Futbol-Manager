import '../../data/local/database.dart' as db;
import '../engine/models/match_result.dart';
import '../engine/models/match_state.dart';
import '../engine/models/team_with_players.dart';
import '../ai/ai_manager.dart' show TransferDecision;

/// ============================================================================
/// SERVICE INTERFACES - CONTRACT-BASED ARCHITECTURE
///
/// These abstract classes define the contracts for major services,
/// enabling dependency injection, loose coupling, and easier testing.
/// ============================================================================

/// Contract for the match simulation engine
///
/// Responsible for simulating football matches minute-by-minute with:
/// - Team tactics and player stats
/// - Realistic match events
/// - Morale and momentum effects
abstract class MatchService {
  /// Simulate a complete match with two halves
  ///
  /// Parameters:
  /// - [matchId]: Unique match identifier
  /// - [homeTeam]: Home team with squad information
  /// - [awayTeam]: Away team with squad information
  /// - [homeTactic]: Tactical formation for home team
  /// - [awayTactic]: Tactical formation for away team
  /// - [onMinuteUpdate]: Optional callback for minute-by-minute updates (for live UI)
  /// - [onHalfTime]: Optional async callback for halftime (can wait for user action)
  /// - [onMatchEnd]: Optional callback when match completes
  /// - [onEventsBatch]: Optional callback for batch event persistence (memory optimization)
  /// - [fastMode]: If true, simulates instantly without delays
  ///
  /// Returns: Complete match result with final score and all events
  Future<MatchResult> simulateMatch({
    String? matchId,
    required TeamWithPlayers homeTeam,
    required TeamWithPlayers awayTeam,
    required db.Tactic homeTactic,
    required db.Tactic awayTactic,
    Function(MatchState)? onMinuteUpdate,
    Future<void> Function(MatchState)? onHalfTime,
    Function(MatchResult)? onMatchEnd,
    Future<void> Function(String matchId, List<dynamic>)? onEventsBatch,
    bool fastMode = false,
    Set<String>? homeStartingXI,
    Set<String>? awayStartingXI,
  });
}

/// Contract for AI-driven player transfers
///
/// Manages autonomous transfer activities for CPU teams:
/// - Buying players based on squad needs
/// - Selling redundant players
/// - Maintaining squad coherence across the league
abstract class TransferService {
  /// Process all AI transfers for the current gameweek
  ///
  /// This method:
  /// - Analyzes all CPU team squads
  /// - Evaluates transfer needs
  /// - Executes buy/sell transactions
  /// - May generate transfer news
  Future<void> processAITransfers();

  /// Evaluate transfer needs for a specific team
  ///
  /// Parameters:
  /// - [teamId]: The team to analyze
  ///
  /// Returns: List of transfer decisions (buy/sell/holds)
  Future<List<TransferDecision>> evaluateTeamTransfers(String teamId);
}

/// Contract for player development and progression
///
/// Manages player growth, aging, and stat evolution:
/// - Weekly skill progression
/// - Position-based development
/// - Age-related performance curves
/// - Injury recovery
abstract class DevelopmentEngine {
  /// Process weekly development for all players in active league
  ///
  /// This method:
  /// - Calculates skill growth for all players
  /// - Applies aging effects
  /// - Handles performance improvements from match time
  /// - Manages injury recovery
  Future<void> processWeeklyDevelopment();

  /// Develop a single player for one week
  ///
  /// Parameters:
  /// - [player]: The player to develop
  ///
  /// Returns: Updated player object
  Future<db.Player> developPlayer(db.Player player);
}

/// Contract for financial management system
///
/// Handles team economics:
/// - Weekly income from matches, TV rights, sponsors
/// - Weekly expenses for salaries and facilities
/// - Budget tracking and forecasting
/// - Financial transactions and sustainability
abstract class FinancialSystem {
  /// Calculate weekly income from all sources
  ///
  /// Includes:
  /// - Match day revenues
  /// - Television rights
  /// - Sponsorship deals
  /// - Player sales
  ///
  /// Parameters:
  /// - [teamId]: The team to calculate income for
  ///
  /// Returns: Total weekly income in millions
  Future<int> calculateWeeklyIncome(String teamId);

  /// Calculate weekly expenses
  ///
  /// Includes:
  /// - Player salaries
  /// - Staff salaries
  /// - Facility maintenance
  ///
  /// Parameters:
  /// - [teamId]: The team to calculate expenses for
  ///
  /// Returns: Total weekly expenses in millions
  Future<int> calculateWeeklyExpenses(String teamId);

  /// Process weekly financial update
  ///
  /// Calculates income/expenses and updates team funds.
  ///
  /// Parameters:
  /// - [teamId]: The team to process finances for
  Future<void> processWeeklyFinances(String teamId);
}

/// Contract for morale management system
///
/// Manages team morale affecting:
/// - Match performance
/// - Player development
/// - Player satisfaction
/// - Contract negotiations
abstract class MoraleService {
  /// Calculate average morale for entire team
  ///
  /// Parameters:
  /// - [teamId]: The team to analyze
  ///
  /// Returns: Average morale value (0-100)
  Future<double> calculateAverageTeamMorale(String teamId);

  /// Calculate individual player morale
  ///
  /// Factors include:
  /// - Playing time ratio
  /// - Salary satisfaction
  /// - Team performance
  /// - Personality traits
  ///
  /// Parameters:
  /// - [playerId]: The player to analyze
  ///
  /// Returns: Morale value (0-100)
  Future<double> getPlayerMorale(String playerId);

  /// Update player morale based on recent events
  ///
  /// Parameters:
  /// - [playerId]: The player to update
  /// - [moraleDelta]: Change in morale (-50 to +50)
  /// - [reason]: Descriptive reason for the change
  Future<void> updatePlayerMorale(
    String playerId,
    int moraleDelta,
    String reason,
  );
}

/// Contract for scouting and player discovery
///
/// Manages identification of new talent:
/// - Scout reports
/// - Player recommendations
/// - Market analysis
/// - Youth academy development
abstract class ScoutingService {
  /// Get recommendations for potential signings
  ///
  /// Analyzes available players and returns best fits
  /// for the requesting team based on:
  /// - Squad needs
  /// - Budget constraints
  /// - Player quality and age
  ///
  /// Parameters:
  /// - [teamId]: The team seeking recommendations
  /// - [maxResults]: Maximum recommendations to return
  ///
  /// Returns: List of recommended players with details
  Future<List<PlayerRecommendation>> getRecommendations(
    String teamId, {
    int maxResults = 10,
  });

  /// Scout individual player in detail
  ///
  /// Parameters:
  /// - [playerId]: The player to scout
  ///
  /// Returns: Detailed scout report
  Future<ScoutReport> scoutPlayer(String playerId);
}

/// Contract for world state and historical records
///
/// Manages:
/// - League standings and statistics
/// - Historical records
/// - Achievement tracking
/// - World state consistency
abstract class WorldHistoryService {
  /// Save current league state snapshot
  ///
  /// Parameters:
  /// - [leagueId]: The league to snapshot
  /// - [gameweek]: Current gameweek number
  Future<void> saveLeagueSnapshot(String leagueId, int gameweek);

  /// Get historical standings for a specific gameweek
  ///
  /// Parameters:
  /// - [leagueId]: The league
  /// - [gameweek]: Target gameweek
  ///
  /// Returns: League standings at that timepoint
  Future<List<LeagueStanding>> getHistoricalStandings(
    String leagueId,
    int gameweek,
  );

  /// Record significant event in world history
  ///
  /// Parameters:
  /// - [eventTitle]: Title of the event
  /// - [eventDescription]: Detailed description
  /// - [gameweek]: When the event occurred
  Future<void> recordWorldEvent(
    String eventTitle,
    String eventDescription,
    int gameweek,
  );
}

/// ============================================================================
/// DATA MODELS FOR SERVICE CONTRACTS
/// ============================================================================

/// Player recommendation from scouting
class PlayerRecommendation {
  final String playerId;
  final String playerName;
  final int age;
  final String position;
  final double overallRating;
  final int estimatedPrice;
  final String matchReason; // Why this player is recommended

  PlayerRecommendation({
    required this.playerId,
    required this.playerName,
    required this.age,
    required this.position,
    required this.overallRating,
    required this.estimatedPrice,
    required this.matchReason,
  });
}

/// Detailed scout report for individual player
class ScoutReport {
  final String playerId;
  final String playerName;
  final int age;
  final String position;
  final double overallRating;
  final Map<String, double> attributeRatings; // position-specific attributes
  final String strengths;
  final String weaknesses;
  final String playerDevelopmentPotential; // high/medium/low

  ScoutReport({
    required this.playerId,
    required this.playerName,
    required this.age,
    required this.position,
    required this.overallRating,
    required this.attributeRatings,
    required this.strengths,
    required this.weaknesses,
    required this.playerDevelopmentPotential,
  });
}

/// League standing snapshot for history
class LeagueStanding {
  final String teamId;
  final String teamName;
  final int position;
  final int played;
  final int wins;
  final int draws;
  final int losses;
  final int goalsFor;
  final int goalsAgainst;
  final int points;

  LeagueStanding({
    required this.teamId,
    required this.teamName,
    required this.position,
    required this.played,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.points,
  });
}
