/// OFFLINE-ONLY: sesión local única. Antes soportaba proveedores
/// email/google de Firebase Auth; desde su eliminación solo existe el modo
/// local (progreso guardado en este dispositivo).
class AuthSession {
  const AuthSession.guest();

  bool get isGuest => true;

  String get label => 'Modo local';
}
