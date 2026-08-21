import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';
import 'package:shared_preferences/shared_preferences.dart';

class UserProfileRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final SyncService _syncService;
  final _uuid = const Uuid();

  static const String _guestUserIdKey = 'guest_user_id';

  UserProfileRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _firebaseService = firebaseService,
       _syncService = syncService;

  // ── Get or Create Local User ID ───────────────────────────────────────────

  Future<String> _getOrCreateUserId() async {
    // Primero intentar obtener el ID de Firebase
    final firebaseUserId = _firebaseService.currentUserId;
    if (firebaseUserId != null) {
      return firebaseUserId;
    }

    // Si no hay usuario de Firebase, usar un ID local persistente
    final prefs = await SharedPreferences.getInstance();
    String? guestUserId = prefs.getString(_guestUserIdKey);

    if (guestUserId == null) {
      guestUserId = 'guest_${_uuid.v4()}';
      await prefs.setString(_guestUserIdKey, guestUserId);
    }

    return guestUserId;
  }

  // ── Get User Profile ──────────────────────────────────────────────────────

  Future<db.UserProfile?> getUserProfile() async {
    final userId = await _getOrCreateUserId();
    return await _database.getUserProfile(userId);
  }

  // ── Save User Profile ─────────────────────────────────────────────────────

  Future<void> saveUserProfile({
    required String selectedTeamId,
    bool triggerSync = true,
  }) async {
    final userId = await _getOrCreateUserId();

    final existing = await _database.getUserProfile(userId);
    final now = DateTime.now();

    if (existing == null) {
      // Create new
      final profile = db.UserProfilesCompanion(
        id: drift.Value(_uuid.v4()),
        userId: drift.Value(userId),
        selectedTeamId: drift.Value(selectedTeamId),
        createdAt: drift.Value(now),
        updatedAt: drift.Value(now),
        isSynced: const drift.Value(false),
      );
      await _database.insertUserProfile(profile);
    } else {
      // Update existing
      final profile = db.UserProfilesCompanion(
        id: drift.Value(existing.id),
        userId: drift.Value(userId),
        selectedTeamId: drift.Value(selectedTeamId),
        createdAt: drift.Value(existing.createdAt),
        updatedAt: drift.Value(now),
        isSynced: const drift.Value(false),
      );
      await _database.updateUserProfile(profile);
    }

    // Trigger sync only if requested AND user is logged in to Firebase
    if (triggerSync && _firebaseService.currentUserId != null) {
      await _syncService.syncUserProfile();
    }
  }

  // ── Update Selected Team ──────────────────────────────────────────────────

  Future<void> updateSelectedTeam(String teamId) async {
    await saveUserProfile(selectedTeamId: teamId);
  }

  // ── Watch User Profile (Stream) ───────────────────────────────────────────

  Stream<db.UserProfile?> watchUserProfile() async* {
    final userId = await _getOrCreateUserId();

    await for (final profiles
        in _database.select(_database.userProfiles).watch()) {
      try {
        yield profiles.firstWhere((p) => p.userId == userId);
      } catch (e) {
        yield null;
      }
    }
  }

  // ── Sync User Profile ─────────────────────────────────────────────────────

  Future<void> syncUserProfile() async {
    await _syncService.syncUserProfile();
  }
}
