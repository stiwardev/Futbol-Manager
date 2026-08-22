import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../../core/logging/app_logger.dart';

/// OFFLINE-ONLY: servicio de "sincronización" convertido en no-op.
///
/// El juego es 100% local (SQLite/Drift) desde la eliminación de Firebase.
/// Se conserva la clase, sus constructores y [syncAll] porque decenas de
/// repositorios y vistas los invocan tras cada escritura; ahora son
/// operaciones instantáneas que devuelven éxito sin tocar la red.
class SyncService {
  // Test mode flag
  final bool _testMode;

  SyncService({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
  }) : _testMode = false;

  // Constructor for testing (mantiene la firma histórica)
  SyncService.test({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
  }) : _testMode = true;

  /// No-op: ya no hay backend al que sincronizar.
  void startAutoSync({Duration interval = const Duration(minutes: 5)}) {}

  /// No-op.
  void stopAutoSync() {}

  /// No-op: siempre éxito inmediato. Los datos ya están persistidos en SQLite
  /// por el repositorio correspondiente antes de llamar aquí.
  Future<SyncResult> syncAll() async {
    if (!_testMode) {
      AppLogger.dataOperation(
        operation: 'SYNC',
        entity: 'LocalOnly',
        details: 'syncAll no-op (juego 100% local)',
      );
    }
    return SyncResult.success();
  }

  /// No-op (antes subía el perfil al cloud).
  Future<void> syncUserProfile() async {}

  /// No-op.
  void dispose() {}
}

/// Resultado de una operación de sync (se conserva por compatibilidad).
class SyncResult {
  final bool success;
  final String? message;

  SyncResult.success() : success = true, message = null;

  SyncResult.error(String error) : success = false, message = error;

  SyncResult.alreadySyncing()
    : success = false,
      message = 'Sync already in progress';

  SyncResult.noUser() : success = false, message = 'No user logged in';

  SyncResult.offline() : success = false, message = 'No internet connection';
}
