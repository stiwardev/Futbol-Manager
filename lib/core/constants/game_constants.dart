/// Constantes globales de diseño del juego.
///
/// FIX-AUDIT-VIS-5: el número de jornadas ('/38') estaba hardcodeado como
/// literal en múltiples vistas; centralizado para que un futuro cambio de
/// formato de liga sea una edición de una línea.
class GameConstants {
  GameConstants._();

  /// Jornadas totales de la liga (20 equipos ida+vuelta → 38).
  static const int totalGameweeks = 38;
}
