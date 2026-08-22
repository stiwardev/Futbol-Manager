import 'package:flutter_test/flutter_test.dart';

import 'package:futbol_manager/core/utils/position_helper.dart';

void main() {
  group('PositionHelper.normalizeGeneralPosition', () {
    test('códigos FIFA → posición general en español', () {
      expect(PositionHelper.normalizeGeneralPosition('GK'), 'portero');
      expect(PositionHelper.normalizeGeneralPosition('CB'), 'defensa');
      expect(PositionHelper.normalizeGeneralPosition('LB'), 'defensa');
      expect(PositionHelper.normalizeGeneralPosition('RB'), 'defensa');
      expect(PositionHelper.normalizeGeneralPosition('CDM'), 'medio');
      expect(PositionHelper.normalizeGeneralPosition('CM'), 'medio');
      expect(PositionHelper.normalizeGeneralPosition('CAM'), 'medio');
      expect(PositionHelper.normalizeGeneralPosition('ST'), 'delantero');
      expect(PositionHelper.normalizeGeneralPosition('LW'), 'delantero');
    });

    test('español en cualquier caja se mantiene canónico', () {
      expect(PositionHelper.normalizeGeneralPosition('portero'), 'portero');
      expect(PositionHelper.normalizeGeneralPosition('DEFENSA'), 'defensa');
      expect(PositionHelper.normalizeGeneralPosition('Medio'), 'medio');
      expect(PositionHelper.normalizeGeneralPosition('Delantero'), 'delantero');
    });

    test('palabras inglesas', () {
      expect(
        PositionHelper.normalizeGeneralPosition('Goalkeeper'),
        'portero',
      );
      expect(PositionHelper.normalizeGeneralPosition('Defender'), 'defensa');
      expect(PositionHelper.normalizeGeneralPosition('Midfielder'), 'medio');
      expect(PositionHelper.normalizeGeneralPosition('Striker'), 'delantero');
    });

    test('valores límite', () {
      expect(PositionHelper.normalizeGeneralPosition(null), 'medio');
      expect(PositionHelper.normalizeGeneralPosition(''), 'medio');
      expect(PositionHelper.normalizeGeneralPosition('  GK  '), 'portero');
      // Desconocido: degradación elegante sin crash.
      expect(PositionHelper.normalizeGeneralPosition('Xyz'), 'xyz');
    });
  });
}
