/// OFFLINE-ONLY: servicio de "sincronización" convertido en no-op.
///
/// El juego es 100% local (SQLite/Drift) desde la eliminación de Firebase.
/// Se conserva la clase y [syncAll] porque decenas de repositorios y vistas
/// los invocan tras cada escritura; ahora son operaciones instantáneas que
/// devuelven éxito sin tocar la red.
class SyncService {
  SyncService();

  // Constructor for testing (mantiene la firma histórica)
  SyncService.test();

  /// No-op: ya no hay backend al que sincronizar.
  void startAutoSync({Duration interval = const Duration(minutes: 5)}) {}

  /// No-op.
  void dispose() {}

  /// No-op: siempre éxito inmediato. Los datos ya están persistidos en SQLite
  /// por el repositorio correspondiente antes de llamar aquí.
  Future<SyncResult> syncAll() async {
    return SyncResult.success();
  }

  /// No-op (antes subía el perfil al cloud).
  Future<void> syncUserProfile() async {}
}

/// Resultado de una operación de sync (se conserva por compatibilidad).
class SyncResult {
  final bool success;
  final String? message;

  SyncResult.success() : success = true, message = null;

  SyncResult.error(String error) : success = false, message = error;
}
