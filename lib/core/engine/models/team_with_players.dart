import '../../../models/team_model.dart';
import '../../../models/player_model.dart';
import '../../../data/local/database.dart' as db;

/// Modelo extendido de Team que incluye jugadores
/// Se usa para simulación de partidos
class TeamWithPlayers {
  final Team team;
  final List<db.Player> players;

  TeamWithPlayers({required this.team, required this.players});

  // Delegación de propiedades del team
  String get id => team.id;
  String get name => team.name;
  String get shortName => team.shortName;
  String get logoPath => team.logoPath;
  String get stadium => team.stadium;
  String get country => team.country;
  String get division => team.division;

  /// Filtra jugadores por posición
  List<db.Player> getPlayersByPosition(PlayerPosition position) {
    final positionString = position.toString().split('.').last;
    return players.where((p) => p.position == positionString).toList();
  }

  /// Obtiene el rating promedio del equipo
  double get averageRating {
    if (players.isEmpty) return 0.0;
    final sum = players.map((p) => p.rating).reduce((a, b) => a + b);
    return sum / players.length;
  }

  /// Obtiene a los mejores jugadores del equipo
  List<db.Player> getTopPlayers(int count) {
    final sorted = List<db.Player>.from(players)
      ..sort((a, b) => b.rating.compareTo(a.rating));
    return sorted.take(count).toList();
  }

  @override
  String toString() {
    return 'TeamWithPlayers(${team.name}, ${players.length} jugadores)';
  }
}
