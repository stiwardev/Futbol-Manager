import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

import '../../data/local/database.dart' as db;
import 'game_clock.dart';

typedef PositionMapper = String Function(String rawPosition);
typedef PositionDetailMapper = String Function(String rawPosition);

/// Inserta en SQLite (Drift) todos los equipos/jugadores/tabla de liga
/// necesarios para empezar un modo carrera, usando batch + transacción.
class CareerSetupService {
  CareerSetupService._();

  static const _uuid = Uuid();

  /// CONTRACT-SEED-FIX: antes TODOS los jugadores del seed nacían con
  /// contractEndDate '2026-06-30' y contractYearsRemaining=1 → al llegar la
  /// temporada '2025/2026' TODA la liga expiraba simultáneamente (éxodo
  /// masivo a agencia libre). Además, birthDate usaba el año real del
  /// dispositivo mezclado con temporadas simuladas.
  ///
  /// Ahora se reparte una duración realista (1-5 años) de forma DETERMINISTA
  /// por jugador (hash del id) y se ancla al calendario simulado vía
  /// GameClock: fin de contrato = 30 de junio del año (inicio + años).
  static (String endDate, int years) seedContractForPlayer({
    required String playerId,
    required int age,
  }) {
    final hash = playerId.hashCode.abs();
    // Duración base 1..4 años; los jóvenes (<=23) firman un año más.
    final base = 1 + (hash % 4);
    final years = age <= 23 ? base + 1 : base;
    // Las carreras nacen en '2024/2025' (GameClock.defaultSeasonStartYear).
    final endYear = GameClock.defaultSeasonStartYear + years;
    return ('$endYear-06-30', years);
  }

