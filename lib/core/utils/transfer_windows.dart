/// TRANSFER-WINDOW-FIX: única fuente de verdad para la ventana de
/// transferencias. Antes la regla estaba duplicada en 4 archivos
/// (market_screen, player_market_detail_screen, transfer_negotiation_screen,
/// incoming_offers_screen): si una copia cambiaba y las otras no, el mercado
/// permitía comprar en una pantalla y bloqueaba en otra.
///
/// Ventana de verano: jornadas 1-8 · Ventana de invierno: jornadas 22-26.
class TransferWindows {
  static const int summerStart = 1;
  static const int summerEnd = 8;
  static const int winterStart = 22;
  static const int winterEnd = 26;

  const TransferWindows._();

  /// ¿Está abierta la ventana de transferencias en [currentGameweek]?
  static bool isOpen(int? currentGameweek) {
    if (currentGameweek == null) return false;
    final gw = currentGameweek;
    return (gw >= summerStart && gw <= summerEnd) ||
        (gw >= winterStart && gw <= winterEnd);
  }

  /// Estado legible para UI: ventana activa o cuándo abre la siguiente.
  static String statusFor(int? currentGameweek) {
    if (currentGameweek == null) return 'Mercado cerrado';

    if (currentGameweek >= summerStart && currentGameweek <= summerEnd) {
      return 'Ventana de verano abierta';
    }
    if (currentGameweek >= winterStart && currentGameweek <= winterEnd) {
      return 'Ventana de invierno abierta';
    }

    // Mercado cerrado - mostrar cuándo abre
    if (currentGameweek < winterStart) {
      final gamesUntilWinter = winterStart - currentGameweek;
      return 'Mercado cerrado (abre en jornada $winterStart, '
          'faltan $gamesUntilWinter)';
    } else {
      return 'Mercado cerrado (abre en próxima temporada)';
    }
  }
}
