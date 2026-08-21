/// ═══════════════════════════════════════════════════════════════════════════
/// TEST HELPERS - Utilidades para Tests E2E
/// ═══════════════════════════════════════════════════════════════════════════
///
/// Helpers para limpiar estado entre tests y evitar race conditions
library;

import 'package:futbol_manager/data/local/database.dart';

/// Limpia el estado de la base de datos entre tests
///
/// Llama este método en setUp() o tearDown() de tus tests para
/// evitar el warning:
/// "WARNING (drift): It looks like you've created the database class AppDatabase
///  multiple times. When these two databases use the same QueryExecutor, race
///  conditions will occur and might corrupt the database."
///
/// Ejemplo:
/// ```dart
/// void main() {
///   setUp(() {
///     resetDatabaseInstances();
///   });
///
///   testWidgets('Mi test', (tester) async {
///     // ... tu test
///   });
/// }
/// ```
void resetDatabaseInstances() {
  AppDatabase.resetInstances();
}
