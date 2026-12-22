/// Reloj de juego: fecha SIMULADA derivada del estado de la partida.
///
/// FIX-AUDIT-RELOJ: el contenido del juego (contratos, noticias,
/// transacciones) usaba `DateTime.now()` real mientras las temporadas son
/// simuladas ('2024/2025'): contratos firmados "hoy" con temporada pasada,
/// gráficos de Finanzas con meses reales vacíos, noticias desordenadas.
/// TODO contenido fechado debe pasar por aquí.
///
/// Algoritmo canónico (idéntico al calendario de temporada de la UI):
/// - La temporada empieza el 15 de agosto del primer año de 'YYYY/...'.
/// - Cada jornada avanza exactamente 7 días.
class GameClock {
  GameClock._();

  static const int seasonStartMonth = DateTime.august;
  static const int seasonStartDay = 15;
  static const int defaultSeasonStartYear = 2024;
  static const int daysPerGameweek = 7;

  /// Año de inicio desde strings como '2024/2025' o '2024/25'.
  /// Fallback [defaultSeasonStartYear] si el formato no es parseable.
  static int seasonStartYear(String? season) {
    final raw = (season ?? '').trim();
    if (raw.isEmpty) return defaultSeasonStartYear;
    final parts = raw.split('/');
    if (parts.isEmpty) return defaultSeasonStartYear;
    final year = int.tryParse(parts.first.trim());
    return year ?? defaultSeasonStartYear;
  }

  /// Fecha de inicio de la temporada (15 de agosto).
  static DateTime seasonStart(String? season) =>
      DateTime(seasonStartYear(season), seasonStartMonth, seasonStartDay);

  /// Fecha "actual" del juego para una jornada dada.
  static DateTime now({String? currentSeason, required int currentGameweek}) {
    final gw = currentGameweek < 1 ? 1 : currentGameweek;
    // Avanzar fechas civiles evita perder un día al cambiar el horario.
    return DateTime(
      seasonStartYear(currentSeason),
      seasonStartMonth,
      seasonStartDay + (gw - 1) * daysPerGameweek,
    );
  }

  /// Igual que [now] pero formateada 'yyyy-MM-dd' (formato usado por
  /// contracts.startDate y news.publishDate).
  static String isoDate({String? currentSeason, required int currentGameweek}) {
    final d = now(
      currentSeason: currentSeason,
      currentGameweek: currentGameweek,
    );
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

  /// Jornada a la que pertenece una fecha dentro de la temporada (1-based).
  static int gameweekForDate(String? season, DateTime date) {
    final start = DateTime.utc(
      seasonStartYear(season),
      seasonStartMonth,
      seasonStartDay,
    );
    final days = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(start).inDays;
    if (days < 0) return 1;
    return (days ~/ daysPerGameweek) + 1;
  }
}
