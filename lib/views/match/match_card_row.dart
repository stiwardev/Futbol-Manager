import 'package:flutter/material.dart';
import '../../core/utils/responsive.dart';

class MatchCardRow extends StatelessWidget {
  const MatchCardRow({
    super.key,
    required this.homeYellow,
    required this.homeRed,
    required this.awayYellow,
    required this.awayRed,
    required this.textP,
  });

  final int homeYellow, homeRed, awayYellow, awayRed;
  final Color textP;

  @override
  Widget build(BuildContext context) {
    final r = Responsive.of(context);
    Widget card(int count, Color color, String name) {
      return Semantics(
        label: '$name: $count',
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: r.s(10),
              height: r.s(14),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
                border: Border.all(color: Colors.black26, width: 0.5),
              ),
            ),
            SizedBox(width: r.s(3)),
            Text(
              '$count',
              style: TextStyle(
                fontSize: r.sp(13),
                fontWeight: FontWeight.bold,
                color: textP,
              ),
            ),
          ],
        ),
      );
    }

    Widget side(int yellow, int red) {
      // Cada tarjeta y su cantidad forman una unidad. Con texto grande
      // pueden ocupar dos líneas sin invadir la columna del rival.
      return Expanded(
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: r.s(6),
          runSpacing: r.s(4),
          children: [
            if (yellow > 0) card(yellow, Colors.amber, 'Amarillas'),
            if (red > 0) card(red, Colors.red, 'Rojas'),
            if (yellow == 0 && red == 0)
              Text(
                '-',
                style: TextStyle(fontSize: r.sp(16), color: textP),
              ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          side(homeYellow, homeRed),
          Expanded(
            flex: 2,
            child: Text(
              'Tarjetas',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: r.sp(14), color: textP),
            ),
          ),
          side(awayYellow, awayRed),
        ],
      ),
    );
  }
}
