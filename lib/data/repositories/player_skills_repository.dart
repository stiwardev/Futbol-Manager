import '../local/database.dart' as db;
import '../firebase/firebase_service.dart';
import '../sync/sync_service.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

class PlayerSkillsRepository {
  final db.AppDatabase _database;
  final SyncService _syncService;
  final _uuid = const Uuid();

  PlayerSkillsRepository({
    required db.AppDatabase database,
    required FirebaseService firebaseService,
    required SyncService syncService,
  }) : _database = database,
       _syncService = syncService;

  // ── Create Player Skills ──────────────────────────────────────────────────

  Future<String> createPlayerSkills({
    required String playerId,
    int pace = 50,
    int shooting = 50,
    int passing = 50,
    int dribbling = 50,
    int defending = 50,
    int physical = 50,
    int tackling = 50,
    int positioning = 50,
    int vision = 50,
    int crossing = 50,
    int finishing = 50,
    int heading = 50,
    int shortPassing = 50,
    int longPassing = 50,
    int ballControl = 50,
    int acceleration = 50,
    int stamina = 50,
    int strength = 50,
    int aggression = 50,
    int composure = 50,
  }) async {
    final skillsId = _uuid.v4();
    final now = DateTime.now();

    final skills = db.PlayerSkillsCompanion(
      id: drift.Value(skillsId),
      playerId: drift.Value(playerId),
      pace: drift.Value(pace),
      shooting: drift.Value(shooting),
      passing: drift.Value(passing),
      dribbling: drift.Value(dribbling),
      defending: drift.Value(defending),
      physical: drift.Value(physical),
      tackling: drift.Value(tackling),
      positioning: drift.Value(positioning),
      vision: drift.Value(vision),
      crossing: drift.Value(crossing),
      finishing: drift.Value(finishing),
      heading: drift.Value(heading),
      shortPassing: drift.Value(shortPassing),
      longPassing: drift.Value(longPassing),
      ballControl: drift.Value(ballControl),
      acceleration: drift.Value(acceleration),
      stamina: drift.Value(stamina),
      strength: drift.Value(strength),
      aggression: drift.Value(aggression),
      composure: drift.Value(composure),
      createdAt: drift.Value(now),
      updatedAt: drift.Value(now),
      isSynced: const drift.Value(false),
    );

    await _database.insertPlayerSkills(skills);
    await _syncService.syncAll();

    return skillsId;
  }

  // ── Get Player Skills ─────────────────────────────────────────────────────

  Future<db.PlayerSkill?> getPlayerSkills(String playerId) async {
    return await (_database.select(
      _database.playerSkills,
    )..where((tbl) => tbl.playerId.equals(playerId))).getSingleOrNull();
  }

  // ── Get All Player Skills ─────────────────────────────────────────────────

  Future<List<db.PlayerSkill>> getAllPlayerSkills() async {
    return await _database.select(_database.playerSkills).get();
  }

  // ── Update Player Skills ──────────────────────────────────────────────────

  Future<void> updatePlayerSkills(
    String playerId, {
    int? pace,
    int? shooting,
    int? passing,
    int? dribbling,
    int? defending,
    int? physical,
    int? tackling,
    int? positioning,
    int? vision,
    int? crossing,
    int? finishing,
    int? heading,
    int? shortPassing,
    int? longPassing,
    int? ballControl,
    int? acceleration,
    int? stamina,
    int? strength,
    int? aggression,
    int? composure,
  }) async {
    final existing = await getPlayerSkills(playerId);

    if (existing == null) {
      // Create new if doesn't exist
      await createPlayerSkills(
        playerId: playerId,
        pace: pace ?? 50,
        shooting: shooting ?? 50,
        passing: passing ?? 50,
        dribbling: dribbling ?? 50,
        defending: defending ?? 50,
        physical: physical ?? 50,
        tackling: tackling ?? 50,
        positioning: positioning ?? 50,
        vision: vision ?? 50,
        crossing: crossing ?? 50,
        finishing: finishing ?? 50,
        heading: heading ?? 50,
        shortPassing: shortPassing ?? 50,
        longPassing: longPassing ?? 50,
        ballControl: ballControl ?? 50,
        acceleration: acceleration ?? 50,
        stamina: stamina ?? 50,
        strength: strength ?? 50,
        aggression: aggression ?? 50,
        composure: composure ?? 50,
      );
    } else {
      // Update existing
      final updated = db.PlayerSkillsCompanion(
        id: drift.Value(existing.id),
        playerId: drift.Value(playerId),
        pace: drift.Value(pace ?? existing.pace),
        shooting: drift.Value(shooting ?? existing.shooting),
        passing: drift.Value(passing ?? existing.passing),
        dribbling: drift.Value(dribbling ?? existing.dribbling),
        defending: drift.Value(defending ?? existing.defending),
        physical: drift.Value(physical ?? existing.physical),
        tackling: drift.Value(tackling ?? existing.tackling),
        positioning: drift.Value(positioning ?? existing.positioning),
        vision: drift.Value(vision ?? existing.vision),
        crossing: drift.Value(crossing ?? existing.crossing),
        finishing: drift.Value(finishing ?? existing.finishing),
        heading: drift.Value(heading ?? existing.heading),
        shortPassing: drift.Value(shortPassing ?? existing.shortPassing),
        longPassing: drift.Value(longPassing ?? existing.longPassing),
        ballControl: drift.Value(ballControl ?? existing.ballControl),
        acceleration: drift.Value(acceleration ?? existing.acceleration),
        stamina: drift.Value(stamina ?? existing.stamina),
        strength: drift.Value(strength ?? existing.strength),
        aggression: drift.Value(aggression ?? existing.aggression),
        composure: drift.Value(composure ?? existing.composure),
        createdAt: drift.Value(existing.createdAt),
        updatedAt: drift.Value(DateTime.now()),
        isSynced: const drift.Value(false),
      );

      await _database.updatePlayerSkills(updated);
      await _syncService.syncAll();
    }
  }