  /// Crea equipos, jugadores, skills y entradas de liga para una competición.
  ///
  /// Retorna el `teamId` (DB) del equipo seleccionado por el usuario.
  static Future<String> seedLeagueCareer({
    required db.AppDatabase database,
    required String userId,
    required String leagueId,
    required String countryId,
    required String selectedTeamName,
    required List<dynamic> teamsJson,
    required PositionMapper mapPosition,
    required PositionDetailMapper mapPositionDetail,
  }) async {
    final swTotal = Stopwatch()..start();
    final now = DateTime.now();

    // Fast-path: si la liga ya está sembrada, NO volver a insertar.
    // Esto evita duplicados (que explotan el nº de fixtures) y mantiene
    // la creación de temporada rápida.
    final expectedTeams = teamsJson.length;
    final existingTeams = await (database.select(
      database.teams,
    )..where((t) => t.leagueId.equals(leagueId))).get();

    if (existingTeams.isNotEmpty) {
      // Si la cantidad no coincide, asumimos datos corruptos/duplicados.
      if (existingTeams.length != expectedTeams) {
        debugPrint(
          '🧽 seedLeagueCareer($leagueId): teams=${existingTeams.length} esperado=$expectedTeams -> limpiar y reseed',
        );
        await _clearLeagueData(database, leagueId, existingTeams);
      } else {
        // Verificar si existen jugadores para esta liga (si no, reseed completo).
        final teamIds = existingTeams.map((t) => t.id).toList();
        final hasAnyPlayers =
            await (database.select(database.players)
                  ..where((p) => p.teamId.isIn(teamIds))
                  ..limit(1))
                .getSingleOrNull();

        if (hasAnyPlayers != null) {
          final selected = existingTeams.where(
            (t) => t.name == selectedTeamName,
          );
          final team = selected.isNotEmpty ? selected.first : null;
          if (team == null) {
            // Si no está el equipo (raro), limpiar y reseed.
            debugPrint(
              '🧽 seedLeagueCareer($leagueId): equipo no encontrado -> limpiar y reseed',
            );
            await _clearLeagueData(database, leagueId, existingTeams);
          } else {
            // Reset rápido de la tabla de liga (standings) para comenzar temporada limpia.
            await _resetLeagueEntries(database, leagueId, existingTeams, now);
            swTotal.stop();
            debugPrint(
              '♻️ seedLeagueCareer($leagueId): reutilizado (reset standings) en ${swTotal.elapsedMilliseconds}ms',
            );
            return team.id;
          }
        } else {
          debugPrint(
            '🧽 seedLeagueCareer($leagueId): sin jugadores -> limpiar y reseed',
          );
          await _clearLeagueData(database, leagueId, existingTeams);
        }
      }
    }

    final teamsToInsert = <db.TeamsCompanion>[];
    final leagueEntriesToInsert = <db.LeaguesCompanion>[];
    final playersToInsert = <db.PlayersCompanion>[];
    final skillsToInsert = <db.PlayerSkillsCompanion>[];

    String? userTeamId;

    for (int i = 0; i < teamsJson.length; i++) {
      final teamMap = teamsJson[i] as Map<String, dynamic>;
      final teamName = teamMap['name'] as String;
      final playersData = teamMap['players'] as List<dynamic>;

      // Calcular rating promedio
      int totalRating = 0;
      for (final playerData in playersData) {
        totalRating +=
            (playerData as Map<String, dynamic>)['overallRating'] as int;
      }
      final avgRating = playersData.isEmpty
          ? 60
          : (totalRating / playersData.length).round();

      final teamId = _uuid.v4();
      final budgetMillions = teamMap['budgetMillions'] as int? ?? 50;

      // Calcular reputation basado en el rating del equipo
      // Rating 85+ = 90+ reputation, Rating 75+ = 75+ reputation, etc.
      final reputation = _calculateReputationFromRating(avgRating);

      teamsToInsert.add(
        db.TeamsCompanion(
          id: drift.Value(teamId),
          name: drift.Value(teamName),
          shortName: drift.Value(teamMap['shortName'] as String),
          badgeUrl: const drift.Value(null),
          leagueId: drift.Value(leagueId),
          overallRating: drift.Value(avgRating),
          reputation: drift.Value(reputation),
          budgetMillions: drift.Value(budgetMillions),
          stadiumName: drift.Value(teamMap['stadium'] as String),
          city: drift.Value(teamMap['city'] as String),
          country: drift.Value(countryId),
          createdAt: drift.Value(now),
        ),
      );

      leagueEntriesToInsert.add(
        db.LeaguesCompanion(
          id: drift.Value(_uuid.v4()),
          competitionId: drift.Value(leagueId),
          teamId: drift.Value(teamId),
          position: drift.Value(i + 1),
          played: const drift.Value(0),
          wins: const drift.Value(0),
          draws: const drift.Value(0),
          losses: const drift.Value(0),
          goalsFor: const drift.Value(0),
          goalsAgainst: const drift.Value(0),
          goalDifference: const drift.Value(0),
          points: const drift.Value(0),
          form: const drift.Value(''),
          createdAt: drift.Value(now),
          updatedAt: drift.Value(now),
        ),
      );

      if (teamName == selectedTeamName) {
        userTeamId = teamId;
      }

      for (final playerData in playersData) {
        final p = playerData as Map<String, dynamic>;
        final playerId = _uuid.v4();

        final age = p['age'] as int;
        final rating = p['overallRating'] as int;
        final position = mapPosition(p['position'] as String);
        // CONTRACT-SEED-FIX: duración variada anclada a la temporada simulada.
        final (contractEnd, contractYears) = seedContractForPlayer(
          playerId: playerId,
          age: age,
        );

        playersToInsert.add(
          db.PlayersCompanion(
            id: drift.Value(playerId),
            name: drift.Value('${p['firstName']} ${p['lastName']}'),
            imagePath: const drift.Value(''),
            nationality: drift.Value(p['nationality'] as String),
            position: drift.Value(position),
            positionDetail: drift.Value(
              mapPositionDetail(p['position'] as String),
            ),
            teamId: drift.Value(teamId),
            salary: drift.Value(p['salary'] as int),
            rating: drift.Value(rating),
            isFavourite: const drift.Value(false),
            isHot: const drift.Value(false),
            isInjured: const drift.Value(false),
            isYoungPlayer: drift.Value(age <= 21),
            isGrayscale: const drift.Value(false),
            age: drift.Value(age),
            // CLOCK-FIX: año de nacimiento derivado del calendario simulado,
            // no del reloj real del dispositivo.
            birthDate: drift.Value(
              '${GameClock.defaultSeasonStartYear - age}-06-15',
            ),
            contractEndDate: drift.Value(contractEnd),
            contractYearsRemaining: drift.Value(contractYears),
            marketValue: drift.Value(p['marketValue'] as int),
            potential: drift.Value(p['potential'] as int),
            createdAt: drift.Value(now),
            updatedAt: drift.Value(now),
            isSynced: const drift.Value(false),
            userId: drift.Value(userId),
          ),
        );

        final s = _skillsForPosition(position, rating);
        skillsToInsert.add(
          db.PlayerSkillsCompanion(
            id: drift.Value(_uuid.v4()),
            playerId: drift.Value(playerId),
            pace: drift.Value(s[0]),
            shooting: drift.Value(s[1]),
            passing: drift.Value(s[2]),
            dribbling: drift.Value(s[3]),
            defending: drift.Value(s[4]),
            physical: drift.Value(s[5]),
            tackling: drift.Value(s[6]),
            positioning: drift.Value(s[7]),
            vision: drift.Value(s[8]),
            crossing: drift.Value(s[9]),
            finishing: drift.Value(s[10]),
            heading: drift.Value(s[11]),
            shortPassing: drift.Value(s[12]),
            longPassing: drift.Value(s[13]),
            ballControl: drift.Value(s[14]),
            acceleration: drift.Value(s[15]),
            stamina: drift.Value(s[16]),
            strength: drift.Value(s[17]),
            aggression: drift.Value(s[18]),
            composure: drift.Value(s[19]),
            createdAt: drift.Value(now),
            updatedAt: drift.Value(now),
            isSynced: const drift.Value(false),
          ),
        );
      }
    }

    if (userTeamId == null) {
      throw Exception('No se encontró el equipo seleccionado en la liga');
    }

    // Insert masivo en una sola transacción.
    await database.transaction(() async {
      await _insertAllChunked(
        database,
        (b, chunk) => b.insertAll(database.teams, chunk),
        teamsToInsert,
        chunkSize: 400,
      );

      await _insertAllChunked(
        database,
        (b, chunk) => b.insertAll(database.leagues, chunk),
        leagueEntriesToInsert,
        chunkSize: 400,
      );

      await _insertAllChunked(
        database,
        (b, chunk) => b.insertAll(database.players, chunk),
        playersToInsert,
        chunkSize: 800,
      );

      await _insertAllChunked(
        database,
        (b, chunk) => b.insertAll(database.playerSkills, chunk),
        skillsToInsert,
        chunkSize: 800,
      );
    });

    swTotal.stop();
    debugPrint(
      '🌱 seedLeagueCareer($leagueId): insert teams=${teamsToInsert.length} players=${playersToInsert.length} skills=${skillsToInsert.length} en ${swTotal.elapsedMilliseconds}ms',
    );
    return userTeamId;
  }

