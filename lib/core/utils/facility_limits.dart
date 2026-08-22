/// FAC-LIMITS: fuente única de verdad para límites y costes de instalaciones.
///
/// BUG24-FIX: Cantera usaba su propia tabla fija e Infraestructura un
/// incremental ×1.5 sobre el coste almacenado → precios divergentes para la
/// MISMA instalación, y desde Infraestructura se podía superar el nivel máximo
/// de la academia sin control.
class FacilityLimits {
  FacilityLimits._();

  /// Nivel máximo de la cantera (mismo tope que aplica YouthAcademyScreen).
  static const int academyMaxLevel = 5;

  /// Coste en €M de subir la academia DEL nivel key AL key+1.
  static const Map<int, int> academyUpgradeCosts = {1: 8, 2: 15, 3: 25, 4: 40};

  /// Coste de subir desde [currentLevel]; null si ya está al máximo.
  static int? academyNextCost(int currentLevel) =>
      academyUpgradeCosts[currentLevel];

  /// Multiplicador de encarecimiento para instalaciones genéricas.
  static const double genericUpgradeGrowth = 1.5;
}
