import '../local/database.dart' as db;
import '../../core/logging/app_logger.dart';
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class TransferOfferRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final SyncService _syncService;
  final _uuid = const Uuid();

  TransferOfferRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _firebaseService = firebaseService,
       _syncService = syncService;

  // ── Create Transfer Offer ─────────────────────────────────────────────────

  Future<String> createTransferOffer({
    required String playerId,
    required String fromClubId,
    required String fromClubName,
    required String toClubId,
    required String toClubName,
    required String offerType,
    required int transferFee,
    int proposedSalary = 0,
    String? bonuses,
    String status = 'pending',
    String? offerDate,
    String? expiryDate,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final offerId = _uuid.v4();
    final now = DateTime.now();
    final expiry =
        expiryDate ??
        DateTime.now()
            .add(const Duration(days: 7))
            .toIso8601String()
            .substring(0, 10);

    final offer = db.TransferOffersCompanion(
      id: drift.Value(offerId),
      playerId: drift.Value(playerId),
      userId: drift.Value(userId),
      fromClubId: drift.Value(fromClubId),
      fromClubName: drift.Value(fromClubName),
      toClubId: drift.Value(toClubId),
      toClubName: drift.Value(toClubName),
      offerType: drift.Value(offerType),
      transferFee: drift.Value(transferFee),
      proposedSalary: drift.Value(proposedSalary),
      bonuses: drift.Value(bonuses),
      status: drift.Value(status),
      offerDate: drift.Value(
        offerDate ?? now.toIso8601String().substring(0, 10),
      ),
      expiryDate: drift.Value(expiry),
      // Inicializar respuestas como 'pending' para que se procesen después de los partidos
      clubResponse: const drift.Value('pending'),
      playerResponse: const drift.Value('pending'),
      matchesProcessed: const drift.Value(0),
      daysUntilResponse: const drift.Value(
        3,
      ), // 3 partidos hasta que el club responda
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertTransferOffer(offer);
    await _syncService.syncAll();

    return offerId;
  }

  // ── Get Transfer Offer ────────────────────────────────────────────────────

  Future<db.TransferOffer?> getTransferOffer(String id) async {
    return await _database.getTransferOffer(id);
  }

  // ── Get All Transfer Offers ───────────────────────────────────────────────

  Future<List<db.TransferOffer>> getAllTransferOffers() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.transferOffers)
          ..where((tbl) => tbl.isActive.equals(true))
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.offerDate)]))
        .get();
  }

  // ── Get Pending Offers ────────────────────────────────────────────────────

  Future<List<db.TransferOffer>> getPendingOffers() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.transferOffers)..where(
          (tbl) =>
              tbl.isActive.equals(true) &
              tbl.userId.equals(userId) &
              tbl.status.equals('pending'),
        ))
        .get();
  }

  // ── Get Incoming Offers ───────────────────────────────────────────────────

  Future<List<db.TransferOffer>> getIncomingOffers(String clubId) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.transferOffers)..where(
          (tbl) =>
              tbl.isActive.equals(true) &
              tbl.userId.equals(userId) &
              tbl.toClubId.equals(clubId) &
              tbl.offerType.equals('incoming'),
        ))
        .get();
  }

  // ── Get Outgoing Offers ───────────────────────────────────────────────────

  Future<List<db.TransferOffer>> getOutgoingOffers(String clubId) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.transferOffers)..where(
          (tbl) =>
              tbl.isActive.equals(true) &
              tbl.userId.equals(userId) &
              tbl.fromClubId.equals(clubId) &
              tbl.offerType.equals('outgoing'),
        ))
        .get();
  }

  // ── Get Offers For Player ─────────────────────────────────────────────────

  Future<List<db.TransferOffer>> getOffersForPlayer(String playerId) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.transferOffers)..where(
          (tbl) =>
              tbl.isActive.equals(true) &
              tbl.userId.equals(userId) &
              tbl.playerId.equals(playerId),
        ))
        .get();
  }

  // ── Update Transfer Offer ─────────────────────────────────────────────────

  Future<void> updateTransferOffer(
    String id, {
    int? transferFee,
    int? proposedSalary,
    String? bonuses,
    String? status,
    String? expiryDate,
    // TIMEOUT-FIX: permitir resetear el contador de jornadas procesadas
    // (matchesProcessed) al renegociar/mejorar una oferta, para que el
    // auto-timeout no la rechace a los pocos días.
    int? matchesProcessed,
  }) async {
    final existing = await getTransferOffer(id);
    if (existing == null) throw Exception('Transfer offer not found');

    final updated = db.TransferOffersCompanion(
      id: drift.Value(id),
      playerId: drift.Value(existing.playerId),
      userId: drift.Value(existing.userId),
      fromClubId: drift.Value(existing.fromClubId),
      fromClubName: drift.Value(existing.fromClubName),
      toClubId: drift.Value(existing.toClubId),
      toClubName: drift.Value(existing.toClubName),
      offerType: drift.Value(existing.offerType),
      transferFee: drift.Value(transferFee ?? existing.transferFee),
      proposedSalary: drift.Value(proposedSalary ?? existing.proposedSalary),
      bonuses: drift.Value(bonuses ?? existing.bonuses),
      status: drift.Value(status ?? existing.status),
      offerDate: drift.Value(existing.offerDate),
      expiryDate: drift.Value(expiryDate ?? existing.expiryDate),
      matchesProcessed: drift.Value(
        matchesProcessed ?? existing.matchesProcessed,
      ),
      createdAt: drift.Value(existing.createdAt),
      updatedAt: drift.Value(DateTime.now()),
      version: drift.Value(existing.version + 1), // ✅ Increment version
      isSynced: const drift.Value(false),
    );

    await _database.updateTransferOffer(updated);
    await _syncService.syncAll();
  }

  // ── Accept Offer ──────────────────────────────────────────────────────────

  Future<void> acceptOffer(String id) async {
    await updateTransferOffer(id, status: 'accepted');
  }

  // ── Reject Offer ──────────────────────────────────────────────────────────

  Future<void> rejectOffer(String id) async {
    await updateTransferOffer(id, status: 'rejected');
  }

  // ── Counter Offer ─────────────────────────────────────────────────────────

  Future<void> counterOffer(
    String id, {
    required int transferFee,
    required int proposedSalary,
    String? bonuses,
  }) async {
    await updateTransferOffer(
      id,
      transferFee: transferFee,
      proposedSalary: proposedSalary,
      bonuses: bonuses,
      status: 'countered',
    );
  }

  // ── Watch Transfer Offers (Stream) ────────────────────────────────────────

  // MER-01-FIX: las ofertas ENTRANTES (clubes quieren comprar jugadores del
  // usuario) no son ofertas salientes: antes este stream las incluía y la
  // pantalla de ofertas salientes las mostraba (y permitía "cancelarlas"),
  // mezcladas con las del usuario. `watchIncomingOffers()` es el stream para
  // las entrantes.
  Stream<List<db.TransferOffer>> watchTransferOffers() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.transferOffers)
          ..where((tbl) => tbl.isActive.equals(true))
          ..where((tbl) => tbl.userId.equals(userId))
          ..where((tbl) => tbl.offerType.isNotValue('incoming'))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.offerDate)]))
        .watch();
  }

  // ── Watch Incoming Offers (Stream) ────────────────────────────────────────
  // Offers from AI teams wanting to buy the user's players

  Stream<List<db.TransferOffer>> watchIncomingOffers() {
    final userId = _firebaseService.localUserId;
    if (userId == null) return Stream.value([]);

    return (_database.select(_database.transferOffers)
          ..where((tbl) => tbl.isActive.equals(true))
          ..where((tbl) => tbl.userId.equals(userId))
          ..where((tbl) => tbl.offerType.equals('incoming'))
          ..orderBy([(t) => drift.OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  // ── Respond to Incoming Offer ─────────────────────────────────────────────

  Future<void> respondToIncomingOffer(
    String id, {
    required String response, // 'accepted' or 'rejected'
  }) async {
    final existing = await getTransferOffer(id);
    if (existing == null) throw Exception('Transfer offer not found');

    final updated = db.TransferOffersCompanion(
      id: drift.Value(id),
      clubResponse: drift.Value(response),
      // Fijar también la respuesta del jugador: la venta la decide el usuario
      // directamente, así la oferta no vuelve a entrar en la cola de
      // procesamiento automático (que devolvía al jugador y cobraba 2 veces).
      playerResponse: drift.Value(response),
      clubResponseDate: drift.Value(
        DateTime.now().toIso8601String().substring(0, 10),
      ),
      status: drift.Value(response),
      updatedAt: drift.Value(DateTime.now()),
      isSynced: const drift.Value(false),
    );

    await _database.updateTransferOffer(updated);
    await _syncService.syncAll();
  }

  // ── Reject Sibling Offers (C6) ────────────────────────────────────────────
  // Al vender un jugador, el resto de ofertas entrantes pendientes por él
  // deben invalidarse: aceptar dos ofertas del mismo jugador pagaba dos
  // traspasos al usuario (doble venta).

  Future<void> rejectPendingOffersForPlayer(
    String playerId, {
    String? exceptOfferId,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return;

    final pending = await (_database.select(_database.transferOffers)..where(
          (tbl) =>
              tbl.isActive.equals(true) &
              tbl.userId.equals(userId) &
              tbl.offerType.equals('incoming') &
              tbl.playerId.equals(playerId) &
              (tbl.status.equals('pending') | tbl.status.isNull()),
        ))
        .get();

    for (final offer in pending) {
      if (exceptOfferId != null && offer.id == exceptOfferId) continue;
      try {
        await respondToIncomingOffer(offer.id, response: 'rejected');
      } catch (e) {
        // No bloquear la venta si una oferta hermana no se puede rechazar
        AppLogger.warning(
          'transfer_offers: no se pudo rechazar oferta ${offer.id} '
          'al vender $playerId: $e',
        );
      }
    }
  }

  // ── Delete Transfer Offer ─────────────────────────────────────────────────

  Future<void> deleteTransferOffer(String id) async {
    final offer = await getTransferOffer(id);
    if (offer == null) throw Exception('Transfer offer not found');

    // Soft delete: mark as inactive with deletion timestamp
    final updated = db.TransferOffersCompanion(
      id: drift.Value(id),
      deletedAt: drift.Value(DateTime.now()),
      isActive: drift.Value(false),
      version: drift.Value(offer.version + 1),
      updatedAt: drift.Value(DateTime.now()),
    );

    await _database.updateTransferOffer(updated);
    await _syncService.syncAll();
  }

  // ── Get Offers Waiting Club Response ──────────────────────────────────────

  Future<List<db.TransferOffer>> getOffersWaitingClubResponse() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.transferOffers)..where(
          (tbl) =>
              tbl.isActive.equals(true) &
              tbl.userId.equals(userId) &
              // Las ofertas entrantes se gestionan interactivamente por el usuario
              tbl.offerType.isNotValue('incoming') &
              (tbl.clubResponse.equals('pending') | tbl.clubResponse.isNull()),
        ))
        .get();
  }

  // ── Get Offers Waiting Player Response ────────────────────────────────────

  Future<List<db.TransferOffer>> getOffersWaitingPlayerResponse() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.transferOffers)..where(
          (tbl) =>
              tbl.isActive.equals(true) &
              tbl.userId.equals(userId) &
              // Las ofertas entrantes no pasan por el pipeline club → jugador
              tbl.offerType.isNotValue('incoming') &
              tbl.clubResponse.equals('accepted') &
              (tbl.playerResponse.equals('pending') |
                  tbl.playerResponse.isNull()),
        ))
        .get();
  }

  // ── Increment Matches Processed ───────────────────────────────────────────

  Future<void> incrementMatchesProcessed(String id) async {
    final existing = await getTransferOffer(id);
    if (existing == null) throw Exception('Transfer offer not found');

    final updated = db.TransferOffersCompanion(
      id: drift.Value(id),
      matchesProcessed: drift.Value(existing.matchesProcessed + 1),
      updatedAt: drift.Value(DateTime.now()),
      isSynced: const drift.Value(false),
    );

    await _database.updateTransferOffer(updated);
  }

  // ── Update Club Response ──────────────────────────────────────────────────

  Future<void> updateClubResponse(
    String id, {
    required String response,
    String? responseDate,
    int? counterOfferAmount,
  }) async {
    final existing = await getTransferOffer(id);
    if (existing == null) throw Exception('Transfer offer not found');

    final updated = db.TransferOffersCompanion(
      id: drift.Value(id),
      clubResponse: drift.Value(response),
      clubResponseDate: drift.Value(
        responseDate ?? DateTime.now().toIso8601String().substring(0, 10),
      ),
      daysUntilResponse: response == 'accepted'
          ? const drift.Value(2)
          : drift.Value.absent(),
      counterOfferAmount: counterOfferAmount != null
          ? drift.Value(counterOfferAmount)
          : drift.Value.absent(),
      updatedAt: drift.Value(DateTime.now()),
      isSynced: const drift.Value(false),
    );

    await _database.updateTransferOffer(updated);
  }

  // ── Update Player Response ────────────────────────────────────────────────

  Future<void> updatePlayerResponse(
    String id, {
    required String response,
    String? responseDate,
  }) async {
    final existing = await getTransferOffer(id);
    if (existing == null) throw Exception('Transfer offer not found');

    final updated = db.TransferOffersCompanion(
      id: drift.Value(id),
      playerResponse: drift.Value(response),
      playerResponseDate: drift.Value(
        responseDate ?? DateTime.now().toIso8601String().substring(0, 10),
      ),
      status: drift.Value(response == 'accepted' ? 'accepted' : 'rejected'),
      updatedAt: drift.Value(DateTime.now()),
      isSynced: const drift.Value(false),
    );

    await _database.updateTransferOffer(updated);
    await _syncService.syncAll();
  }
}
