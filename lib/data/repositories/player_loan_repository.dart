import '../local/database.dart' as db;
import '../../core/logging/app_logger.dart';
import '../firebase/firebase_service.dart';
import 'player_repository.dart';

import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class PlayerLoanRepository {
  final db.AppDatabase _database;
  final FirebaseService _firebaseService;
  final PlayerRepository _playerRepo;
  final _uuid = const Uuid();

  PlayerLoanRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required PlayerRepository playerRepo,
  }) : _database = database,
       _firebaseService = firebaseService,
       _playerRepo = playerRepo;

  Future<String> createLoan({
    required String playerId,
    required String fromTeamId,
    required String toTeamId,
    required int originalSalary,
    required int loanSalary,
    required String startSeason,
    required String endSeason,
  }) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) throw Exception('No local user id available');

    final id = _uuid.v4();
    final now = DateTime.now();

    final loan = db.PlayerLoansCompanion(
      id: drift.Value(id),
      userId: drift.Value(userId),
      playerId: drift.Value(playerId),
      fromTeamId: drift.Value(fromTeamId),
      toTeamId: drift.Value(toTeamId),
      originalSalary: drift.Value(originalSalary),
      loanSalary: drift.Value(loanSalary),
      startSeason: drift.Value(startSeason),
      endSeason: drift.Value(endSeason),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.into(_database.playerLoans).insert(loan);

    return id;
  }

  Future<List<db.PlayerLoan>> getLoansEndingInSeason(String season) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.playerLoans)
          ..where((t) => t.isActive.equals(true))
          ..where((t) => t.userId.equals(userId) & t.endSeason.equals(season)))
        .get();
  }

  /// MER-04-FIX: préstamos ACTIVOS de un jugador. Un jugador cedido no es
  /// propiedad del club y no puede venderse (venderlo duplicaba el jugador y
  /// daba dinero infinito: se cobraba y a fin de temporada
  /// returnLoansEndingInSeason lo devolvía al club cedente).
  Future<List<db.PlayerLoan>> getActiveLoansForPlayer(String playerId) async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.playerLoans)
          ..where((t) => t.isActive.equals(true))
          ..where((t) => t.userId.equals(userId) & t.playerId.equals(playerId)))
        .get();
  }

  /// LOAN-GUARD-FIX: TODOS los préstamos activos del mundo, en UNA consulta.
  /// Para construir sets de "jugadores cedidos" usados por retiros,
  /// expiración de contratos y mercado IA sin lanzar una query por jugador.
  Future<List<db.PlayerLoan>> getActiveLoans() async {
    final userId = _firebaseService.localUserId;
    if (userId == null) return [];

    return await (_database.select(_database.playerLoans)
          ..where((t) => t.isActive.equals(true))
          ..where((t) => t.userId.equals(userId)))
        .get();
  }

  Future<void> returnLoansEndingInSeason(String season) async {
    final loans = await getLoansEndingInSeason(season);
    if (loans.isEmpty) return;

    for (final loan in loans) {
      try {
        // TX-FIX: restaurar al jugador y cerrar el préstamo en UNA
        // transacción. Antes eran dos escrituras independientes con el
        // catch tragando errores: si fallaba el cierre, el jugador ya
        // estaba en el club cedente pero el préstamo seguía activo →
        // getActiveLoansForPlayer lo seguía reportando cedido, se volvía a
        // devolver la próxima temporada y MER-04 bloqueaba su venta.
        // LOAN-RETURN-FIX: NO resucitar retirados. Antes se repone al jugador
        // en fromTeamId sin comprobar nada: si el ciclo de vida ya lo había
        // retirado (transferStatus='retired', teamId anulado), la devolución
        // lo "resucitaba" en plantilla con estado retired (ocupaba hueco y
        // podía alinearse). Ahora solo se restaura si sigue activo; en caso
        // contrario el préstamo se cierra igual pero el jugador permanece
        // retirado/agente libre.
        final player = await _playerRepo.getPlayer(loan.playerId);
        final isRetired = player?.transferStatus == 'retired';

        final updated = db.PlayerLoansCompanion(
          id: drift.Value(loan.id),
          deletedAt: drift.Value(DateTime.now()),
          isActive: drift.Value(false),
          version: drift.Value(loan.version + 1),
          updatedAt: drift.Value(DateTime.now()),
        );

        await _database.transaction(() async {
          if (!isRetired) {
            await _playerRepo.updatePlayer(
              loan.playerId,
              teamId: loan.fromTeamId,
              salary: loan.originalSalary,
            );
          } else {
            AppLogger.warning(
              'player_loans: préstamo ${loan.id} cerrado SIN restaurar a '
              '${loan.playerId} (jugador retirado durante la cesión)',
            );
          }

          // Soft delete the loan: mark as inactive with deletion timestamp
          await (_database.update(
            _database.playerLoans,
          )..where((tbl) => tbl.id.equals(loan.id))).write(updated);
        });
      } catch (e) {
        // Best-effort: do not block season rollover.
        AppLogger.warning(
          'player_loans: no se pudo finalizar préstamo ${loan.id} '
          '(rollover continúa): $e',
        );
      }
    }

  }
}