  // 🌍 NUEVO MÉTODO DE SEEDING GLOBAL
  static const List<String> _globalLeagueFiles = [
    'assets/seed_data/premier_league.json',
    'assets/seed_data/championship.json',
    'assets/seed_data/la_liga.json',
    'assets/seed_data/segunda_division.json',
    'assets/seed_data/serie_a.json',
    'assets/seed_data/serie_b.json',
    'assets/seed_data/bundesliga.json',
    'assets/seed_data/2_bundesliga.json',
    'assets/seed_data/ligue_1.json',
    'assets/seed_data/ligue_2.json',
  ];

  static Future<String> seedGlobalCareer({
    required db.AppDatabase database,
    required String userId,
    required String userLeagueId,
    required String userCountryId,
    required String selectedTeamName,
    required PositionMapper mapPosition,
    required PositionDetailMapper mapPositionDetail,
  }) async {
    final swTotal = Stopwatch()..start();
    final now = DateTime.now();

    final existingTeams = await database.select(database.teams).get();

    if (existingTeams.length > 50) {
      debugPrint(
        '🔍 seedGlobalCareer: Detectados ${existingTeams.length} equipos existentes',
      );
      final teamIds = existingTeams.map((t) => t.id).toList();
      final hasAnyPlayers =
          await (database.select(database.players)
                ..where((p) => p.teamId.isIn(teamIds))
                ..limit(1))
              .getSingleOrNull();

      if (hasAnyPlayers != null) {
        debugPrint(
          '✅ seedGlobalCareer: BD ya tiene jugadores, buscando equipo...',
        );
        final selected = existingTeams.where((t) => t.name == selectedTeamName);
        final team = selected.isNotEmpty ? selected.first : null;
        if (team != null) {
          debugPrint(
            '✅ seedGlobalCareer: Equipo encontrado, reseteando tabla...',
          );
          final userLeagueTeams = existingTeams
              .where((t) => t.leagueId == userLeagueId)
              .toList();
          await _resetLeagueEntries(
            database,
            userLeagueId,
            userLeagueTeams,
            now,
          );
          swTotal.stop();
          debugPrint(
            '♻️ seedGlobalCareer: Reutilizando BD Global en ${swTotal.elapsedMilliseconds}ms',
          );
          return team.id;
        }
      }

      // Limpieza severa si corrompido o si cambió de liga
      debugPrint('🧽 seedGlobalCareer: Limpiando BD corrupta/incompleta...');
      await database.customStatement('DELETE FROM match_events');
      await database.customStatement('DELETE FROM match_stats');
      await database.customStatement('DELETE FROM matches');
      await database.customStatement('DELETE FROM player_skills');
      await database.customStatement('DELETE FROM players');
      await database.customStatement('DELETE FROM leagues');
      await database.customStatement('DELETE FROM teams');
      debugPrint('✅ seedGlobalCareer: BD limpiada');
    }

    final teamsToInsert = <db.TeamsCompanion>[];
    final leagueEntriesToInsert = <db.LeaguesCompanion>[];
    final playersToInsert = <db.PlayersCompanion>[];
    final skillsToInsert = <db.PlayerSkillsCompanion>[];

    String? userTeamId;

    debugPrint(
      '📊 seedGlobalCareer: Cargando ${_globalLeagueFiles.length} ligas...',
    );
    int fileCount = 0;
    for (final file in _globalLeagueFiles) {
      fileCount++;
      final swFile = Stopwatch()..start();
      debugPrint(
        '📂 Cargando archivo $fileCount/${_globalLeagueFiles.length}: $file',
      );
      final jsonString = await rootBundle.loadString(file);
      final data = json.decode(jsonString);
      swFile.stop();
      debugPrint('   ✅ Cargado en ${swFile.elapsedMilliseconds}ms');

      // CRÍTICO: Dar tiempo a la UI para respirar entre archivos
      if (fileCount % 2 == 0) {
        await Future.delayed(const Duration(milliseconds: 50));
      }

      final leagueData = data['league'] as Map<String, dynamic>;
      final teamsData = data['teams'] as List<dynamic>;

      final String genCountryId = (leagueData['country'] as String)
          .toLowerCase();
      final String genLevel = (leagueData['level'] == 1)
          ? 'primera'
          : 'segunda';
      final String currentLeagueId = '${genCountryId}_$genLevel';

      for (int i = 0; i < teamsData.length; i++) {
        final teamMap = teamsData[i] as Map<String, dynamic>;
        final teamName = teamMap['name'] as String;
        final playersData = teamMap['players'] as List<dynamic>;

        int totalRating = 0;
        for (final playerData in playersData) {
          totalRating +=
              (playerData as Map<String, dynamic>)['overallRating'] as int;
        }
        final avgRating = playersData.isEmpty
            ? 60
            : (totalRating / playersData.length).round();

        final teamId = _uuid.v4();
        final budgetMillions = teamMap['budgetMillions'] as int? ?? 50;

        // Calcular reputation basado en el rating del equipo
        final reputation = _calculateReputationFromRating(avgRating);

        teamsToInsert.add(
          db.TeamsCompanion(
            id: drift.Value(teamId),
            name: drift.Value(teamName),
            shortName: drift.Value(teamMap['shortName'] as String),
            badgeUrl: const drift.Value(null),
            leagueId: drift.Value(currentLeagueId),
            overallRating: drift.Value(avgRating),
            reputation: drift.Value(reputation),
            budgetMillions: drift.Value(budgetMillions),
            stadiumName: drift.Value(teamMap['stadium'] as String),
            city: drift.Value(teamMap['city'] as String),
            country: drift.Value(genCountryId),
            createdAt: drift.Value(now),
          ),
        );

        leagueEntriesToInsert.add(
          db.LeaguesCompanion(
            id: drift.Value(_uuid.v4()),
            competitionId: drift.Value(currentLeagueId),
            teamId: drift.Value(teamId),
            position: drift.Value(i + 1),
            played: const drift.Value(0),
            wins: const drift.Value(0),
            draws: const drift.Value(0),
            losses: const drift.Value(0),
            goalsFor: const drift.Value(0),
            goalsAgainst: const drift.Value(0),
            goalDifference: const drift.Value(0),
            points: const drift.Value(0),
            form: const drift.Value(''),
            createdAt: drift.Value(now),
            updatedAt: drift.Value(now),
          ),
        );

        if (teamName == selectedTeamName) {
          userTeamId = teamId;
        }

        for (final playerData in playersData) {
          final p = playerData as Map<String, dynamic>;
          final playerId = _uuid.v4();
          final age = p['age'] as int;
          final rating = p['overallRating'] as int;
          final position = mapPosition(p['position'] as String);
          // CONTRACT-SEED-FIX: duración variada anclada a la temporada simulada.
          final (contractEnd, contractYears) = seedContractForPlayer(
            playerId: playerId,
            age: age,
          );

          playersToInsert.add(
            db.PlayersCompanion(
              id: drift.Value(playerId),
              name: drift.Value('${p['firstName']} ${p['lastName']}'),
              imagePath: const drift.Value(''),
              nationality: drift.Value(p['nationality'] as String),
              position: drift.Value(position),
              positionDetail: drift.Value(
                mapPositionDetail(p['position'] as String),
              ),
              teamId: drift.Value(teamId),
              salary: drift.Value(p['salary'] as int),
              rating: drift.Value(rating),
              isFavourite: const drift.Value(false),
              isHot: const drift.Value(false),
              isInjured: const drift.Value(false),
              isYoungPlayer: drift.Value(age <= 21),
              isGrayscale: const drift.Value(false),
              age: drift.Value(age),
              // CLOCK-FIX: año de nacimiento derivado del calendario simulado.
              birthDate: drift.Value(
                '${GameClock.defaultSeasonStartYear - age}-06-15',
              ),
              contractEndDate: drift.Value(contractEnd),
              contractYearsRemaining: drift.Value(contractYears),
              marketValue: drift.Value(p['marketValue'] as int),
              potential: drift.Value(p['potential'] as int),
              createdAt: drift.Value(now),
              updatedAt: drift.Value(now),
              isSynced: const drift.Value(false),
              userId: drift.Value(userId),
            ),
          );

          final s = _skillsForPosition(position, rating);
          skillsToInsert.add(
            db.PlayerSkillsCompanion(
              id: drift.Value(_uuid.v4()),
              playerId: drift.Value(playerId),
              pace: drift.Value(s[0]),
              shooting: drift.Value(s[1]),
              passing: drift.Value(s[2]),
              dribbling: drift.Value(s[3]),
              defending: drift.Value(s[4]),
              physical: drift.Value(s[5]),
              tackling: drift.Value(s[6]),
              positioning: drift.Value(s[7]),
              vision: drift.Value(s[8]),
              crossing: drift.Value(s[9]),
              finishing: drift.Value(s[10]),
              heading: drift.Value(s[11]),
              shortPassing: drift.Value(s[12]),
              longPassing: drift.Value(s[13]),
              ballControl: drift.Value(s[14]),
              acceleration: drift.Value(s[15]),
              stamina: drift.Value(s[16]),
              strength: drift.Value(s[17]),
              aggression: drift.Value(s[18]),
              composure: drift.Value(s[19]),
              createdAt: drift.Value(now),
              updatedAt: drift.Value(now),
              isSynced: const drift.Value(false),
            ),
          );
        }
      }
    }

    if (userTeamId == null) {
      throw Exception('No se encontró el equipo seleccionado en la liga.');
    }

    debugPrint(
      '💾 seedGlobalCareer: Insertando ${teamsToInsert.length} equipos, ${playersToInsert.length} jugadores...',
    );
    final swInsert = Stopwatch()..start();
    await database.transaction(() async {
      debugPrint('   📝 Insertando equipos...');
      await _insertAllChunked(
        database,
        (b, chunk) => b.insertAll(database.teams, chunk),
        teamsToInsert,
        chunkSize: 400,
      );
      debugPrint('   📝 Insertando clasificación...');
      await _insertAllChunked(
        database,
        (b, chunk) => b.insertAll(database.leagues, chunk),
        leagueEntriesToInsert,
        chunkSize: 400,
      );
      debugPrint('   📝 Insertando jugadores...');
      await _insertAllChunked(
        database,
        (b, chunk) => b.insertAll(database.players, chunk),
        playersToInsert,
        chunkSize: 800,
      );
      debugPrint('   📝 Insertando habilidades...');
      await _insertAllChunked(
        database,
        (b, chunk) => b.insertAll(database.playerSkills, chunk),
        skillsToInsert,
        chunkSize: 800,
      );
    });
    swInsert.stop();
    debugPrint(
      '   ✅ Inserción completada en ${swInsert.elapsedMilliseconds}ms',
    );

    swTotal.stop();
    debugPrint(
      '🌱 seedGlobalCareer: ${teamsToInsert.length} teams, ${playersToInsert.length} players en ${swTotal.elapsedMilliseconds}ms',
    );

    // MÁQUINA DE TÁCTICA AUTOMÁTICA
    // Una vez que toda la DB ha sido guardada, seleccionamos los mejores 11 jugadores
    // para un 4-3-3 predeterminado para el equipo del usuario
    debugPrint('⚽ seedGlobalCareer: Creando táctica predeterminada...');
    await _createDefaultUserTactic(database, userId, userTeamId);
    debugPrint('✅ seedGlobalCareer: Táctica creada');

    return userTeamId;
  }