  // ── Improve Skill ─────────────────────────────────────────────────────────

  Future<void> improveSkill(
    String playerId,
    String skillName,
    int improvement,
  ) async {
    final existing = await getPlayerSkills(playerId);
    if (existing == null) throw Exception('Player skills not found');

    // Calculate new value with clamp
    int? newValue;

    switch (skillName.toLowerCase()) {
      case 'pace':
        newValue = (existing.pace + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, pace: newValue);
        break;
      case 'shooting':
        newValue = (existing.shooting + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, shooting: newValue);
        break;
      case 'passing':
        newValue = (existing.passing + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, passing: newValue);
        break;
      case 'dribbling':
        newValue = (existing.dribbling + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, dribbling: newValue);
        break;
      case 'defending':
        newValue = (existing.defending + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, defending: newValue);
        break;
      case 'physical':
        newValue = (existing.physical + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, physical: newValue);
        break;
      case 'tackling':
        newValue = (existing.tackling + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, tackling: newValue);
        break;
      case 'positioning':
        newValue = (existing.positioning + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, positioning: newValue);
        break;
      case 'vision':
        newValue = (existing.vision + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, vision: newValue);
        break;
      case 'crossing':
        newValue = (existing.crossing + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, crossing: newValue);
        break;
      case 'finishing':
        newValue = (existing.finishing + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, finishing: newValue);
        break;
      case 'heading':
        newValue = (existing.heading + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, heading: newValue);
        break;
      case 'shortpassing':
        newValue = (existing.shortPassing + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, shortPassing: newValue);
        break;
      case 'longpassing':
        newValue = (existing.longPassing + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, longPassing: newValue);
        break;
      case 'ballcontrol':
        newValue = (existing.ballControl + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, ballControl: newValue);
        break;
      case 'acceleration':
        newValue = (existing.acceleration + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, acceleration: newValue);
        break;
      case 'stamina':
        newValue = (existing.stamina + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, stamina: newValue);
        break;
      case 'strength':
        newValue = (existing.strength + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, strength: newValue);
        break;
      case 'aggression':
        newValue = (existing.aggression + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, aggression: newValue);
        break;
      case 'composure':
        newValue = (existing.composure + improvement).clamp(0, 99);
        await updatePlayerSkills(playerId, composure: newValue);
        break;
    }
  }

  // ── Calculate Overall Rating ──────────────────────────────────────────────

  int calculateOverallRating(db.PlayerSkill skills, String position) {
    // Different weights based on position
    switch (position.toUpperCase()) {
      case 'GK':
        return ((skills.positioning * 0.3) +
                (skills.composure * 0.25) +
                (skills.physical * 0.2) +
                (skills.defending * 0.15) +
                (skills.pace * 0.1))
            .round();

      case 'CB':
        return ((skills.defending * 0.35) +
                (skills.physical * 0.25) +
                (skills.positioning * 0.2) +
                (skills.tackling * 0.15) +
                (skills.pace * 0.05))
            .round();

      case 'LB':
      case 'RB':
        return ((skills.defending * 0.25) +
                (skills.pace * 0.2) +
                (skills.stamina * 0.2) +
                (skills.crossing * 0.15) +
                (skills.passing * 0.1) +
                (skills.physical * 0.1))
            .round();

      case 'CM':
      case 'CDM':
        return ((skills.passing * 0.3) +
                (skills.vision * 0.2) +
                (skills.stamina * 0.15) +
                (skills.defending * 0.15) +
                (skills.physical * 0.1) +
                (skills.dribbling * 0.1))
            .round();

      case 'CAM':
        return ((skills.passing * 0.3) +
                (skills.dribbling * 0.25) +
                (skills.vision * 0.2) +
                (skills.shooting * 0.15) +
                (skills.positioning * 0.1))
            .round();

      case 'LW':
      case 'RW':
        return ((skills.dribbling * 0.3) +
                (skills.pace * 0.25) +
                (skills.crossing * 0.2) +
                (skills.shooting * 0.15) +
                (skills.passing * 0.1))
            .round();

      case 'ST':
        return ((skills.shooting * 0.35) +
                (skills.finishing * 0.25) +
                (skills.positioning * 0.2) +
                (skills.physical * 0.1) +
                (skills.pace * 0.1))
            .round();

      default:
        // Generic calculation
        return ((skills.pace +
                    skills.shooting +
                    skills.passing +
                    skills.dribbling +
                    skills.defending +
                    skills.physical) /
                6)
            .round();
    }
  }

  // ── Watch Player Skills (Stream) ──────────────────────────────────────────

  Stream<db.PlayerSkill?> watchPlayerSkills(String playerId) {
    return (_database.select(
      _database.playerSkills,
    )..where((tbl) => tbl.playerId.equals(playerId))).watchSingleOrNull();
  }

  // ── Delete Player Skills ──────────────────────────────────────────────────

  Future<void> deletePlayerSkills(String playerId) async {
    final existing = await getPlayerSkills(playerId);
    if (existing != null) {
      await _database.deletePlayerSkills(existing.id);
      await _syncService.syncAll();
    }
  }
}
