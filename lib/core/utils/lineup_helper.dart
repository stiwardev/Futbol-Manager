import '../../data/local/database.dart' as db;
import 'position_helper.dart';

/// LINEUP-FIX: construye un once inicial real a partir de la plantilla.
///
/// Antes el motor usaba TODA la plantilla en las jugadas y el "XI" eran los
/// primeros 11 por orden de lista: los suplentes participaban y la alineación
/// guardada en Tácticas (tabla PlayerPositions) se ignoraba por completo.
class LineupHelper {
  /// Elige hasta 11 jugadores para el XI.
  ///
  /// - Si [preferredIds] trae ids válidos (alineación guardada), se respetan
  ///   y se completan los huecos con los mejores restantes (el usuario pudo
  ///   guardar menos de 11 o tener lesionados).
  /// - Si no hay preferidos, se auto-selecciona según [formation]
  ///   ('4-3-3' → 1 GK + 4 DEF + 3 MED + 3 DEL) tomando el mejor rating de
  ///   cada línea.
  /// - Los lesionados nunca entran.
  static List<db.Player> pickStartingEleven(
    List<db.Player> squad, {
    String formation = '4-3-3',
    Set<String>? preferredIds,
  }) {
    final healthy = squad.where((p) => !p.isInjured).toList();
    if (healthy.isEmpty) return const [];

    int byRatingDesc(db.Player a, db.Player b) => b.rating.compareTo(a.rating);

    // 1. Alineación preferida (guardada por el usuario).
    if (preferredIds != null && preferredIds.isNotEmpty) {
      final picked = healthy
          .where((p) => preferredIds.contains(p.id))
          .toList()
        ..sort(byRatingDesc);

      late List<db.Player> xi;
      if (picked.length >= 11) {
        xi = picked.sublist(0, 11);
      } else {
        // Completar huecos con los mejores que no estén ya elegidos.
        final chosenIds = picked.map((p) => p.id).toSet();
        final fill = healthy
            .where((p) => !chosenIds.contains(p.id))
            .toList()
          ..sort(byRatingDesc);
        xi = [...picked, ...fill].take(11).toList();
      }

      // GK-FIX: la ruta preferida antes respetaba CUALQUIER combinación: un
      // XI guardado sin portero (o con el GK lesionado) jugaba SIN portero y
      // en el motor gkList quedaba vacía → NUNCA había paradas. Ahora se
      // inyecta el mejor portero sano disponible.
      _ensureGoalkeeper(xi, healthy);
      return xi;
    }

    // 2. Auto-selección por formación y rating.
    final goalkeepers = <db.Player>[];
    final defenders = <db.Player>[];
    final midfielders = <db.Player>[];
    final forwards = <db.Player>[];

    for (final p in healthy) {
      switch (PositionHelper.normalizeGeneralPosition(p.position)) {
        case 'portero':
          goalkeepers.add(p);
          break;
        case 'defensa':
          defenders.add(p);
          break;
        case 'medio':
          midfielders.add(p);
          break;
        default:
          forwards.add(p);
          break;
      }
    }

    goalkeepers.sort(byRatingDesc);
    defenders.sort(byRatingDesc);
    midfielders.sort(byRatingDesc);
    forwards.sort(byRatingDesc);

    final lines = _parseFormation(formation);
    final xi = <db.Player>[];

    // Las listas están ordenadas por rating descendente: se toma siempre el
    // mejor disponible de cada línea.
    void takeFrom(List<db.Player> bucket, int count) {
      while (count > 0 && bucket.isNotEmpty) {
        xi.add(bucket.removeAt(0));
        count--;
      }
    }

    takeFrom(goalkeepers, 1);
    takeFrom(defenders, lines[0]);
    takeFrom(midfielders, lines[1]);
    takeFrom(forwards, lines[2]);

    // Rellenar líneas faltantes desde las sobrantes (mejor rating primero).
    final leftovers = [...goalkeepers, ...defenders, ...midfielders, ...forwards];

    for (final p in leftovers) {
      if (xi.length >= 11) break;
      if (!xi.contains(p)) xi.add(p);
    }

    return xi.take(11).toList();
  }

  /// '4-3-3' → [4, 3, 3]. Formatos inválidos caen a 4-3-3.
  static List<int> _parseFormation(String formation) {
    final parts = formation.split('-');
    final numbers = parts
        .map((s) => int.tryParse(s.trim()) ?? 0)
        .where((n) => n > 0)
        .toList();
    if (numbers.length == 3 && numbers.fold<int>(0, (a, b) => a + b) <= 10) {
      return numbers;
    }
    return [4, 3, 3];
  }

  /// GK-FIX: garantiza al menos UN portero en el XI. Si no hay ninguno,
  /// añade (XI incompleto) o sustituye al jugador de campo con MENOR rating
  /// por el mejor portero sano del plantel. Si el plantel entero está sin
  /// porteros sanos, no hay nada que hacer.
  static void _ensureGoalkeeper(List<db.Player> xi, List<db.Player> healthy) {
    bool isGk(db.Player p) =>
        PositionHelper.normalizeGeneralPosition(p.position) == 'portero';
    if (xi.any(isGk)) return;

    db.Player? bestGk;
    for (final p in healthy) {
      if (!isGk(p)) continue;
      if (xi.contains(p)) continue;
      if (bestGk == null || p.rating > bestGk.rating) bestGk = p;
    }
    if (bestGk == null) return; // Sin GK sanos disponibles.

    if (xi.length < 11) {
      xi.add(bestGk);
      return;
    }
    var worstIdx = -1;
    for (var i = 0; i < xi.length; i++) {
      if (isGk(xi[i])) continue;
      if (worstIdx == -1 || xi[i].rating < xi[worstIdx].rating) worstIdx = i;
    }
    if (worstIdx == -1) return;
    xi[worstIdx] = bestGk;
  }
}
