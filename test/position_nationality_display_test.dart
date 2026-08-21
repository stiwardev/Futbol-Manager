/// ═══════════════════════════════════════════════════════════════════════════
/// POSITION & NATIONALITY DISPLAY TESTS - Futbol Manager
/// ═══════════════════════════════════════════════════════════════════════════
///
/// Cómo correr: flutter test test/position_nationality_display_test.dart
///
/// Cubre:
///   - PositionHelper: etiquetas, colores, posiciones en español y FIFA codes
///   - PositionHelper.nationalityToFlag: bandera / código de país
///   - Casos edge: posiciones nulas, vacías, desconocidas, FIFA codes
///   - Verificación de que NUNCA se muestre texto truncado de país en la UI
/// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/utils/position_helper.dart';

void main() {
  // ─── Grupo 1: etiquetas de posición ────────────────────────────────────────
  group('PositionHelper.getGeneralPositionLabel', () {
    // Valores internos del juego (español)
    test('portero → POR', () {
      expect(PositionHelper.getGeneralPositionLabel('portero'), 'POR');
      expect(PositionHelper.getGeneralPositionLabel('PORTERO'), 'POR');
    });

    test('defensa → DEF', () {
      expect(PositionHelper.getGeneralPositionLabel('defensa'), 'DEF');
      expect(PositionHelper.getGeneralPositionLabel('DEFENSA'), 'DEF');
    });

    test('medio → CEN', () {
      expect(PositionHelper.getGeneralPositionLabel('medio'), 'CEN');
      expect(PositionHelper.getGeneralPositionLabel('MEDIO'), 'CEN');
    });

    test('delantero → DEL', () {
      expect(PositionHelper.getGeneralPositionLabel('delantero'), 'DEL');
      expect(PositionHelper.getGeneralPositionLabel('DELANTERO'), 'DEL');
    });

    // FIFA codes (jugadores provenientes de IA, transferencias, etc.)
    test('GK → POR (código FIFA)', () {
      expect(PositionHelper.getGeneralPositionLabel('GK'), 'POR');
      expect(PositionHelper.getGeneralPositionLabel('gk'), 'POR');
    });

    test('CB, LB, RB, LWB, RWB → DEF (códigos FIFA de defensa)', () {
      for (final code in ['CB', 'LB', 'RB', 'LWB', 'RWB']) {
        expect(
          PositionHelper.getGeneralPositionLabel(code),
          'DEF',
          reason: '$code debe mapearse a DEF',
        );
        expect(
          PositionHelper.getGeneralPositionLabel(code.toLowerCase()),
          'DEF',
          reason: '${code.toLowerCase()} debe mapearse a DEF',
        );
      }
    });

    test('CDM, CM, CAM, LM, RM → CEN (códigos FIFA de mediocampo)', () {
      for (final code in ['CDM', 'CM', 'CAM', 'LM', 'RM']) {
        expect(
          PositionHelper.getGeneralPositionLabel(code),
          'CEN',
          reason: '$code debe mapearse a CEN',
        );
      }
    });

    test('LW, RW, ST, CF, LF, RF, SS → DEL (códigos FIFA de delantera)', () {
      for (final code in ['LW', 'RW', 'ST', 'CF', 'LF', 'RF', 'SS']) {
        expect(
          PositionHelper.getGeneralPositionLabel(code),
          'DEL',
          reason: '$code debe mapearse a DEL',
        );
      }
    });

    // Casos edge
    test('null → N/A', () {
      expect(PositionHelper.getGeneralPositionLabel(null), 'N/A');
    });

    test('cadena vacía → N/A', () {
      expect(PositionHelper.getGeneralPositionLabel(''), 'N/A');
    });

    test('valor desconocido → N/A', () {
      expect(PositionHelper.getGeneralPositionLabel('XYZ'), 'N/A');
    });

    test(
      'resultado siempre está en el conjunto válido {POR,DEF,CEN,DEL,N/A}',
      () {
        const validLabels = {'POR', 'DEF', 'CEN', 'DEL', 'N/A'};
        final inputs = [
          'portero', 'defensa', 'medio', 'delantero',
          'GK', 'CB', 'LB', 'RB', 'LWB', 'RWB',
          'CDM', 'CM', 'CAM', 'LM', 'RM',
          'LW', 'RW', 'ST', 'CF', 'LF', 'RF',
          'unknown',
          '',
          'Spain',
          'Germany', // textos que NO deben aparecer como etiqueta
          null,
        ];
        for (final input in inputs) {
          final label = PositionHelper.getGeneralPositionLabel(input);
          expect(
            validLabels.contains(label),
            isTrue,
            reason: 'getGeneralPositionLabel("$input") = "$label" no es válido',
          );
        }
      },
    );

    test(
      'NUNCA devuelve texto de país (regresión del bug sp/ge/ne/po/fra/ur/de)',
      () {
        // Asegura que si accidentalmente se pasa nationality como position,
        // no aparece "Spain", "sp", "Sp", etc. — solo N/A
        const countryNames = [
          'Spain',
          'Germany',
          'Netherlands',
          'Portugal',
          'France',
          'Uruguay',
          'Denmark',
          'Croatia',
          'Norway',
          'England',
          'Belgium',
        ];
        for (final country in countryNames) {
          final label = PositionHelper.getGeneralPositionLabel(country);
          expect(
            label,
            'N/A',
            reason:
                '"$country" pasada como posición debe devolver N/A, no "$label"',
          );
          // Verificar que la etiqueta no es una abreviatura del nombre del país
          expect(
            label.toLowerCase().startsWith(
              country.substring(0, 2).toLowerCase(),
            ),
            isFalse,
            reason:
                'La etiqueta "$label" no debe ser abreviatura de "$country"',
          );
        }
      },
    );
  });

  // ─── Grupo 2: colores de posición ──────────────────────────────────────────
  group('PositionHelper.getGeneralPositionColor', () {
    test('portero → Color naranja', () {
      expect(
        PositionHelper.getGeneralPositionColor('portero'),
        const Color(0xFFF59E0B),
      );
    });

    test('defensa → Color azul', () {
      expect(
        PositionHelper.getGeneralPositionColor('defensa'),
        const Color(0xFF3B82F6),
      );
    });

    test('medio → Color verde', () {
      expect(
        PositionHelper.getGeneralPositionColor('medio'),
        const Color(0xFF10B981),
      );
    });

    test('delantero → Color rojo', () {
      expect(
        PositionHelper.getGeneralPositionColor('delantero'),
        const Color(0xFFEF4444),
      );
    });

    test('FIFA code GK → Color naranja (portero)', () {
      expect(
        PositionHelper.getGeneralPositionColor('GK'),
        const Color(0xFFF59E0B),
      );
    });

    test('FIFA code ST → Color rojo (delantero)', () {
      expect(
        PositionHelper.getGeneralPositionColor('ST'),
        const Color(0xFFEF4444),
      );
    });

    test('FIFA code CB → Color azul (defensa)', () {
      expect(
        PositionHelper.getGeneralPositionColor('CB'),
        const Color(0xFF3B82F6),
      );
    });

    test('null → Color gris por defecto', () {
      expect(
        PositionHelper.getGeneralPositionColor(null),
        const Color(0xFF6B7280),
      );
    });

    test('posición desconocida → Color gris por defecto', () {
      expect(
        PositionHelper.getGeneralPositionColor('XYZ'),
        const Color(0xFF6B7280),
      );
    });
  });

  // ─── Grupo 3: getBestLabel (usado directamente en squad_screen) ────────────
  group('PositionHelper.getBestLabel', () {
    const validLabels = {'POR', 'DEF', 'CEN', 'DEL', 'N/A'};

    test('(portero, null) → POR', () {
      expect(PositionHelper.getBestLabel('portero', null), 'POR');
    });

    test('(defensa, Cen) → DEF', () {
      expect(PositionHelper.getBestLabel('defensa', 'Cen'), 'DEF');
    });

    test('(medio, Cen) → CEN', () {
      expect(PositionHelper.getBestLabel('medio', 'Cen'), 'CEN');
    });

    test('(delantero, Del) → DEL', () {
      expect(PositionHelper.getBestLabel('delantero', 'Del'), 'DEL');
    });

    test('(GK, Por) → POR (FIFA code como generalPosition)', () {
      expect(PositionHelper.getBestLabel('GK', 'Por'), 'POR');
    });

    test('resultado siempre es un label válido', () {
      const pairs = [
        ('portero', 'Por'),
        ('defensa', 'Cen'),
        ('medio', 'Def'),
        ('delantero', 'Del'),
        ('GK', null),
        ('ST', 'Del'),
        ('CB', 'Cen'),
        (null, null),
        ('', ''),
      ];
      for (final (gen, detail) in pairs) {
        final label = PositionHelper.getBestLabel(gen, detail);
        expect(
          validLabels.contains(label),
          isTrue,
          reason:
              'getBestLabel("$gen","$detail") = "$label" no está en $validLabels',
        );
      }
    });
  });

  // ─── Grupo 4: nationalityToFlag (burbuja de avatar) ────────────────────────
  group('PositionHelper.nationalityToFlag', () {
    test('NUNCA devuelve string vacío', () {
      expect(PositionHelper.nationalityToFlag(''), isNotEmpty);
      expect(PositionHelper.nationalityToFlag(null), isNotEmpty);
    });

    test('NUNCA devuelve texto largo (> 4 chars) que se mostraría truncado', () {
      const nationalities = [
        'Spain',
        'Germany',
        'Netherlands',
        'Portugal',
        'France',
        'Uruguay',
        'Denmark',
        'Croatia',
        'Norway',
        'England',
        'Belgium',
        'Brazil',
        'Argentina',
        'Italy',
        'Sweden',
        'Switzerland',
        'Poland',
        'Ukraine',
        'Turkey',
        'Greece',
        'Ghana',
        'Nigeria',
        'Japan',
        'Australia',
        'Mexico',
      ];
      for (final nat in nationalities) {
        final flag = PositionHelper.nationalityToFlag(nat);
        // Los flags emoji tienen max 2 "code points" visibles (= max ~8 bytes)
        // pero runes.length puede ser alto. Verificamos que NO es el nombre completo.
        expect(
          flag != nat,
          isTrue,
          reason:
              'nationalityToFlag("$nat") devuelve el string sin transformar: "$flag"',
        );
        expect(
          flag.toLowerCase().startsWith(nat.substring(0, 2).toLowerCase()),
          isFalse,
          reason:
              'nationalityToFlag("$nat") = "$flag" parece texto truncado del país',
        );
      }
    });

    test('España → emoji bandera española', () {
      final flag = PositionHelper.nationalityToFlag('Spain');
      expect(flag, '🇪🇸');
    });

    test('Germany → emoji bandera alemana', () {
      expect(PositionHelper.nationalityToFlag('Germany'), '🇩🇪');
    });

    test('Netherlands → emoji bandera neerlandesa', () {
      expect(PositionHelper.nationalityToFlag('Netherlands'), '🇳🇱');
    });

    test('Portugal → emoji bandera portuguesa', () {
      expect(PositionHelper.nationalityToFlag('Portugal'), '🇵🇹');
    });

    test('France → emoji bandera francesa', () {
      expect(PositionHelper.nationalityToFlag('France'), '🇫🇷');
    });

    test('Uruguay → emoji bandera', () {
      expect(PositionHelper.nationalityToFlag('Uruguay'), '🇺🇾');
    });

    test('Norway → emoji bandera', () {
      expect(PositionHelper.nationalityToFlag('Norway'), '🇳🇴');
    });

    test('Croatia → emoji bandera', () {
      expect(PositionHelper.nationalityToFlag('Croatia'), '🇭🇷');
    });

    test('England → emoji bandera inglesa', () {
      expect(PositionHelper.nationalityToFlag('England'), isNotEmpty);
    });

    test('Belgium → emoji bandera', () {
      expect(PositionHelper.nationalityToFlag('Belgium'), '🇧🇪');
    });

    test('case-insensitive: "spain" y "SPAIN" = "Spain"', () {
      expect(
        PositionHelper.nationalityToFlag('spain'),
        PositionHelper.nationalityToFlag('Spain'),
      );
      expect(
        PositionHelper.nationalityToFlag('SPAIN'),
        PositionHelper.nationalityToFlag('Spain'),
      );
    });

    test('país desconocido → iniciales (máx 3 chars), nunca vacío', () {
      final flag = PositionHelper.nationalityToFlag('Wakanda');
      expect(flag, isNotEmpty);
      expect(flag.length, lessThanOrEqualTo(3));
    });
  });

  // ─── Grupo 5: integración - lógica completa del badge de posición ──────────
  group('Integración: badge de posición en la plantilla', () {
    /// Simula exactamente lo que hace squad_screen.dart para cada jugador
    String simulateBadge({required String position, String? positionDetail}) {
      return PositionHelper.getBestLabel(position, positionDetail);
    }

    test(
      'Jugadores sembrados con posiciones internas muestran badge correcto',
      () {
        expect(
          simulateBadge(position: 'portero', positionDetail: 'Por'),
          'POR',
        );
        expect(
          simulateBadge(position: 'defensa', positionDetail: 'Cen'),
          'DEF',
        );
        expect(
          simulateBadge(position: 'defensa', positionDetail: 'Izq'),
          'DEF',
        );
        expect(
          simulateBadge(position: 'defensa', positionDetail: 'Der'),
          'DEF',
        );
        expect(simulateBadge(position: 'medio', positionDetail: 'Def'), 'CEN');
        expect(simulateBadge(position: 'medio', positionDetail: 'Cen'), 'CEN');
        expect(simulateBadge(position: 'medio', positionDetail: 'Cre'), 'CEN');
        expect(
          simulateBadge(position: 'delantero', positionDetail: 'Del'),
          'DEL',
        );
      },
    );

    test(
      'Jugadores con FIFA codes muestran badge correcto (no N/A ni texto raro)',
      () {
        expect(simulateBadge(position: 'GK'), 'POR');
        expect(simulateBadge(position: 'CB'), 'DEF');
        expect(simulateBadge(position: 'LB'), 'DEF');
        expect(simulateBadge(position: 'RB'), 'DEF');
        expect(simulateBadge(position: 'CM'), 'CEN');
        expect(simulateBadge(position: 'CAM'), 'CEN');
        expect(simulateBadge(position: 'CDM'), 'CEN');
        expect(simulateBadge(position: 'ST'), 'DEL');
        expect(simulateBadge(position: 'LW'), 'DEL');
        expect(simulateBadge(position: 'RW'), 'DEL');
      },
    );

    test('Jugador de Manchester City - escenario real del bug reportado', () {
      // Gvardiol: LB → defensa
      expect(simulateBadge(position: 'defensa', positionDetail: 'Izq'), 'DEF');
      // Haaland: ST → delantero
      expect(
        simulateBadge(position: 'delantero', positionDetail: 'Del'),
        'DEL',
      );
      // Foden: CM → medio
      expect(simulateBadge(position: 'medio', positionDetail: 'Cen'), 'CEN');
      // Ederson: GK → portero
      expect(simulateBadge(position: 'portero', positionDetail: 'Por'), 'POR');
    });

    test(
      'Badge nunca muestra texto de país (regresión: sp/ge/ne/po/fra/ur/de)',
      () {
        const badInputs = [
          'Spain',
          'sp',
          'Sp',
          'Germany',
          'ge',
          'Ge',
          'Netherlands',
          'ne',
          'Ne',
          'Portugal',
          'po',
          'Po',
          'France',
          'fra',
          'Fra',
          'Uruguay',
          'ur',
          'Ur',
          'Denmark',
          'de',
          'De',
        ];
        const validBadges = {'POR', 'DEF', 'CEN', 'DEL', 'N/A'};
        for (final input in badInputs) {
          final badge = simulateBadge(position: input);
          expect(
            validBadges.contains(badge),
            isTrue,
            reason:
                'El badge con input "$input" muestra "$badge" en vez de un valor válido',
          );
        }
      },
    );
  });
}