  static Future<void> _createDefaultUserTactic(
    db.AppDatabase database,
    String userId,
    String teamId,
  ) async {
    // 1. Obtener todos los jugadores del usuario
    final roster = await (database.select(
      database.players,
    )..where((p) => p.teamId.equals(teamId))).get();
    if (roster.isEmpty) return;

    // 2. Separar por posición general y ordenar por rating (mayor a menor)
    final goalkeepers = roster.where((p) => p.position == 'portero').toList()
      ..sort((a, b) => b.rating.compareTo(a.rating));
    final defenders = roster.where((p) => p.position == 'defensa').toList()
      ..sort((a, b) => b.rating.compareTo(a.rating));
    final midfielders = roster.where((p) => p.position == 'medio').toList()
      ..sort((a, b) => b.rating.compareTo(a.rating));
    final attackers = roster.where((p) => p.position == 'delantero').toList()
      ..sort((a, b) => b.rating.compareTo(a.rating));

    // 3. Crear Táctica Base
    final tacticId = _uuid.v4();
    final now = DateTime.now();
    await database
        .into(database.tactics)
        .insert(
          db.TacticsCompanion(
            id: drift.Value(tacticId),
            userId: drift.Value(userId),
            name: const drift.Value('Táctica Inicial'),
            formation: const drift.Value('4-3-3'),
            mentalidad: const drift.Value('equilibrada'),
            presion: const drift.Value(0.5),
            amplitud: const drift.Value(0.5),
            ritmo: const drift.Value(0.5),
            isActive: const drift.Value(true),
            createdAt: drift.Value(now),
            updatedAt: drift.Value(now),
            isSynced: const drift.Value(false),
          ),
        );

    // 4. Mapeo de (Rol/Número) a Coordenadas (X, Y) para 4-3-3
    final positionsMap = <Map<String, dynamic>>[
      // Portero (1)
      {
        'id': goalkeepers.isNotEmpty ? goalkeepers.first.id : null,
        'x': 0.1,
        'y': 0.5,
        'num': 1,
      },
      // Defensas (4)
      {
        'id': defenders.isNotEmpty ? defenders[0].id : null,
        'x': 0.25,
        'y': 0.2,
        'num': 2,
      }, // LI
      {
        'id': defenders.length > 1 ? defenders[1].id : null,
        'x': 0.25,
        'y': 0.8,
        'num': 3,
      }, // LD
      {
        'id': defenders.length > 2 ? defenders[2].id : null,
        'x': 0.2,
        'y': 0.4,
        'num': 4,
      }, // DFC 1
      {
        'id': defenders.length > 3 ? defenders[3].id : null,
        'x': 0.2,
        'y': 0.6,
        'num': 5,
      }, // DFC 2
      // Medios (3)
      {
        'id': midfielders.isNotEmpty ? midfielders[0].id : null,
        'x': 0.5,
        'y': 0.5,
        'num': 6,
      }, // MCD/MC
      {
        'id': midfielders.length > 1 ? midfielders[1].id : null,
        'x': 0.6,
        'y': 0.3,
        'num': 8,
      }, // MC Izq
      {
        'id': midfielders.length > 2 ? midfielders[2].id : null,
        'x': 0.6,
        'y': 0.7,
        'num': 10,
      }, // MC Der
      // Delanteros (3)
      {
        'id': attackers.isNotEmpty ? attackers[0].id : null,
        'x': 0.85,
        'y': 0.5,
        'num': 9,
      }, // DC
      {
        'id': attackers.length > 1 ? attackers[1].id : null,
        'x': 0.8,
        'y': 0.2,
        'num': 11,
      }, // EI
      {
        'id': attackers.length > 2 ? attackers[2].id : null,
        'x': 0.8,
        'y': 0.8,
        'num': 7,
      }, // ED
    ];

    // 5. Insertar Posiciones de los Jugadores Elegidos
    final positionsToInsert = <db.PlayerPositionsCompanion>[];
    for (var pos in positionsMap) {
      if (pos['id'] != null) {
        positionsToInsert.add(
          db.PlayerPositionsCompanion(
            id: drift.Value(_uuid.v4()),
            tacticId: drift.Value(tacticId),
            playerId: drift.Value(pos['id'] as String),
            positionX: drift.Value(pos['x'] as double),
            positionY: drift.Value(pos['y'] as double),
            playerNumber: drift.Value(pos['num'] as int),
            createdAt: drift.Value(now),
            updatedAt: drift.Value(now),
          ),
        );
      }
    }
    await database.batch(
      (b) => b.insertAll(database.playerPositions, positionsToInsert),
    );
  }

