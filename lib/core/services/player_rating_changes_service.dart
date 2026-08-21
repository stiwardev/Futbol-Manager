import 'package:flutter/foundation.dart';

/// Servicio para rastrear cambios en el rating de jugadores
/// Se usa para mostrar indicadores visuales (↑, ↓) después del desarrollo semanal.
/// Los badges persisten hasta que comience el siguiente desarrollo semanal.
class PlayerRatingChangesService extends ChangeNotifier {
  static final PlayerRatingChangesService _instance =
      PlayerRatingChangesService._internal();

  factory PlayerRatingChangesService() => _instance;

  PlayerRatingChangesService._internal();

  // Map: playerId -> cambio de rating (-2, +1, 0, etc.)
  final Map<String, int> _ratingChanges = {};

  /// Safety cap: prevents unbounded growth if clearAll() is never invoked
  static const int _kMaxTrackedPlayers = 5000;

  /// Registra un cambio de rating para un jugador
  void recordChange(String playerId, int oldRating, int newRating) {
    final change = newRating - oldRating;
    if (change != 0) {
      // Remove oldest entry if cap reached to prevent memory leak
      if (_ratingChanges.length >= _kMaxTrackedPlayers) {
        _ratingChanges.remove(_ratingChanges.keys.first);
      }
      _ratingChanges[playerId] = change;
      notifyListeners();
    }
  }

  /// Obtiene el cambio de rating para un jugador (null si no hay cambio)
  int? getChange(String playerId) {
    return _ratingChanges[playerId];
  }

  /// Limpia todos los cambios registrados.
  /// Llamado al inicio de cada desarrollo semanal para resetear los indicadores.
  void clearAll() {
    if (_ratingChanges.isNotEmpty) {
      _ratingChanges.clear();
      notifyListeners();
    }
  }
}
