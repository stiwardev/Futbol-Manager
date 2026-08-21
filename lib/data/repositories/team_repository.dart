import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';
import 'package:flutter/material.dart';
import '../../core/engine/models/team_with_players.dart';
import '../../models/team_model.dart';
import 'player_repository.dart';
import '../../core/concurrency/operation_lock.dart';

class TeamRepository {
  final db.AppDatabase _database;
  final SyncService _syncService;
  final _uuid = const Uuid();

  TeamRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _syncService = syncService;

  // ── Create Team ───────────────────────────────────────────────────────────

  Future<String> createTeam({
    required String name,
    required String shortName,
    String? badgeUrl,
    required String leagueId,
    required int overallRating,
    int reputation = 50,
    required String stadiumName,
    required String city,
    required String country,
  }) async {
    final teamId = _uuid.v4();
    final now = DateTime.now();

    final team = db.TeamsCompanion(
      id: drift.Value(teamId),
      name: drift.Value(name),
      shortName: drift.Value(shortName),
      badgeUrl: drift.Value(badgeUrl),
      leagueId: drift.Value(leagueId),
      overallRating: drift.Value(overallRating),
      reputation: drift.Value(reputation),
      stadiumName: drift.Value(stadiumName),
      city: drift.Value(city),
      country: drift.Value(country),
      createdAt: drift.Value(now),
    );

    await _database.insertTeam(team);
    await _syncService.syncAll();

    return teamId;
  }

  /// Versión rápida de createTeam sin Firebase sync (para inserts en batch)
  /// NO hacer sync - se hará al final en batch si es necesario
  Future<String> createTeamFast({
    required String name,
    required String shortName,
    String? badgeUrl,
    required String leagueId,
    required int overallRating,
    int reputation = 50,
    required String stadiumName,
    required String city,
    required String country,
  }) async {
    final teamId = _uuid.v4();
    final now = DateTime.now();

    final team = db.TeamsCompanion(
      id: drift.Value(teamId),
      name: drift.Value(name),
      shortName: drift.Value(shortName),
      badgeUrl: drift.Value(badgeUrl),
      leagueId: drift.Value(leagueId),
      overallRating: drift.Value(overallRating),
      reputation: drift.Value(reputation),
      stadiumName: drift.Value(stadiumName),
      city: drift.Value(city),
      country: drift.Value(country),
      createdAt: drift.Value(now),
    );

    await _database.insertTeam(team);
    // NO hacer sync - se hará al final en batch

    return teamId;
  }

  // ── Get Team ──────────────────────────────────────────────────────────────

  Future<db.Team?> getTeam(String id) async {
    return await _database.getTeam(id);
  }

  // ── Get All Teams ─────────────────────────────────────────────────────────

  Future<List<db.Team>> getAllTeams() async {
    return await (_database.select(
      _database.teams,
    )..where((t) => t.isActive.equals(true))).get();
  }

  // ── Get Teams By League ───────────────────────────────────────────────────

  Future<List<db.Team>> getTeamsByLeague(String leagueId) async {
    return await (_database.select(_database.teams)
          ..where((tbl) => tbl.isActive.equals(true))
          ..where((tbl) => tbl.leagueId.equals(leagueId)))
        .get();
  }

  // ── Get Teams By IDs (Batch) ──────────────────────────────────────────────
  /// Retrieves multiple teams in a single query
  /// More efficient than multiple getTeam() calls
  ///
  /// Performance: O(n) where n = number of team IDs
  /// vs O(n * m) for n individual queries (m = DB roundtrip time)
  Future<List<db.Team>> getTeamsByIds(Set<String> teamIds) async {
    if (teamIds.isEmpty) return [];

    return await (_database.select(_database.teams)
          ..where((tbl) => tbl.isActive.equals(true))
          ..where((tbl) => tbl.id.isIn(teamIds.toList())))
        .get();
  }

  // ── Update Team ───────────────────────────────────────────────────────────

  Future<void> updateTeam(
    String id, {
    String? name,
    String? shortName,
    String? badgeUrl,
    String? leagueId,
    int? overallRating,
    int? reputation,
    String? stadiumName,
    String? city,
    String? country,
  }) async {
    final existing = await getTeam(id);
    if (existing == null) throw Exception('Team not found');

    final updated = db.TeamsCompanion(
      id: drift.Value(id),
      name: drift.Value(name ?? existing.name),
      shortName: drift.Value(shortName ?? existing.shortName),
      badgeUrl: drift.Value(badgeUrl ?? existing.badgeUrl),
      leagueId: drift.Value(leagueId ?? existing.leagueId),
      overallRating: drift.Value(overallRating ?? existing.overallRating),
      reputation: drift.Value(reputation ?? existing.reputation),
      stadiumName: drift.Value(stadiumName ?? existing.stadiumName),
      city: drift.Value(city ?? existing.city),
      country: drift.Value(country ?? existing.country),
      createdAt: drift.Value(existing.createdAt),
      // DAT-17-FIX: incrementar version en cada update (antes quedaba
      // estancada → detección de conflictos desincronizada).
      version: drift.Value(existing.version + 1),
    );

    await _database.updateTeam(updated);
    await _syncService.syncAll();
  }

  // ── Update Team Budget ────────────────────────────────────────────────────

  Future<void> updateTeamBudget(String teamId, int newBudgetMillions) async {
    // 🔒 CRITICAL: Serialize read-then-write to prevent race conditions
    await operationLock.acquire('budget_update_$teamId', () async {
      await _setTeamBudgetLocked(teamId, newBudgetMillions);
    });
  }

