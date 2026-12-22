import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/views/match/match_card_row.dart';

void main() {
  for (final width in [320.0, 390.0, 432.0]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('Tarjetas de ambos equipos a $width px y escala $scale', (
        t,
      ) async {
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 800),
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: width - 80,
                    child: const MatchCardRow(
                      homeYellow: 4,
                      homeRed: 1,
                      awayYellow: 10,
                      awayRed: 2,
                      textP: Colors.black,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(t.takeException(), isNull);
        for (final value in ['Tarjetas', '1', '2', '4', '10']) {
          expect(find.text(value), findsOneWidget);
        }
      });
    }
  }
}
