import 'package:flutter/material.dart';
import '../logging/app_logger.dart';
import 'auth_session.dart';

/// AuthStateManager: Gestor centralizado de autenticación
/// ✅ ChangeNotifier para notificar cambios a toda la app
/// ✅ Único source of truth para el estado de autenticación
/// ✅ Validación y logging automático
class AuthStateManager extends ChangeNotifier {
  AuthSession? _session;

  AuthStateManager() {
    AppLogger.logInitialization('AuthStateManager');
  }

  // Getters
  AuthSession? get session => _session;
  bool get hasSession => _session != null;
  bool get isGuest => _session?.isGuest ?? false;
  String? get email => _session?.email;
  String get sessionLabel => _session?.label ?? 'No autenticado';

  /// Inicia sesión como invitado
  void continueAsGuest() {
    _updateSession(const AuthSession.guest(), 'continueAsGuest');
  }

  /// Inicia sesión con email
  void signInWithEmail(String? email) {
    if (email == null || email.isEmpty) {
      AppLogger.error('Email vacío en signInWithEmail', code: 'EMPTY_EMAIL');
      return;
    }
    _updateSession(AuthSession.email(email), 'signInWithEmail(email=$email)');
  }

  /// Inicia sesión con Google
  void signInWithGoogle({String? email}) {
    _updateSession(
      AuthSession.google(email: email),
      'signInWithGoogle(email=$email)',
    );
  }

  /// Cierra sesión
  void signOut() {
    _updateSession(null, 'signOut');
  }

  /// Actualiza la sesión con validación y notificación
  void _updateSession(AuthSession? newSession, String reason) {
    final oldSession = _session;

    // Si no hay cambio real, no hacer nada
    if (oldSession == newSession) return;

    _session = newSession;

    AppLogger.authStateChange(
      reason: reason,
      oldProvider: oldSession?.label,
      newProvider: newSession?.label,
      oldEmail: oldSession?.email,
      newEmail: newSession?.email,
    );

    // Notificar a todos los listeners
    notifyListeners();
  }
}

/// AuthStateScope: Widget para inyectar AuthStateManager en el árbol
class AuthStateScope extends InheritedNotifier<AuthStateManager> {
  const AuthStateScope({
    super.key,
    required AuthStateManager state,
    required super.child,
  }) : super(notifier: state);

  /// Obtiene el AuthStateManager del context
  static AuthStateManager of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AuthStateScope>();
    assert(
      scope != null,
      'AuthStateScope not found in widget tree. '
      'Make sure AuthStateScope is an ancestor of this widget.',
    );
    return scope!.notifier!;
  }

  /// Obtiene el AuthStateManager sin requerir que esté en el árbol
  static AuthStateManager? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<AuthStateScope>()
        ?.notifier;
  }
}
