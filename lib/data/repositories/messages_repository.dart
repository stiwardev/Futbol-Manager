import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class MessagesRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final SyncService _syncService;
  final _uuid = const Uuid();

  MessagesRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _firebaseService = firebaseService,
       _syncService = syncService;

  // ── Create Message ────────────────────────────────────────────────────────

  Future<String> createMessage({
    required String messageType,
    required String title,
    required String body,
    required String senderName,
    String? senderClubId,
    int priority = 0,
    bool isRead = false,
    bool requiresResponse = false,
    String? relatedEntityId,
    int? amount,
    String? sentDate,
    String? expiryDate,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final messageId = _uuid.v4();
    final now = DateTime.now();

    final message = db.MessagesCompanion(
      id: drift.Value(messageId),
      userId: drift.Value(userId),
      messageType: drift.Value(messageType),
      title: drift.Value(title),
      body: drift.Value(body),
      senderName: drift.Value(senderName),
      senderClubId: drift.Value(senderClubId),
      priority: drift.Value(priority),
      isRead: drift.Value(isRead),
      requiresResponse: drift.Value(requiresResponse),
      relatedEntityId: drift.Value(relatedEntityId),
      amount: drift.Value(amount),
      sentDate: drift.Value(sentDate ?? now.toIso8601String().substring(0, 10)),
      expiryDate: drift.Value(expiryDate),
      createdAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertMessage(message);
    await _syncService.syncAll();

    return messageId;
  }

  // ── Get Message ───────────────────────────────────────────────────────────

  Future<db.Message?> getMessage(String id) async {
    return await _database.getMessage(id);
  }

  // ── Get All Messages ──────────────────────────────────────────────────────

  Future<List<db.Message>> getAllMessages() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.messages)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.sentDate)]))
        .get();
  }

  // ── Get Unread Messages ───────────────────────────────────────────────────

  Future<List<db.Message>> getUnreadMessages() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.messages)
          ..where((tbl) => tbl.userId.equals(userId) & tbl.isRead.equals(false))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.sentDate)]))
        .get();
  }

  // ── Get Messages By Type ──────────────────────────────────────────────────

  Future<List<db.Message>> getMessagesByType(String messageType) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.messages)
          ..where(
            (tbl) =>
                tbl.userId.equals(userId) & tbl.messageType.equals(messageType),
          )
          ..orderBy([(t) => drift.OrderingTerm.desc(t.sentDate)]))
        .get();
  }

  // ── Get Messages Requiring Response ───────────────────────────────────────

  Future<List<db.Message>> getMessagesRequiringResponse() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.messages)..where(
          (tbl) =>
              tbl.userId.equals(userId) & tbl.requiresResponse.equals(true),
        ))
        .get();
  }

  // ── Mark As Read ──────────────────────────────────────────────────────────

  Future<void> markAsRead(String id) async {
    final existing = await getMessage(id);
    if (existing == null) throw Exception('Message not found');

    final updated = db.MessagesCompanion(
      id: drift.Value(id),
      userId: drift.Value(existing.userId),
      messageType: drift.Value(existing.messageType),
      title: drift.Value(existing.title),
      body: drift.Value(existing.body),
      senderName: drift.Value(existing.senderName),
      senderClubId: drift.Value(existing.senderClubId),
      priority: drift.Value(existing.priority),
      isRead: const drift.Value(true),
      requiresResponse: drift.Value(existing.requiresResponse),
      relatedEntityId: drift.Value(existing.relatedEntityId),
      amount: drift.Value(existing.amount),
      sentDate: drift.Value(existing.sentDate),
      expiryDate: drift.Value(existing.expiryDate),
      createdAt: drift.Value(existing.createdAt),
      isSynced: const drift.Value(false),
    );

    await _database.updateMessage(updated);
    await _syncService.syncAll();
  }

  // ── Mark All As Read ──────────────────────────────────────────────────────

  Future<void> markAllAsRead() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return;

    // Batch update all unread messages in a single DB write, then sync once
    await (_database.update(
          _database.messages,
        )..where((tbl) => tbl.userId.equals(userId) & tbl.isRead.equals(false)))
        .write(
          const db.MessagesCompanion(
            isRead: drift.Value(true),
            isSynced: drift.Value(false),
          ),
        );
    await _syncService.syncAll();
  }

  // ── Get Unread Count ──────────────────────────────────────────────────────

  Future<int> getUnreadCount() async {
    final unread = await getUnreadMessages();
    return unread.length;
  }

  // ── Watch Messages (Stream) ───────────────────────────────────────────────

  Stream<List<db.Message>> watchMessages() {
    // Use localUserId so guest users (no Firebase auth) can also see their messages
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.messages)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.sentDate)]))
        .watch();
  }

  // ── Watch Unread Count (Stream) ───────────────────────────────────────────

  Stream<int> watchUnreadCount() {
    // Use localUserId so guest users can also get unread counts
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value(0);

    return (_database.select(
          _database.messages,
        )..where((tbl) => tbl.userId.equals(userId) & tbl.isRead.equals(false)))
        .watch()
        .map((messages) => messages.length);
  }

  // ── Delete Message ────────────────────────────────────────────────────────

  Future<void> deleteMessage(String id) async {
    await _database.deleteMessage(id);
    await _syncService.syncAll();
  }

  // ── Delete All Messages ───────────────────────────────────────────────────

  Future<void> deleteAllMessages() async {
    final messages = await getAllMessages();
    for (final message in messages) {
      await deleteMessage(message.id);
    }
  }

  // ── Delete Messages By Type ───────────────────────────────────────────────

  Future<void> deleteMessagesByType(String messageType) async {
    final messages = await getMessagesByType(messageType);
    for (final message in messages) {
      await _database.deleteMessage(message.id);
    }
    if (messages.isNotEmpty) {
      await _syncService.syncAll();
    }
  }
}
