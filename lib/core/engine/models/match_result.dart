import 'match_event.dart';
import 'match_state.dart';

/// Resultado final de un partido simulado
class MatchResult {
  final String matchId;
  final String homeTeamId;
  final String awayTeamId;
  final String homeTeamName;
  final String awayTeamName;

  // Marcador
  final int homeScore;
  final int awayScore;

  // Estadísticas
  final int homePossession;
  final int awayPossession;
  final int homeShots;
  final int awayShots;
  final int homeShotsOnTarget;
  final int awayShotsOnTarget;
  final int homePasses;
  final int awayPasses;
  final int homeCorners;
  final int awayCorners;
  final int homeFouls;
  final int awayFouls;
  final int homeYellowCards;
  final int awayYellowCards;
  final int homeRedCards;
  final int awayRedCards;

  // xG (Expected Goals) - opcional
  final double? homeXg;
  final double? awayXg;

  // Eventos del partido (los que permanecían en memoria al terminar;
  // los expulsados por la poda de memoria van en [archivedEvents])
  final List<MatchEvent> events;

  // FIX-EVENTOS-PODADOS: eventos persistidos durante la simulación por la
  // poda de memoria (onEventsBatch) y expulsados de MatchState.events.
  // La unión events ∪ archivedEvents es el historial completo; las stats de
  // carrera y lesiones DEBEN usar la unión (antes perdían goles/lesiones
  // tempranos en partidos con >100 eventos).
  final List<MatchEvent> archivedEvents;

  // Resultado
  final String winner; // 'home', 'away', o 'draw'

  // Metadata
  final DateTime matchDate;
  final int durationMinutes;

  MatchResult({
    required this.matchId,
    required this.homeTeamId,
    required this.awayTeamId,
    required this.homeTeamName,
    required this.awayTeamName,
    required this.homeScore,
    required this.awayScore,
    required this.homePossession,
    required this.awayPossession,
    required this.homeShots,
    required this.awayShots,
    required this.homeShotsOnTarget,
    required this.awayShotsOnTarget,
    required this.homePasses,
    required this.awayPasses,
    required this.homeCorners,
    required this.awayCorners,
    required this.homeFouls,
    required this.awayFouls,
    required this.homeYellowCards,
    required this.awayYellowCards,
    required this.homeRedCards,
    required this.awayRedCards,
    this.homeXg,
    this.awayXg,
    required this.events,
    this.archivedEvents = const [],
    required this.winner,
    DateTime? matchDate,
    this.durationMinutes = 90,
  }) : matchDate = matchDate ?? DateTime.now();

  /// Determina el ganador basándose en el marcador
  static String determineWinner(int homeScore, int awayScore) {
    if (homeScore > awayScore) return 'home';
    if (awayScore > homeScore) return 'away';
    return 'draw';
  }

  /// Resumen del partido en texto
  String get summary {
    return '$homeTeamName $homeScore - $awayScore $awayTeamName';
  }

  /// Indica si el partido terminó en empate
  bool get isDraw => winner == 'draw';

  /// Indica si el equipo local ganó
  bool get homeWon => winner == 'home';

  /// Indica si el equipo visitante ganó
  bool get awayWon => winner == 'away';

  Map<String, dynamic> toJson() {
    return {
      'matchId': matchId,
      'homeTeamId': homeTeamId,
      'awayTeamId': awayTeamId,
      'homeTeamName': homeTeamName,
      'awayTeamName': awayTeamName,
      'homeScore': homeScore,
      'awayScore': awayScore,
      'homePossession': homePossession,
      'awayPossession': awayPossession,
      'homeShots': homeShots,
      'awayShots': awayShots,
      'homeShotsOnTarget': homeShotsOnTarget,
      'awayShotsOnTarget': awayShotsOnTarget,
      'homePasses': homePasses,
      'awayPasses': awayPasses,
      'homeCorners': homeCorners,
      'awayCorners': awayCorners,
      'homeFouls': homeFouls,
      'awayFouls': awayFouls,
      'homeYellowCards': homeYellowCards,
      'awayYellowCards': awayYellowCards,
      'homeRedCards': homeRedCards,
      'awayRedCards': awayRedCards,
      'homeXg': homeXg,
      'awayXg': awayXg,
      'events': events.map((e) => e.toJson()).toList(),
      'winner': winner,
      'matchDate': matchDate.toIso8601String(),
      'durationMinutes': durationMinutes,
    };
  }

  @override
  String toString() {
    return 'MatchResult($summary, winner: $winner)';
  }

  /// Limpia todos los eventos de memoria
  /// Útil después de persistir el resultado completo del partido a la base de datos
  /// para liberar memoria durante sesiones largas
  void clearEvents() {
    events.clear();
  }

  /// Crea un MatchResult desde un MatchState
  static MatchResult fromMatchState(MatchState matchState) {
    final winner = matchState.homeScore > matchState.awayScore
        ? 'home'
        : matchState.awayScore > matchState.homeScore
        ? 'away'
        : 'draw';

    final totalDuration =
        45 +
        matchState.extraTimeFirstHalf +
        45 +
        matchState.extraTimeSecondHalf;

    return MatchResult(
      matchId: matchState.matchId,
      homeTeamId: matchState.homeTeam.id,
      awayTeamId: matchState.awayTeam.id,
      homeTeamName: matchState.homeTeam.name,
      awayTeamName: matchState.awayTeam.name,
      homeScore: matchState.homeScore,
      awayScore: matchState.awayScore,
      homePossession: matchState.homePossession,
      awayPossession: matchState.awayPossession,
      homeShots: matchState.homeShots,
      awayShots: matchState.awayShots,
      homeShotsOnTarget: matchState.homeShotsOnTarget,
      awayShotsOnTarget: matchState.awayShotsOnTarget,
      homePasses: matchState.homePasses,
      awayPasses: matchState.awayPasses,
      homeCorners: matchState.homeCorners,
      awayCorners: matchState.awayCorners,
      homeFouls: matchState.homeFouls,
      awayFouls: matchState.awayFouls,
      homeYellowCards: matchState.homeYellowCards,
      awayYellowCards: matchState.awayYellowCards,
      homeRedCards: matchState.homeRedCards,
      awayRedCards: matchState.awayRedCards,
      events: matchState.events,
      archivedEvents: List<MatchEvent>.from(matchState.archivedEvents),
      winner: winner,
      matchDate: DateTime.now(),
      durationMinutes: totalDuration,
    );
  }
}
