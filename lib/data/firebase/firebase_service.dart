import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class FirebaseService {
  // Test mode flag
  final bool _testMode;

  FirebaseService({bool testMode = false}) : _testMode = testMode;

  bool get _firebaseReady {
    if (_testMode) return false;
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  bool get _cloudEnabled => !_testMode && _firebaseReady;

  FirebaseFirestore? get _firestore =>
      _cloudEnabled ? FirebaseFirestore.instance : null;
  FirebaseAuth? get _auth => _cloudEnabled ? FirebaseAuth.instance : null;

  static const String _guestUserIdKey = 'guest_user_id';
  final _uuid = const Uuid();
  String? _guestUserId;

  String? get currentUserId =>
      _testMode ? 'test_user' : _auth?.currentUser?.uid;
  User? get currentUser => _testMode ? null : _auth?.currentUser;

  /// User id usado para el scope local (SQLite/Drift).
  ///
  /// - Si hay usuario de Firebase autenticado: usa su uid.
  /// - Si no: usa un id de invitado persistente (SharedPreferences).
  ///
  /// Nota: NO usar este id para operaciones cloud; para eso usá [currentUserId].
  String? get localUserId =>
      _testMode ? 'test_user' : (_auth?.currentUser?.uid ?? _guestUserId);

  /// Asegura que exista un userId local de invitado (persistente).
  ///
  /// Llamar al iniciar la app (DataManager.initialize) para que los repos
  /// puedan usar [localUserId] sin depender de Firebase Auth.
  Future<void> ensureGuestUserId() async {
    if (_testMode) {
      _guestUserId = 'test_guest_user';
      return;
    }

    // Si hay usuario Firebase autenticado, no hace falta guest.
    final auth = _auth;
    if (auth?.currentUser != null) return;

    if (_guestUserId != null) return;

    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_guestUserIdKey);

    if (id == null) {
      id = 'guest_${_uuid.v4()}';
      await prefs.setString(_guestUserIdKey, id);
    }

    _guestUserId = id;
  }

  // ── Authentication ────────────────────────────────────────────────────────

  Future<UserCredential?> signInAnonymously() async {
    final auth = _auth;
    if (auth == null) return null;
    return await auth.signInAnonymously();
  }

  Future<UserCredential?> signInWithEmailAndPassword(
    String email,
    String password,
  ) async {
    final auth = _auth;
    if (auth == null) return null;
    return await auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<UserCredential?> createUserWithEmailAndPassword(
    String email,
    String password,
  ) async {
    final auth = _auth;
    if (auth == null) return null;
    return await auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<void> signOut() async {
    final auth = _auth;
    if (auth == null) return;
    await auth.signOut();
  }

  // ── Players Collections ───────────────────────────────────────────────────

  CollectionReference<Map<String, dynamic>> _playersCollection(String userId) {
    final firestore = _firestore;
    if (firestore == null) {
      throw StateError('Firebase no inicializado');
    }
    return firestore.collection('users').doc(userId).collection('players');
  }

  /// FIX-AUDIT-H1.2: normaliza los `Timestamp` de Firestore a `DateTime`.
  ///
  /// Los lectores crudos devolvían `doc.data()` sin convertir: sync_service
  /// hace `(data['updatedAt'] as DateTime?)` y con un Timestamp real lanzaba
  /// TypeError en la PRIMERA entidad → la fase de descarga del sync moría
  /// siempre que existieran datos en el cloud (la subida sí funcionaba).
  Map<String, dynamic> _normalizeTimestamps(Map<String, dynamic> data) {
    for (final key in data.keys.toList()) {
      final value = data[key];
      if (value is Timestamp) {
        data[key] = value.toDate();
      } else if (value is List) {
        data[key] = value
            .map((e) => e is Timestamp ? e.toDate() : e)
            .toList();
      }
    }
    return data;
  }

  // ── Save Player to Firebase ───────────────────────────────────────────────

  Future<void> savePlayer(
    String userId,
    Map<String, dynamic> playerData,
  ) async {
    if (!_cloudEnabled) return;
    final playerId = playerData['id'];
    await _playersCollection(userId).doc(playerId).set({
      ...playerData,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  // ── Get All Players from Firebase ─────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getAllPlayers(String userId) async {
    if (!_cloudEnabled) return [];
    final snapshot = await _playersCollection(userId).get();
    return snapshot.docs.map((doc) {
      final data = _normalizeTimestamps(doc.data());
      data['id'] = doc.id;
      return data;
    }).toList();
  }

  // ── Get Player by ID ──────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> getPlayer(
    String userId,
    String playerId,
  ) async {
    if (!_cloudEnabled) return null;
    final doc = await _playersCollection(userId).doc(playerId).get();
    if (!doc.exists) return null;
    final data = _normalizeTimestamps(doc.data()!);
    data['id'] = doc.id;
    return data;
  }

  // ── Delete Player ─────────────────────────────────────────────────────────

  Future<void> deletePlayer(String userId, String playerId) async {
    if (!_cloudEnabled) return;
    await _playersCollection(userId).doc(playerId).delete();
  }

  // ── Game State ────────────────────────────────────────────────────────────

  DocumentReference<Map<String, dynamic>> _gameStateDoc(String userId) {
    final firestore = _firestore;
    if (firestore == null) {
      throw StateError('Firebase no inicializado');
    }
    return firestore
        .collection('users')
        .doc(userId)
        .collection('gameState')
        .doc('current');
  }

  Future<void> saveGameState(
    String userId,
    Map<String, dynamic> gameStateData,
  ) async {
    if (!_cloudEnabled) return;
    await _gameStateDoc(userId).set({
      ...gameStateData,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<Map<String, dynamic>?> getGameState(String userId) async {
    if (!_cloudEnabled) return null;
    final doc = await _gameStateDoc(userId).get();
    final data = doc.data();
    return data == null ? null : _normalizeTimestamps(data);
  }

  // ── Player Skills ─────────────────────────────────────────────────────────

  CollectionReference<Map<String, dynamic>> _playerSkillsCollection(
    String userId,
    String playerId,
  ) {
    return _playersCollection(userId).doc(playerId).collection('skills');
  }

  Future<void> savePlayerSkills(
    String userId,
    String playerId,
    List<Map<String, dynamic>> skills,
  ) async {
    if (!_cloudEnabled) return;
    final firestore = _firestore;
    if (firestore == null) return;
    final batch = firestore.batch();
    final collection = _playerSkillsCollection(userId, playerId);

    // Delete existing skills first
    final existingSkills = await collection.get();
    for (var doc in existingSkills.docs) {
      batch.delete(doc.reference);
    }

    // Add new skills
    for (var skill in skills) {
      final docRef = collection.doc();
      batch.set(docRef, skill);
    }

    await batch.commit();
  }

  Future<List<Map<String, dynamic>>> getPlayerSkills(
    String userId,
    String playerId,
  ) async {
    if (!_cloudEnabled) return [];
    final snapshot = await _playerSkillsCollection(userId, playerId).get();
    return snapshot.docs.map((doc) {
      final data = doc.data();
      data['id'] = doc.id;
      return data;
    }).toList();
  }

  // ── Batch Operations ──────────────────────────────────────────────────────

  Future<void> batchSavePlayers(
    String userId,
    List<Map<String, dynamic>> players,
  ) async {
    if (!_cloudEnabled) return;
    final firestore = _firestore;
    if (firestore == null) return;
    final batch = firestore.batch();
    for (var player in players) {
      final docRef = _playersCollection(userId).doc(player['id']);
      batch.set(docRef, {
        ...player,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
    await batch.commit();
  }

  // ── Listen to Changes ─────────────────────────────────────────────────────

  Stream<List<Map<String, dynamic>>> watchPlayers(String userId) {
    if (!_cloudEnabled) return Stream.value([]);
    return _playersCollection(userId).snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = _normalizeTimestamps(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    });
  }

  Stream<Map<String, dynamic>?> watchGameState(String userId) {
    if (!_cloudEnabled) return Stream.value(null);
    return _gameStateDoc(userId).snapshots().map(
          (doc) => doc.data() == null ? null : _normalizeTimestamps(doc.data()!),
        );
  }

  // ── User Profile ──────────────────────────────────────────────────────────

  DocumentReference<Map<String, dynamic>> _userProfileDoc(String userId) {
    final firestore = _firestore;
    if (firestore == null) {
      throw StateError('Firebase no inicializado');
    }
    return firestore
        .collection('users')
        .doc(userId)
        .collection('profile')
        .doc('current');
  }

  Future<void> saveUserProfile(
    String userId,
    Map<String, dynamic> profileData,
  ) async {
    if (!_cloudEnabled) return;
    await _userProfileDoc(userId).set({
      ...profileData,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<Map<String, dynamic>?> getUserProfile(String userId) async {
    if (!_cloudEnabled) return null;
    final doc = await _userProfileDoc(userId).get();
    final data = doc.data();
    return data == null ? null : _normalizeTimestamps(data);
  }

  // ── Generic Collections (SYNC-15: tácticas, instalaciones, objetivos,
  //    transacciones). Los docs se guardan bajo users/{uid}/{colección}. ────

  CollectionReference<Map<String, dynamic>>? _userCollection(
    String userId,
    String name,
  ) {
    if (!_cloudEnabled) return null;
    final firestore = _firestore;
    if (firestore == null) return null;
    return firestore.collection('users').doc(userId).collection(name);
  }

  /// Guarda (merge) un documento por su campo 'id' y sella updatedAt.
  Future<void> saveDoc(
    String userId,
    String collection,
    Map<String, dynamic> data,
  ) async {
    final ref = _userCollection(userId, collection);
    if (ref == null) return;
    final id = data['id'];
    if (id == null || (id as String).isEmpty) return;
    await ref.doc(id).set({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<List<Map<String, dynamic>>> getAllDocs(
    String userId,
    String collection,
  ) async {
    final ref = _userCollection(userId, collection);
    if (ref == null) return [];
    final snapshot = await ref.get();
    return snapshot.docs.map((doc) {
      final data = _normalizeTimestamps(doc.data());
      data['id'] = doc.id;
      return data;
    }).toList();
  }
}
