import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';

class PlayerRelationshipsRepository {
  final db.AppDatabase database;
  final FirebaseService firebaseService;
  final _uuid = const Uuid();

  PlayerRelationshipsRepository({
    required this.database,
    required this.firebaseService,
  });

  /// USERID-FIX: todas las consultas filtran por el usuario local. La tabla
  /// tiene columna userId pero NINGÚN método la usaba → la química de equipo
  /// promediaba relaciones de TODAS las partidas que hayan pasado por esta
  /// instalación.
  Expression<bool> _userFilter(db.$PlayerRelationshipsTable r) {
    final userId = firebaseService.localUserId;
    // Sin sesión no puede haber relaciones propias; devolver vacío vía
    // filtro imposible en vez de lanzar (los watchers son streams vivos).
    return userId == null
        ? const Constant(false)
        : r.userId.equals(userId);
  }

  /// SYM-FIX: una relación puede existir como (A,B) o como (B,A). Antes
  /// este repo SOLO consultaba player1Id: una relación creada consultando
  /// desde B quedaba invisible al consultar desde A (el repo de morale sí
  /// consulta ambas orientaciones). Ahora toda lectura es simétrica.
  Expression<bool> _involvingPlayer(
    db.$PlayerRelationshipsTable r,
    String id,
  ) {
    return r.player1Id.equals(id) | r.player2Id.equals(id);
  }

  // ── Watch All Relationships ─────────────────────────────────────────────

  Stream<List<db.PlayerRelationship>> watchPlayerRelationships() {
    return (database.select(
      database.playerRelationships,
    )..where(_userFilter)).watch();
  }

  // ── Watch Relationships for a Player ────────────────────────────────────

  Stream<List<db.PlayerRelationship>> watchRelationshipsForPlayer(
    String playerId,
  ) {
    return (database.select(
      database.playerRelationships,
    )..where((r) => _userFilter(r) & _involvingPlayer(r, playerId))).watch();
  }

  // ── Get Relationship between two players ────────────────────────────────

  Future<db.PlayerRelationship?> getRelationship(
    String playerId,
    String targetPlayerId,
  ) async {
    return (database.select(database.playerRelationships)..where(
          (r) =>
              _userFilter(r) &
              ((_involvingPlayer(r, playerId)) & (_involvingPlayer(r, targetPlayerId))),
        ))
        .getSingleOrNull();
  }

  // ── Get All Relationships for Player ────────────────────────────────────

  Future<List<db.PlayerRelationship>> getRelationshipsForPlayer(
    String playerId,
  ) async {
    return (database.select(
      database.playerRelationships,
    )..where((r) => _userFilter(r) & _involvingPlayer(r, playerId))).get();
  }

  // ── Create or Update Relationship ───────────────────────────────────────

  Future<void> upsertRelationship(db.PlayerRelationshipsCompanion data) async {
    await database
        .into(database.playerRelationships)
        .insertOnConflictUpdate(data);
  }

  // ── Update Relationship Level ───────────────────────────────────────────

  Future<void> updateRelationshipLevel(
    String relationshipId,
    int newLevel,
  ) async {
    await (database.update(
      database.playerRelationships,
    )..where((r) => r.id.equals(relationshipId))).write(
      db.PlayerRelationshipsCompanion(
        strength: Value(newLevel),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  // ── Improve Relationship (Training Together, etc) ───────────────────────

  Future<void> improveRelationship(
    String playerId,
    String targetPlayerId,
    int amount,
  ) async {
    final existing = await getRelationship(playerId, targetPlayerId);

    if (existing != null) {
      final newLevel = (existing.strength + amount).clamp(0, 100);
      await updateRelationshipLevel(existing.id, newLevel);
    } else {
      // Create new relationship
      // DAT-10-FIX: userId real y UUID (antes 'default_user' hardcodeado →
      // las relaciones eran invisibles para el resto de repos que filtran por
      // localUserId, y el id por epochMs podía colisionar).
      // USERID-FIX: sin sesión es un error real, ya no se fabrica un userId
      // falso que ningún filtro encontraría jamás.
      final userId = firebaseService.localUserId;
      if (userId == null || userId.isEmpty) {
        throw Exception(
          'improveRelationship: sin userId disponible (sesión no inicializada)',
        );
      }
      final newId = _uuid.v4();
      await upsertRelationship(
        db.PlayerRelationshipsCompanion.insert(
          id: newId,
          player1Id: playerId,
          player2Id: targetPlayerId,
          userId: userId,
          strength: Value(amount.clamp(0, 100)),
          relationshipType: 'neutral',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
    }
  }

  // ── Worsen Relationship (Conflict, etc) ─────────────────────────────────

  Future<void> worsenRelationship(
    String playerId,
    String targetPlayerId,
    int amount,
  ) async {
    await improveRelationship(playerId, targetPlayerId, -amount);
  }

  // ── Get Team Chemistry Score ────────────────────────────────────────────

  /// DYNAMICS-FIX: top de relaciones (mejores amistades o rivalidades) con
  /// filtro userId. La pantalla de dinámica consultaba la tabla directamente
  /// SIN filtro → mezclaba relaciones de partidas anteriores del dispositivo.
  Future<List<db.PlayerRelationship>> getTopRelationships({
    bool weakestFirst = false,
    int limit = 5,
  }) async {
    return (database.select(database.playerRelationships)
          ..where(_userFilter)
          ..orderBy([
            (r) => weakestFirst
                ? OrderingTerm.asc(r.strength)
                : OrderingTerm.desc(r.strength),
          ])
          ..limit(limit))
        .get();
  }

  Future<double> getTeamChemistryScore() async {
    final allRelationships = await (database.select(
      database.playerRelationships,
    )..where(_userFilter)).get();

    if (allRelationships.isEmpty) return 50.0;

    final sum = allRelationships.fold<int>(0, (sum, rel) => sum + rel.strength);

    return (sum / allRelationships.length).clamp(0.0, 100.0);
  }

  // ── Get Best Friends (Top 5 relationships) ──────────────────────────────

  Future<List<db.PlayerRelationship>> getBestFriends(String playerId) async {
    return (database.select(database.playerRelationships)
          ..where((r) => _userFilter(r) & _involvingPlayer(r, playerId))
          ..orderBy([(r) => OrderingTerm.desc(r.strength)])
          ..limit(5))
        .get();
  }

  // ── Get Rivals (Bottom 5 relationships) ─────────────────────────────────

  Future<List<db.PlayerRelationship>> getRivals(String playerId) async {
    return (database.select(database.playerRelationships)
          ..where((r) => _userFilter(r) & _involvingPlayer(r, playerId))
          ..orderBy([(r) => OrderingTerm.asc(r.strength)])
          ..limit(5))
        .get();
  }

  // ── Delete Relationship ─────────────────────────────────────────────────

  Future<void> deleteRelationship(String relationshipId) async {
    await (database.delete(
      database.playerRelationships,
    )..where((r) => r.id.equals(relationshipId))).go();
  }

  // ── Delete All Relationships for Player ─────────────────────────────────

  Future<void> deleteAllRelationshipsForPlayer(String playerId) async {
    await (database.delete(database.playerRelationships)
          ..where((r) => _userFilter(r) & _involvingPlayer(r, playerId)))
        .go();
  }
}
