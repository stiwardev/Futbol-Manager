import 'package:flutter/material.dart';

/// Bandera de país dibujada vectorialmente.
///
/// No usa emojis (Windows no renderiza emojis de bandera: muestra "ES",
/// "DE"...) ni PNGs de assets (la carpeta flags/ nunca existió). Las 5
/// banderas del juego son diseños geométricos simples, así que se pintan
/// con Canvas: nítidas a cualquier tamaño y sin dependencias.
class CountryFlag extends StatelessWidget {
  final String countryId;
  final double size;
  final double borderRadius;

  const CountryFlag({
    super.key,
    required this.countryId,
    this.size = 48,
    this.borderRadius = 6,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size,
        height: size * 0.75,
        child: CustomPaint(painter: _FlagPainter(countryId)),
      ),
    );
  }
}

class _FlagPainter extends CustomPainter {
  final String countryId;
  _FlagPainter(this.countryId);

  // Colores oficiales aproximados
  static const _esRed = Color(0xFFAA151B);
  static const _esYellow = Color(0xFFF1BF00);
  static const _enRed = Color(0xFFCE1124);
  static const _deBlack = Color(0xFF000000);
  static const _deRed = Color(0xFFDD0000);
  static const _deGold = Color(0xFFFFCE00);
  static const _itGreen = Color(0xFF009246);
  static const _itRed = Color(0xFFCE2B37);
  static const _frBlue = Color(0xFF0055A4);
  static const _frRed = Color(0xFFEF4135);
  static const _white = Color(0xFFFFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    switch (countryId) {
      case 'spain':
        _horizontalStripes(canvas, size, [
          (_esRed, 0.25),
          (_esYellow, 0.5),
          (_esRed, 0.25),
        ]);
      case 'germany':
        _horizontalStripes(canvas, size, [
          (_deBlack, 1 / 3),
          (_deRed, 1 / 3),
          (_deGold, 1 / 3),
        ]);
      case 'italy':
        _verticalStripes(canvas, size, [_itGreen, _white, _itRed]);
      case 'france':
        _verticalStripes(canvas, size, [_frBlue, _white, _frRed]);
      case 'england':
        canvas.drawRect(Offset.zero & size, Paint()..color = _white);
        final crossPaint = Paint()..color = _enRed;
        final barW = size.width * 0.16;
        final barH = size.height * 0.20;
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(size.width / 2, size.height / 2),
            width: barW,
            height: size.height,
          ),
          crossPaint,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(size.width / 2, size.height / 2),
            width: size.width,
            height: barH,
          ),
          crossPaint,
        );
      default:
        canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF444A66));
    }

    // Borde sutil para que las banderas con blanco no se pierdan sobre el
    // fondo oscuro de la pantalla.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.35),
    );
  }

  void _horizontalStripes(Canvas canvas, Size size, List<(Color, double)> stripes) {
    var y = 0.0;
    for (final (color, fraction) in stripes) {
      final h = size.height * fraction;
      canvas.drawRect(
        Rect.fromLTWH(0, y, size.width, h),
        Paint()..color = color,
      );
      y += h;
    }
  }

  void _verticalStripes(Canvas canvas, Size size, List<Color> colors) {
    final w = size.width / colors.length;
    for (var i = 0; i < colors.length; i++) {
      canvas.drawRect(
        Rect.fromLTWH(i * w, 0, w + 0.5, size.height),
        Paint()..color = colors[i],
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FlagPainter oldDelegate) =>
      oldDelegate.countryId != countryId;
}