  static Future<void> _resetLeagueEntries(
    db.AppDatabase database,
    String leagueId,
    List<db.Team> teams,
    DateTime now,
  ) async {
    await database.transaction(() async {
      await (database.delete(
        database.leagues,
      )..where((l) => l.competitionId.equals(leagueId))).go();

      final entries = <db.LeaguesCompanion>[];
      for (int i = 0; i < teams.length; i++) {
        entries.add(
          db.LeaguesCompanion(
            id: drift.Value(_uuid.v4()),
            competitionId: drift.Value(leagueId),
            teamId: drift.Value(teams[i].id),
            position: drift.Value(i + 1),
            played: const drift.Value(0),
            wins: const drift.Value(0),
            draws: const drift.Value(0),
            losses: const drift.Value(0),
            goalsFor: const drift.Value(0),
            goalsAgainst: const drift.Value(0),
            goalDifference: const drift.Value(0),
            points: const drift.Value(0),
            form: const drift.Value(''),
            createdAt: drift.Value(now),
            updatedAt: drift.Value(now),
          ),
        );
      }

      await _insertAllChunked(
        database,
        (b, chunk) => b.insertAll(database.leagues, chunk),
        entries,
        chunkSize: 400,
      );
    });
  }

  static Future<void> _clearLeagueData(
    db.AppDatabase database,
    String leagueId,
    List<db.Team> existingTeams,
  ) async {
    final teamIds = existingTeams.map((t) => t.id).toList();

    await database.transaction(() async {
      // 1) Borrar fixtures/partidos asociados a esa liga/equipos.
      //    SQL directo para evitar pasar listas enormes por Dart.
      final placeholders = List.filled(teamIds.length, '?').join(',');
      final teamArgs = <Object?>[...teamIds];
      await database.customStatement(
        'DELETE FROM match_events WHERE match_id IN (SELECT id FROM matches WHERE competition = ? OR home_team_id IN ($placeholders) OR away_team_id IN ($placeholders))',
        [leagueId, ...teamArgs, ...teamArgs],
      );
      await database.customStatement(
        'DELETE FROM match_stats WHERE match_id IN (SELECT id FROM matches WHERE competition = ? OR home_team_id IN ($placeholders) OR away_team_id IN ($placeholders))',
        [leagueId, ...teamArgs, ...teamArgs],
      );
      await database.customStatement(
        'DELETE FROM matches WHERE competition = ? OR home_team_id IN ($placeholders) OR away_team_id IN ($placeholders)',
        [leagueId, ...teamArgs, ...teamArgs],
      );

      // 2) Borrar skills y jugadores
      await database.customStatement(
        'DELETE FROM player_skills WHERE player_id IN (SELECT id FROM players WHERE team_id IN ($placeholders))',
        [...teamArgs],
      );
      await database.customStatement(
        'DELETE FROM players WHERE team_id IN ($placeholders)',
        [...teamArgs],
      );

      // 3) Borrar tabla de liga (standings)
      await (database.delete(
        database.leagues,
      )..where((l) => l.competitionId.equals(leagueId))).go();

      // 4) Borrar equipos
      await (database.delete(
        database.teams,
      )..where((t) => t.leagueId.equals(leagueId))).go();
    });
  }

