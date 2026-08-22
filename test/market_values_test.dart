import 'package:flutter_test/flutter_test.dart';

import 'package:futbol_manager/core/utils/market_values.dart';

void main() {
  group('💰 MarketValues.estimate - valoración canónica', () {
    test('canterano típico promovido queda en rango realista', () {
      // Perfil del bug: 17 años, rating actual ~60, potencial 85.
      // La fórmula vieja daba ~€76.5M (10x sobrevalorado).
      final value = MarketValues.estimate(
        rating: 60,
        age: 17,
        potential: 85,
      );

      expect(value, lessThanOrEqualTo(5000000),
          reason: 'un canterano de rating 60 no puede valer más de €5M');
      expect(value, inInclusiveRange(1000000, 3000000),
          reason: 'perfil 60/17/pot85 ≈ €1-3M según la tabla del mercado');
    });

    test('promoción tardía con rating alto vale una fortuna razonable', () {
      final value = MarketValues.estimate(
        rating: 78,
        age: 19,
        potential: 85,
      );

      expect(value, inInclusiveRange(15000000, 35000000));
    });

    test('estrella consolidada (90, 27 años) con multiplicador de edad', () {
      // Base 120M × 0.95 (edad 27 cae en la franja 27-29).
      final value = MarketValues.estimate(rating: 90, age: 27);
      expect(value, 114000000);
    });

    test('veteranos valen menos que jóvenes con igual rating', () {
      final young = MarketValues.estimate(rating: 80, age: 21);
      final old = MarketValues.estimate(rating: 80, age: 34);
      expect(young, greaterThan(old));
    });

    test('mayor hueco de potencial aumenta el valor', () {
      final withGap = MarketValues.estimate(
        rating: 65,
        age: 18,
        potential: 82,
      );
      final withoutGap = MarketValues.estimate(rating: 65, age: 18);
      expect(withGap, greaterThan(withoutGap));
    });

    test('ratings fuera de rango se acotan sin crash', () {
      expect(
        () => MarketValues.estimate(rating: 0, age: 25),
        returnsNormally,
      );
      expect(
        () => MarketValues.estimate(rating: 150, age: 25, potential: 200),
        returnsNormally,
      );
    });
  });
}
