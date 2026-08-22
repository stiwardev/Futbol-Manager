/// VAL-FIX: valoración de mercado canónica del juego, en un solo lugar.
///
/// Antes la lógica vivía duplicada/derivada en varios puntos con resultados
/// disparísimos: promocionar un canterano (potencial 85, 17 años) le asignaba
/// ~€76M mientras el mercado valoraba perfiles equivalentes en ~€2M.
/// `market_screen` usa esta misma tabla desde siempre para estimar fichajes.
class MarketValues {
  MarketValues._();

  /// Estima el valor de mercado en euros de un jugador según su rating actual,
  /// edad y potencial (los mismos multiplicadores que el mercado).
  static int estimate({
    required int rating,
    int age = 27,
    int? potential,
  }) {
    final clampedRating = rating.clamp(1, 99);

    // Base por rating
    double base;
    if (clampedRating >= 90) {
      base = 120000000;
    } else if (clampedRating >= 87) {
      base = 90000000;
    } else if (clampedRating >= 85) {
      base = 65000000;
    } else if (clampedRating >= 82) {
      base = 45000000;
    } else if (clampedRating >= 80) {
      base = 30000000;
    } else if (clampedRating >= 77) {
      base = 18000000;
    } else if (clampedRating >= 75) {
      base = 12000000;
    } else if (clampedRating >= 72) {
      base = 7000000;
    } else if (clampedRating >= 70) {
      base = 4000000;
    } else if (clampedRating >= 65) {
      base = 2000000;
    } else {
      base = 800000;
    }

    // Ajuste por edad
    double ageMultiplier;
    if (age <= 20) {
      ageMultiplier = 1.4;
    } else if (age <= 23) {
      ageMultiplier = 1.25;
    } else if (age <= 26) {
      ageMultiplier = 1.1;
    } else if (age <= 29) {
      ageMultiplier = 0.95;
    } else if (age <= 32) {
      ageMultiplier = 0.75;
    } else {
      ageMultiplier = 0.5;
    }

    // Ajuste por potencial
    double potMultiplier = 1.0;
    if (potential != null) {
      final gap = potential - clampedRating;
      if (gap >= 15) {
        potMultiplier = 1.3;
      } else if (gap >= 10) {
        potMultiplier = 1.15;
      } else if (gap >= 5) {
        potMultiplier = 1.05;
      }
    }

    return (base * ageMultiplier * potMultiplier).round();
  }
}