  static Future<void> _insertAllChunked<T extends drift.Insertable<dynamic>>(
    db.AppDatabase database,
    void Function(drift.Batch batch, List<T> chunk) op,
    List<T> items, {
    required int chunkSize,
  }) async {
    if (items.isEmpty) return;

    for (int i = 0; i < items.length; i += chunkSize) {
      final end = (i + chunkSize < items.length) ? i + chunkSize : items.length;
      final chunk = items.sublist(i, end);
      await database.batch((b) {
        op(b, chunk);
      });
    }
  }

  static List<int> _skillsForPosition(String position, int r) {
    int c(int v) => v.clamp(30, 99);
    switch (position) {
      case 'portero':
        return [
          c(r - 5),
          c(r - 35),
          c(r - 5),
          c(r - 25),
          c(r + 5),
          c(r + 5),
          c(r - 10),
          c(r + 15),
          c(r - 5),
          c(r - 25),
          c(r - 35),
          c(r - 5),
          c(r - 5),
          c(r),
          c(r - 15),
          c(r - 5),
          c(r),
          c(r + 5),
          c(r),
          c(r + 10),
        ];
      case 'defensa':
        return [
          c(r - 10),
          c(r - 22),
          c(r - 5),
          c(r - 15),
          c(r + 15),
          c(r + 10),
          c(r + 15),
          c(r + 10),
          c(r),
          c(r - 10),
          c(r - 22),
          c(r + 15),
          c(r - 5),
          c(r),
          c(r - 5),
          c(r - 10),
          c(r + 5),
          c(r + 15),
          c(r + 10),
          c(r),
        ];
      case 'medio':
        return [
          c(r),
          c(r - 5),
          c(r + 10),
          c(r),
          c(r - 5),
          c(r),
          c(r - 5),
          c(r + 10),
          c(r + 10),
          c(r + 5),
          c(r - 5),
          c(r - 5),
          c(r + 10),
          c(r + 5),
          c(r + 10),
          c(r),
          c(r),
          c(r),
          c(r - 5),
          c(r + 5),
        ];
      case 'delantero':
      default:
        return [
          c(r + 10),
          c(r + 15),
          c(r),
          c(r + 10),
          c(r - 20),
          c(r),
          c(r - 15),
          c(r + 15),
          c(r + 5),
          c(r),
          c(r + 15),
          c(r + 10),
          c(r - 5),
          c(r - 5),
          c(r + 10),
          c(r + 10),
          c(r),
          c(r + 5),
          c(r),
          c(r + 10),
        ];
    }
  }

  /// Calcula la reputación del club basado en el rating promedio del equipo
  /// Rating 85+ → Reputation 90-95 (equipos élite)
  /// Rating 80-84 → Reputation 80-89 (equipos muy buenos)
  /// Rating 75-79 → Reputation 70-79 (equipos buenos)
  /// Rating 70-74 → Reputation 60-69 (equipos medianos)
  /// Rating 65-69 → Reputation 50-59 (equipos modestos)
  /// Rating <65 → Reputation 40-49 (equipos pequeños)
  static int _calculateReputationFromRating(int avgRating) {
    if (avgRating >= 85) return 90 + (avgRating - 85); // 90-95
    if (avgRating >= 80) return 80 + (avgRating - 80); // 80-89
    if (avgRating >= 75) return 70 + (avgRating - 75); // 70-79
    if (avgRating >= 70) return 60 + (avgRating - 70); // 60-69
    if (avgRating >= 65) return 50 + (avgRating - 65); // 50-59
    return 40 + (avgRating - 60).clamp(0, 9); // 40-49
  }
}
