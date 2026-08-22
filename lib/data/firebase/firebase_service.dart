import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Servicio de identidad LOCAL.
///
/// OFFLINE-ONLY: el juego es 100% local (SQLite/Drift). Antes envolvía
/// Firebase Auth/Firestore; desde la eliminación de Firebase solo gestiona el
/// id de usuario local persistente que usa cada repositorio para scoping.
///
/// Se conserva el nombre [FirebaseService] para no reescribir las llamadas de
/// los repositorios y tests existentes (`dataManager.firebaseService...`).
class FirebaseService {
  // Test mode flag
  final bool _testMode;

  FirebaseService({bool testMode = false}) : _testMode = testMode;

  static const String _guestUserIdKey = 'guest_user_id';
  final _uuid = const Uuid();
  String? _guestUserId;

  /// Id de usuario usado como clave de scope en la BD local.
  ///
  /// En test mode devuelve 'test_user' (igual que antes) para que los tests
  /// sean deterministas.
  String? get currentUserId => _testMode ? 'test_user' : _guestUserId;

  /// User id usado para el scope local (SQLite/Drift).
  String? get localUserId => _testMode ? 'test_user' : _guestUserId;

  /// Asegura que exista un userId local persistente.
  ///
  /// Llamar al iniciar la app (DataManager.initialize) para que los repos
  /// puedan usar [localUserId] sin más configuración.
  Future<void> ensureGuestUserId() async {
    if (_testMode) {
      _guestUserId ??= 'test_guest_user';
      return;
    }

    if (_guestUserId != null) return;

    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_guestUserIdKey);

    if (id == null) {
      id = 'guest_${_uuid.v4()}';
      await prefs.setString(_guestUserIdKey, id);
    }

    _guestUserId = id;
  }
}