  /// Ajusta el presupuesto con un DELTA (no un valor absoluto).
  ///
  /// F3-07-FIX: los llamadores calculaban el valor absoluto con snapshots
  /// (posiblemente obsoletos tras awaits de diálogos/IA) FUERA del lock; si
  /// otra operación modificaba el presupuesto entre la lectura y la escritura,
  /// el valor absoluto pisaba ese cambio (dinero perdido/duplicado en carreras
  /// de mercado). Aquí la lectura fresca y la suma se hacen DENTRO del lock.
  Future<void> adjustTeamBudget(String teamId, int deltaMillions) async {
    // 🔒 CRITICAL: Serialize read-then-write to prevent race conditions
    await operationLock.acquire('budget_update_$teamId', () async {
      final existing = await getTeam(teamId);
      if (existing == null) throw Exception('Team not found: $teamId');
      await _setTeamBudgetLocked(
        teamId,
        existing.budgetMillions + deltaMillions,
      );
    });
  }

  Future<void> _setTeamBudgetLocked(
    String teamId,
    int newBudgetMillions,
  ) async {
    final existing = await getTeam(teamId);
    if (existing == null) throw Exception('Team not found: $teamId');

    final updated = db.TeamsCompanion(
      id: drift.Value(teamId),
      name: drift.Value(existing.name),
      shortName: drift.Value(existing.shortName),
      badgeUrl: drift.Value(existing.badgeUrl),
      leagueId: drift.Value(existing.leagueId),
      overallRating: drift.Value(existing.overallRating),
      reputation: drift.Value(existing.reputation),
      stadiumName: drift.Value(existing.stadiumName),
      city: drift.Value(existing.city),
      country: drift.Value(existing.country),
      budgetMillions: drift.Value(newBudgetMillions),
      createdAt: drift.Value(existing.createdAt),
    );

    await _database.updateTeam(updated);
    await _syncService.syncAll();
  }

  // ── Get All Teams As List ─────────────────────────────────────────────────

  Future<List<db.Team>> getAllTeamsAsList() async {
    return await (_database.select(
      _database.teams,
    )..where((t) => t.isActive.equals(true))).get();
  }

  // ── Watch Teams (Stream) ──────────────────────────────────────────────────

  Stream<List<db.Team>> watchTeams() {
    return (_database.select(
      _database.teams,
    )..where((t) => t.isActive.equals(true))).watch();
  }

  // ── Delete Team ───────────────────────────────────────────────────────────

  Future<void> deleteTeam(String id) async {
    final team = await getTeam(id);
    if (team == null) throw Exception('Team not found');

    // Soft delete: mark as inactive with deletion timestamp
    final updated = db.TeamsCompanion(
      id: drift.Value(id),
      deletedAt: drift.Value(DateTime.now()),
      isActive: drift.Value(false),
      version: drift.Value(team.version + 1),
    );

    await (_database.update(
      _database.teams,
    )..where((tbl) => tbl.id.equals(id))).write(updated);
    await _syncService.syncAll();
  }

  // ════════════════════════════════════════════════════════════════════════════
  // FASE 2: Métodos para Match Engine
  // ════════════════════════════════════════════════════════════════════════════

  /// Obtiene un equipo con todos sus jugadores
  /// Retorna TeamWithPlayers listo para simulación
  Future<TeamWithPlayers?> getTeamWithPlayers(
    String teamId,
    PlayerRepository playerRepository,
  ) async {
    // 1. Obtener equipo
    final dbTeam = await getTeam(teamId);
    if (dbTeam == null) return null;

    // 2. Obtener jugadores del equipo
    final dbPlayers = await playerRepository.getPlayersByTeam(teamId);

    // 3. Ordenar jugadores por fitness y rating (para rotación inteligente)
    // Los jugadores con mejor fitness y rating aparecen primero (starting XI)
    final sortedPlayers = [...dbPlayers];
    sortedPlayers.sort((a, b) {
      // Deprioritizar jugadores con fitness < 70
      final aFitness = a.fitnessLevel ?? 100;
      final bFitness = b.fitnessLevel ?? 100;

      // Si uno tiene baja fitness y el otro no, priorizar el que tiene buena fitness
      if (aFitness < 70 && bFitness >= 70) return 1;
      if (bFitness < 70 && aFitness >= 70) return -1;

      // Si ambos tienen baja fitness o ambos buena fitness, ordenar por rating
      final ratingDiff = b.rating.compareTo(a.rating);
      if (ratingDiff != 0) return ratingDiff;

      // Si tienen el mismo rating, preferir el de mejor fitness
      return bFitness.compareTo(aFitness);
    });

    // 4. Convertir a modelos
    final team = _dbTeamToModel(dbTeam);

    // 5. Crear TeamWithPlayers con jugadores ordenados
    return TeamWithPlayers(team: team, players: sortedPlayers);
  }

  /// Convierte db.Team a Team model
  Team _dbTeamToModel(db.Team dbTeam) {
    return Team(
      id: dbTeam.id,
      name: dbTeam.name,
      shortName: dbTeam.shortName,
      logoPath: dbTeam.badgeUrl ?? '',
      stadium: dbTeam.stadiumName ?? '',
      primaryColor: const Color(0xFF1E40AF), // Default blue
      secondaryColor: const Color(0xFFFFFFFF), // Default white
      country: dbTeam.country ?? '',
      division: 'primera', // Default
    );
  }
}
