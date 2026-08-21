import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class NewsRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final SyncService _syncService;
  final _uuid = const Uuid();

  NewsRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _firebaseService = firebaseService,
       _syncService = syncService;

  // ── Create News ───────────────────────────────────────────────────────────

  Future<String> createNews({
    required String newsType,
    required String category,
    required String title,
    required String body,
    String? imageUrl,
    String? relatedEntityId,
    bool isRead = false,
    int priority = 1,
    String? publishDate,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final newsId = _uuid.v4();
    final now = DateTime.now();

    final news = db.NewsItemsCompanion(
      id: drift.Value(newsId),
      userId: drift.Value(userId),
      newsType: drift.Value(newsType),
      category: drift.Value(category),
      title: drift.Value(title),
      body: drift.Value(body),
      imageUrl: drift.Value(imageUrl),
      relatedEntityId: drift.Value(relatedEntityId),
      isRead: drift.Value(isRead),
      priority: drift.Value(priority),
      publishDate: drift.Value(
        publishDate != null ? DateTime.parse(publishDate) : now,
      ),
      createdAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertNews(news);
    await _syncService.syncAll();

    return newsId;
  }

  // ── Get News ──────────────────────────────────────────────────────────────

  Future<db.NewsItem?> getNews(String id) async {
    return await _database.getNews(id);
  }

  // ── Get All News ──────────────────────────────────────────────────────────

  Future<List<db.NewsItem>> getAllNews() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.newsItems)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.publishDate)]))
        .get();
  }

  // ── Get Unread News ───────────────────────────────────────────────────────

  Future<List<db.NewsItem>> getUnreadNews() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.newsItems)
          ..where((tbl) => tbl.userId.equals(userId) & tbl.isRead.equals(false))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.publishDate)]))
        .get();
  }

  // ── Get News By Type ──────────────────────────────────────────────────────

  Future<List<db.NewsItem>> getNewsByType(String newsType) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.newsItems)
          ..where(
            (tbl) => tbl.userId.equals(userId) & tbl.newsType.equals(newsType),
          )
          ..orderBy([(t) => drift.OrderingTerm.desc(t.publishDate)]))
        .get();
  }

  // ── Get News By Category ──────────────────────────────────────────────────

  Future<List<db.NewsItem>> getNewsByCategory(String category) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.newsItems)
          ..where(
            (tbl) => tbl.userId.equals(userId) & tbl.category.equals(category),
          )
          ..orderBy([(t) => drift.OrderingTerm.desc(t.publishDate)]))
        .get();
  }

  // ── Get Recent News ───────────────────────────────────────────────────────

  Future<List<db.NewsItem>> getRecentNews(int limit) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.newsItems)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.publishDate)])
          ..limit(limit))
        .get();
  }

  // ── Mark As Read ──────────────────────────────────────────────────────────

  Future<void> markAsRead(String id) async {
    final existing = await getNews(id);
    if (existing == null) throw Exception('News not found');

    final updated = db.NewsItemsCompanion(
      id: drift.Value(id),
      userId: drift.Value(existing.userId),
      newsType: drift.Value(existing.newsType),
      category: drift.Value(existing.category),
      title: drift.Value(existing.title),
      body: drift.Value(existing.body),
      imageUrl: drift.Value(existing.imageUrl),
      relatedEntityId: drift.Value(existing.relatedEntityId),
      isRead: const drift.Value(true),
      priority: drift.Value(existing.priority),
      publishDate: drift.Value(existing.publishDate),
      createdAt: drift.Value(existing.createdAt),
      isSynced: const drift.Value(false),
    );

    await _database.updateNews(updated);
    await _syncService.syncAll();
  }

  // ── Get Unread Count ──────────────────────────────────────────────────────

  Future<int> getUnreadCount() async {
    final unread = await getUnreadNews();
    return unread.length;
  }

  // ── Watch News (Stream) ───────────────────────────────────────────────────

  Stream<List<db.NewsItem>> watchNews() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.newsItems)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.publishDate)]))
        .watch();
  }
  // ── Watch World/League News (Noticias) — excludes personal club messages ─

  /// Solo noticias nacionales e internacionales de la liga.
  /// Excluye mensajes personales del club como 'welcome'.
  static const _worldNewsTypes = [
    'result',
    'rumor',
    'award',
    'record',
    'summary',
    'transfer',
    'injury',
  ];

  Stream<List<db.NewsItem>> watchWorldNews() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.newsItems)
          ..where(
            (tbl) =>
                tbl.userId.equals(userId) & tbl.newsType.isIn(_worldNewsTypes),
          )
          ..orderBy([(t) => drift.OrderingTerm.desc(t.publishDate)]))
        .watch();
  }
  // ── Watch Unread Count (Stream) ───────────────────────────────────────────

  Stream<int> watchUnreadCount() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value(0);

    return (_database.select(
          _database.newsItems,
        )..where((tbl) => tbl.userId.equals(userId) & tbl.isRead.equals(false)))
        .watch()
        .map((news) => news.length);
  }

  // ── Delete News ───────────────────────────────────────────────────────────

  Future<void> deleteNews(String id) async {
    await _database.deleteNews(id);
    await _syncService.syncAll();
  }

  // ── Delete All News ───────────────────────────────────────────────────────

  Future<void> deleteAllNews() async {
    final allNews = await getAllNews();
    for (final news in allNews) {
      await deleteNews(news.id);
    }
  }
}
