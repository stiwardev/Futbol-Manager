import 'dart:developer' as developer;
import 'dart:math';
import 'package:drift/drift.dart' show Value, Variable;
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../history/world_history_service.dart';
import '../logging/app_logger.dart';
import '../models/player_personality.dart';
import '../services/news_generator_service.dart';
import '../utils/position_helper.dart';

/// Motor de ciclo de vida de jugadores
///
/// Responsable de:
/// - Retirar jugadores mayores de 38-40 años
/// - Procesar contratos expirados al final de temporada
/// - Convertir jugadores libres en agentes libres
/// - Generar nuevos jugadores jóvenes cada temporada (regeneración)
class PlayerLifecycleEngine {
  final DataManager _dataManager;
  final NewsGeneratorService _newsGenerator;
  final Random _random = Random();

  PlayerLifecycleEngine({
    required DataManager dataManager,
    required NewsGeneratorService newsGenerator,
  }) : _dataManager = dataManager,
       _newsGenerator = newsGenerator;

  // ─────────────────────────────────────────────────────────────────────────
  // ── RETIREMENT SYSTEM ────────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────

  /// Procesar retiros de jugadores mayores
  ///
  /// DOC-SYNC: probabilidades REALES aplicadas (ver _shouldPlayerRetire):
  /// - Jugadores >= 40 años: retiro garantizado
  /// - Jugadores >= 36 años: 80% (90% si población > 800)
  /// - Jugadores >= 34 años: 60% (70% si población > 800)
  /// - Jugadores >= 32 con rating < 75: 40% (50% si población > 800)
  Future<List<String>> processPlayerRetirements() async {
    final retiredPlayers = <String>[];

    try {
      // Obtener todos los jugadores del juego
      final allPlayers = await _dataManager.playerRepository.getAllPlayers(
        limit: 10000,
      );
      final totalPopulation = allPlayers.length;

      // LOAN-GUARD-FIX: jugadores cedidos no se retiran desde aquí. Su
      // destino se resuelve al devolverse el préstamo (returnLoansEndingIn
      // Season corre ANTES que este método en el rollover); retirar a un
      // cedido generaba un "retirado jugando en otro club" y, con la
      // devolución posterior, una resurrección en plantilla.
      final activeLoans = await _dataManager.playerLoanRepository
          .getActiveLoans();
      final loanedPlayerIds = {for (final l in activeLoans) l.playerId};

      developer.log('🔍 Procesando retiros: $totalPopulation jugadores');

      for (final player in allPlayers) {
        // RET-FIX: saltar a los ya retirados (teamId=null + 'retired'). Antes
        // se re-evaluaban cada temporada → re-retiro con noticia duplicada.
        if (player.transferStatus == 'retired') continue;
        // LOAN-GUARD-FIX: saltar cedidos.
        if (loanedPlayerIds.contains(player.id)) continue;

        final shouldRetire = _shouldPlayerRetire(player, totalPopulation);

        if (shouldRetire) {
          await _retirePlayer(player);
          retiredPlayers.add(player.name);

          // Generar noticia de retiro
          await _newsGenerator.generateRetirementNews(
            playerName: player.name,
            age: player.age,
            position: player.position,
          );

          developer.log(
            '👴 ${player.name} (${player.age} años, ${player.rating} OVR) se retira',
          );
        }
      }

      developer.log('✅ ${retiredPlayers.length} jugadores retirados');
      return retiredPlayers;
    } catch (e, st) {
      developer.log('❌ ERROR procesando retiros: $e', stackTrace: st);
      return retiredPlayers;
    }
  }

  /// Determina si un jugador debe retirarse
  ///
  /// DOC-SYNC: estabilización de población real:
  /// - Si población > 800: presión de +10% (1 punto sobre 10) en TODAS las
  ///   ramas probabilísticas.
  bool _shouldPlayerRetire(db.Player player, int totalPopulation) {
    final age = player.age;
    final rating = player.rating;

    // AGING-BALANCE: con envejecimiento determinista (+1/temporada) los
    // veteranos 36+ acumulaban ~19% de la población (un futbolista real rara
    // vez juega más allá de los 36). Se endurecen los retiros por edad para
    // mantener una pirámide realista (<10% veteranos). La regeneración de
    // jóvenes compensa la salida para no colapsar la población.

    // Estabilización: presión extra de retiro si hay sobrepoblación.
    final pressure = totalPopulation > 800 ? 1 : 0;

    // Retiro garantizado >= 40 años
    if (age >= 40) return true;
    if (age >= 36) return _random.nextInt(10) < 8 + pressure; // 80% / 90%
    if (age >= 34) return _random.nextInt(10) < 6 + pressure; // 60% / 70%
    if (age >= 32 && rating < 75) {
      return _random.nextInt(10) < 4 + pressure; // 40% / 50%
    }
    return false;
  }

  /// Retira un jugador (elimina de equipo, libera contrato)
  Future<void> _retirePlayer(db.Player player) async {
    try {
      // 1. Terminar contrato si existe
      final contract = await _dataManager.contractRepository
          .getContractByPlayer(player.id);
      if (contract != null) {
        await _dataManager.contractRepository.terminateContract(contract.id);
      }

      // 2. Eliminar del equipo (convertir en agente libre retirado)
      await _dataManager.playerRepository.updatePlayer(
        player.id,
        teamId: null, // Sin equipo
        clearTeamId: true, // B10-FIX: anular el teamId (antes no salía de la plantilla)
        transferStatus: 'retired',
      );
    } catch (e) {
      developer.log('❌ Error retirando jugador ${player.name}: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ── CONTRACT EXPIRATION SYSTEM ───────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────

  /// Procesar contratos expirados al final de temporada
  ///
  /// Los jugadores con contratos vencidos se convierten en agentes libres
  Future<int> processExpiredContracts(String currentSeason) async {
    try {
      final allContracts = await _dataManager.contractRepository
          .getActiveContracts();

      int expiredCount = 0;

      for (final contract in allContracts) {
        if (_isContractExpired(contract, currentSeason)) {
          await _expireContract(contract);
          expiredCount++;

          developer.log(
            '📃 Contrato expirado: ${contract.playerId} - ${contract.endDate}',
          );
        }
      }

      developer.log('✅ $expiredCount contratos expirados procesados');
      return expiredCount;
    } catch (e, st) {
      developer.log('❌ ERROR procesando contratos: $e', stackTrace: st);
      return 0;
    }
  }

  /// ENG-06-FIX: un contrato expira al terminar su temporada, NO contra el
  /// reloj real. Los endDate se generan desde la temporada simulada (p. ej.
  /// '2032-06-30' para 2028/2029): con DateTime.now() NINGÚN contrato expiraba
  /// nunca (habría que esperar años reales) → no había bajas por fin de
  /// contrato ni agentes libres por vencimiento.
  bool _isContractExpired(db.Contract contract, String currentSeason) {
    try {
      final endDateStr = contract.endDate;
      if (endDateStr == null || endDateStr.isEmpty) return false;
      final endDate = DateTime.parse(endDateStr);

      // Año de fin de la temporada simulada (p. ej. '2024/2025' → 2025).
      final seasonEndYear = _seasonEndYear(currentSeason);
      if (seasonEndYear == null) {
        // Sin temporada válida: fallback al reloj real (comportamiento previo).
        return endDate.isBefore(DateTime.now());
      }
      return endDate.year <= seasonEndYear;
    } catch (e) {
      // FIX-LOG: false = "no expirado"; un contrato corrupto quedaría activo
      // para siempre. Debe ser rastreable.
      AppLogger.warning(
        'lifecycle: fecha de contrato no parseable, tratada como vigente: $e',
      );
      return false;
    }
  }

  /// Extrae el año final de 'YYYY/YYYY' (p. ej. '2024/2025' → 2025).
  int? _seasonEndYear(String? season) {
    if (season == null || season.isEmpty) return null;
    final parts = season.split('/');
    if (parts.length != 2) return null;
    return int.tryParse(parts[1].trim());
  }

  /// Expira un contrato y convierte al jugador en agente libre
  Future<void> _expireContract(db.Contract contract) async {
    try {
      // LOAN-GUARD-FIX: no expirar contratos de jugadores CEIDOS. El jugador
      // juega en otro club: convertirlo en agente libre desde el club
      // cedente rompía la cesión (agente libre que sigue jugando de cedido).
      // Su contrato se revisa la temporada en que vuelva.
      final loans = await _dataManager.playerLoanRepository
          .getActiveLoansForPlayer(contract.playerId);
      if (loans.isNotEmpty) {
        developer.log(
          '⏭️ Contrato ${contract.id} NO expirado: jugador cedido '
          '(${contract.playerId})',
        );
        return;
      }

      // 1. Marcar contrato como expirado
      await _dataManager.contractRepository.updateContract(
        contract.id,
        status: 'expired',
      );

      // 2. Convertir jugador en agente libre
      await _dataManager.playerRepository.updatePlayer(
        contract.playerId,
        teamId: null,
        clearTeamId: true, // B10-FIX: anular el teamId (antes no salía de la plantilla)
        transferStatus: 'free_agent',
      );

      // 3. Generar noticia de agente libre
      final player = await _dataManager.playerRepository.getPlayer(
        contract.playerId,
      );
      if (player != null && player.rating >= 75) {
        await _newsGenerator.generateFreeAgentNews(
          playerName: player.name,
          position: player.position,
          rating: player.rating,
          age: player.age, // ENG-16-FIX: edad real
        );
      }
    } catch (e) {
      developer.log('❌ Error expirando contrato ${contract.id}: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ── AUTOMATIC YOUTH REGENERATION ─────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────

  /// Genera nuevos jugadores jóvenes al final de temporada
  ///
  /// ENG-10-FIX: regenera jóvenes en TODAS las ligas del juego. Antes solo se
  /// regeneraba la liga del usuario mientras los retiros barrian TODO el
  /// mundo → las otras 9 ligas se despoblaban temporada a temporada y el
  /// mercado AI se vaciaba a largo plazo.
  Future<int> generateSeasonalYouthPlayersForAllLeagues() async {
    try {
      final allTeams = await _dataManager.teamRepository.getAllTeams();
      final leagueIds = <String>{
        for (final t in allTeams)
          if (t.leagueId != null && t.leagueId!.isNotEmpty) t.leagueId!,
      };

      int totalGenerated = 0;
      for (final lid in leagueIds) {
        totalGenerated += await generateSeasonalYouthPlayers(lid);
      }
      return totalGenerated;
    } catch (e, st) {
      developer.log('❌ ERROR regenerando jóvenes: $e', stackTrace: st);
      return 0;
    }
  }

  /// Cada equipo en la liga recibe 1-3 nuevos jugadores jóvenes (16-18 años)
  /// para mantener la población estable a lo largo de 20+ temporadas
  ///
  /// Estabilización: reduce generación si población > 800
  Future<int> generateSeasonalYouthPlayers(String leagueId) async {
    try {
      // Obtener población total para estabilización
      final allPlayers = await _dataManager.playerRepository.getAllPlayers(
        limit: 10000,
      );
      final totalPopulation = allPlayers.length;

      // Obtener todos los equipos de la liga
      final teams = await _dataManager.teamRepository.getTeamsByLeague(
        leagueId,
      );

      int totalGenerated = 0;

      for (final team in teams) {
        // FIX-AUDIT-BALANCE2: la generación debe respetar el tamaño de la
        // plantilla. Antes se añadían 1-4 jóvenes por equipo CADA temporada
        // sin mirar la plantilla: los equipos con baja rotación crecían sin
        // techo (detectado: plantillas de 66-77 jugadores tras 20 temporadas,
        // vs límite sano de 25). Tope duro 25 = mismo máximo que la UI/IA.
        final rosterSize =
            await _dataManager.playerRepository.getPlayersByTeam(team.id);
        var count = _calculateYouthGenerationCount(totalPopulation);
        if (rosterSize.length >= 25) {
          count = 0;
        } else if (rosterSize.length + count > 25) {
          count = 25 - rosterSize.length;
        }

        for (int i = 0; i < count; i++) {
          final leagueId = team.leagueId ?? '';
          if (leagueId.isNotEmpty) {
            await _generateYoungPlayer(team.id, leagueId);
            totalGenerated++;
          }
        }
      }

      developer.log(
        '✅ $totalGenerated jugadores jóvenes generados (población total: $totalPopulation)',
      );
      return totalGenerated;
    } catch (e, st) {
      developer.log('❌ ERROR generando jóvenes: $e', stackTrace: st);
      return 0;
    }
  }

  /// Calcula cuántos jóvenes generar por equipo
  ///
  /// DOC-SYNC: estabilización de población REAL:
  /// - Si población <= 800: 1-3 jóvenes (promedio ~2.2)
  /// - Si población > 800: 1-3 jóvenes sesgados a la baja (20% → 1,
  ///   40% → 2, 40% → 3; promedio ~2.2 también, mínimo elevado para
  ///   compensar los retiros más agresivos de AGING-BALANCE)
  int _calculateYouthGenerationCount(int totalPopulation) {
    final random = _random.nextInt(10);

    // Reducir generación si población > 800 (AGING-BALANCE: se sube el mínimo
    // para compensar retiros de veteranos más agresivos sin colapsar).
    if (totalPopulation > 800) {
      if (random < 2) return 1; // 20%
      if (random < 6) return 2; // 40%
      return 3; // 40%
    }

    // Comportamiento normal (población <= 800)
    if (random < 2) return 2; // 20%
    if (random < 8) return 3; // 60%
    return 4; // 20%
  }

  /// Genera un jugador joven para un equipo
  Future<void> _generateYoungPlayer(String teamId, String leagueId) async {
    try {
      final firstName = _randomFirstName();
      final lastName = _randomLastName();
      final name = '$firstName $lastName';
      final position = _randomPosition();
      final positionDetail = _mapPositionToDetail(position);
      final age = 16 + _random.nextInt(3); // 16-18 (FIXED random)
      final nationality = _randomNationality();

      // Rating inicial: 55-65 (margen de crecimiento)
      final baseRating = 55 + _random.nextInt(11); // (FIXED random)

      // Potencial: 70-85
      final potential = 70 + _random.nextInt(16); // (FIXED random)

      // Valor de mercado bajo: €500k - €3M
      final marketValue = 500000 + _random.nextInt(2500000); // (FIXED random)

      // Salario bajo: €1k - €5k semanal
      final salary = 1000 + _random.nextInt(4000); // (FIXED random)

      final playerId = await _dataManager.playerRepository.createPlayerFast(
        teamId: teamId,
        name: name,
        // POS-FIX: la BD interna usa posiciones generales en español; el
        // código FIFA crudo ('GK','CB'...) rompía desarrollo posicional,
        // tácticas y filtros. El detalle conserva el mapeo específico.
        position: PositionHelper.normalizeGeneralPosition(position),
        positionDetail: positionDetail,
        nationality: nationality,
        age: age,
        rating: baseRating,
        potential: potential,
        marketValue: marketValue,
        salary: salary,
      );

      // ═══ NEW: Generate personality for youth player ═══
      try {
        final personality = PlayerPersonality.generateRandom(playerId);
        await _savePlayerPersonality(personality);

        developer.log(
          '   🎭 Personality: ${personality.traits.map((t) => t.name).join(", ")}',
        );
      } catch (e) {
        developer.log('   ⚠️ Failed to generate personality: $e');
      }

      developer.log(
        '🌱 Nuevo joven: $firstName $lastName ($age años, $position, $baseRating OVR, pot $potential)',
      );
    } catch (e) {
      developer.log('❌ Error generando joven: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ── RANDOM GENERATION HELPERS ────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────

  static const _firstNames = [
    'Alex',
    'David',
    'James',
    'Michael',
    'Daniel',
    'Lucas',
    'Marco',
    'Diego',
    'Carlos',
    'Luis',
    'Juan',
    'Pedro',
    'Miguel',
    'Antonio',
    'Jose',
    'Manuel',
    'Francisco',
    'Rafael',
    'Fernando',
    'Sergio',
    'Pablo',
    'Javier',
    'Ricardo',
    'Roberto',
    'Eduardo',
    'Raul',
    'Gonzalo',
    'Andres',
    'Mateo',
    'Leo',
  ];

  static const _lastNames = [
    'Smith',
    'Johnson',
    'Williams',
    'Brown',
    'Jones',
    'Garcia',
    'Rodriguez',
    'Martinez',
    'Lopez',
    'Gonzalez',
    'Perez',
    'Sanchez',
    'Ramirez',
    'Torres',
    'Rivera',
    'Gomez',
    'Hernandez',
    'Diaz',
    'Moreno',
    'Silva',
    'Santos',
    'Fernandez',
    'Cruz',
    'Flores',
    'Vargas',
    'Castillo',
    'Mendoza',
    'Alvarez',
  ];

  static const _positions = [
    // FIX-AUDIT-BALANCE: distribución alineada con el equilibrio a largo
    // plazo. Antes GK era solo 2/20 (10%) → tras ~20 temporadas de retiros
    // uniformes los equipos caían por debajo del mínimo sano de 2 porteros
    // (detectado por AUDIT-2 del sistema). Nuevo reparto objetivo sobre una
    // plantilla de 25: GK ~15% (≈3.8), DEF ~35% (≈8.8), MED ~30% (≈7.5),
    // DEL ~20% (≈5.0) — todos con margen sobre sus mínimos.
    'GK', 'GK', 'GK', // 3 GK
    'CB', 'CB', 'CB', // 3 CB
    'LB', 'LB', 'RB', 'RB', // 4 laterales
    'CDM', 'CDM', 'CM', 'CM', 'CAM', 'CAM', // 6 mediocampistas
    'LW', 'RW', // 2 extremos
    'ST', 'ST', // 2 delanteros centro
  ];

  static const _nationalities = [
    'England',
    'Spain',
    'France',
    'Germany',
    'Italy',
    'Brazil',
    'Argentina',
    'Portugal',
    'Netherlands',
    'Belgium',
    'Croatia',
    'Colombia',
    'Uruguay',
    'Mexico',
    'USA',
    'Japan',
    'South Korea',
    'Denmark',
    'Sweden',
    'Norway',
  ];

  String _randomFirstName() {
    final index = _random.nextInt(_firstNames.length); // (FIXED random)
    return _firstNames[index];
  }

  String _randomLastName() {
    final index = _random.nextInt(_lastNames.length); // (FIXED random)
    return _lastNames[index];
  }

  String _randomPosition() {
    final index = _random.nextInt(_positions.length); // (FIXED random)
    return _positions[index];
  }

  String _randomNationality() {
    final index = _random.nextInt(_nationalities.length); // (FIXED random)
    return _nationalities[index];
  }

  /// Mapea posición a positionDetail
  String _mapPositionToDetail(String position) {
    switch (position) {
      case 'GK':
        return 'Goalkeeper';
      case 'CB':
        return 'Center Back';
      case 'LB':
        return 'Left Back';
      case 'RB':
        return 'Right Back';
      case 'CDM':
        return 'Defensive Midfielder';
      case 'CM':
        return 'Central Midfielder';
      case 'CAM':
        return 'Attacking Midfielder';
      case 'LW':
        return 'Left Winger';
      case 'RW':
        return 'Right Winger';
      case 'ST':
        return 'Striker';
      default:
        return 'Midfielder';
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ── COMPREHENSIVE SEASON END PROCESSING ──────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────

  /// Procesa el ciclo de vida completo al final de temporada
  ///
  /// Orden de ejecución:
  /// 1. Retirar jugadores mayores (38-40)
  /// 2. Procesar contratos expirados (->agentes libres)
  /// 3. Generar nuevos jugadores jóvenes (regeneración)
  Future<Map<String, int>> processSeasonEnd({
    required String currentSeason,
    required String leagueId,
  }) async {
    final results = <String, int>{};

    developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    developer.log(
      '🔄 PROCESANDO CICLO DE VIDA - FIN DE TEMPORADA $currentSeason',
    );
    developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');

    // 1. World history recording (campeón, pichichi, hitos y leyendas).
    //    F3-FIX: va ANTES de retiros/contratos expirados. Antes iba después:
    //    los retirados/expirados ya tenían teamId='free_agent' (clearTeamId)
    //    y las leyendas se registraban bajo el equipo inexistente 'Agente
    //    Libre'; además, un pichichi que se retiraba perdía su atribución a
    //    la liga (el filtro por leagueTeamIds ya no lo encontraba).
    try {
      final historyService = WorldHistoryService(dataManager: _dataManager);

      // 1a. Record season champion from league table
      final leagueTable = await _dataManager.leagueRepository.getLeagueTable(
        leagueId,
      );
      if (leagueTable.isNotEmpty) {
        // TEM-17-FIX: desempate por diferencia de goles y goles a favor
        // (antes solo por puntos → campeón arbitrario en empates a puntos).
        leagueTable.sort((a, b) {
          final byPoints = b.points.compareTo(a.points);
          if (byPoints != 0) return byPoints;
          final byGd = b.goalDifference.compareTo(a.goalDifference);
          if (byGd != 0) return byGd;
          return b.goalsFor.compareTo(a.goalsFor);
        });
        final champion = leagueTable.first;
        final team = await _dataManager.teamRepository.getTeam(champion.teamId);
        await historyService.recordSeasonChampion(
          season: currentSeason,
          leagueId: leagueId,
          teamId: champion.teamId,
          teamName: team?.name ?? champion.teamId,
          points: champion.points,
        );
      }

      // 1b. Record top scorer
      // H6-FIX: el pichichi de temporada debe ser de ESTA liga (antes se
      // calculaba sobre TODOS los jugadores y se guardaba con el leagueId del
      // usuario: un goleador de la Premier aparecía como pichichi de tu liga).
      // H1-FIX: límite alto para no truncar al top-100 por rating.
      final leagueTeams = await _dataManager.teamRepository.getTeamsByLeague(
        leagueId,
      );
      final leagueTeamIds = {for (final t in leagueTeams) t.id};
      final allPlayers = await _dataManager.playerRepository.getAllPlayers(
        limit: 10000,
      );
      final leaguePlayers = allPlayers
          .where((p) => leagueTeamIds.contains(p.teamId))
          .toList();
      if (leaguePlayers.isNotEmpty) {
        // SEASON-STATS-FIX: pichichi por goles DE TEMPORADA (season_goals,
        // v11), no de carrera. Antes usaba goals acumulados: desde la 2ª
        // temporada el registro histórico quedaba inflado/corrupto.
        final topScorer = leaguePlayers.reduce(
          (a, b) => a.seasonGoals > b.seasonGoals ? a : b,
        );
        if (topScorer.seasonGoals > 0) {
          await historyService.recordTopScorer(
            season: currentSeason,
            leagueId: leagueId,
            playerId: topScorer.id,
            playerName: topScorer.name,
            goals: topScorer.seasonGoals,
          );
        }

        // 1c. Check milestones and mark club legends
        // F3-FIX: aquí los jugadores aún tienen su teamId real (todavía no
        // se han retirado ni expirado sus contratos), así que las leyendas se
        // registran bajo su club correcto y no bajo 'free_agent'.
        for (final player in allPlayers) {
          await historyService.checkMilestones(player.id);
          if (historyService.isClubLegend(player)) {
            await historyService.markAsClubLegend(
              playerId: player.id,
              teamId: player.teamId,
            );
          }
        }
      }
    } catch (e) {
      developer.log('⚠️ World history recording failed: $e (non-critical)');
    }

    // 2. Retiros
    final retired = await processPlayerRetirements();
    results['retirements'] = retired.length;

    // 2b. ENG-07-FIX + FIX-AUDIT-PERF: +1 año de antigüedad para jugadores
    // con club real mediante UN UPDATE masivo (antes ~1000 updatePlayer fila
    // a fila). Excluye agentes libres/retirados por el centinela 'free_agent'
    // y por teamId nulo; corrige además el antiguo check 'teamId ==
    // free_agent' que nunca podía coincidir con la columna real.
    try {
      await _dataManager.database.customUpdate(
        'UPDATE players SET '
        'years_at_club = COALESCE(years_at_club, 0) + 1, '
        'updated_at = ?, is_synced = 0, version = version + 1 '
        "WHERE is_active = 1 AND transfer_status != 'retired' "
        "AND team_id IS NOT NULL AND team_id != '' "
        "AND team_id != 'free_agent'",
        variables: [Variable(DateTime.now())],
        updates: {_dataManager.database.players},
      );
    } catch (e) {
      developer.log('⚠️ Error incrementando yearsAtClub: $e (non-critical)');
    }

    // 3. Contratos expirados
    final expired = await processExpiredContracts(currentSeason);
    results['expired_contracts'] = expired;

    // 3b. AGING-FIX + FIX-AUDIT-PERF: envejecimiento determinista (+1 por
    // temporada) mediante UN UPDATE masivo (antes ~1000 updatePlayer fila a
    // fila). Los retirados no envejecen; tope de edad 45.
    try {
      final aged = await _dataManager.database.customUpdate(
        'UPDATE players SET '
        'age = age + 1, updated_at = ?, is_synced = 0, version = version + 1 '
        "WHERE is_active = 1 AND transfer_status != 'retired' AND age < 45",
        variables: [Variable(DateTime.now())],
        updates: {_dataManager.database.players},
      );
      results['aged_players'] = aged;
      developer.log('👴 Envejecimiento de temporada: $aged jugadores +1 año');
    } catch (e) {
      developer.log('⚠️ Error en envejecimiento de temporada: $e');
    }

    // 4. Regeneración de jóvenes.
    // ENG-10-FIX: en TODAS las ligas (antes solo la del usuario → las otras
    // 9 se despoblaban).
    final generated = await generateSeasonalYouthPlayersForAllLeagues();
    results['new_youth_players'] = generated;

    developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    developer.log('✅ RESUMEN CICLO DE VIDA:');
    developer.log('   - Jugadores retirados: ${results['retirements']}');
    developer.log('   - Contratos expirados: ${results['expired_contracts']}');
    developer.log('   - Jóvenes generados: ${results['new_youth_players']}');
    developer.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');

    return results;
  }

  // ═════ HELPER: Save Player Personality ═════
  Future<void> _savePlayerPersonality(PlayerPersonality personality) async {
    try {
      final database = _dataManager.database;
      await database
          .into(database.playerPersonalities)
          .insert(
            db.PlayerPersonalitiesCompanion.insert(
              id: personality.playerId,
              playerId: personality.playerId,
              traitsJson: personality.toJson(),
              ambitionLevel: Value(personality.ambitionLevel),
              loyaltyLevel: Value(personality.loyaltyLevel),
              professionalismLevel: Value(personality.professionalismLevel),
              temperamentLevel: Value(personality.temperamentLevel),
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ),
          );
    } catch (e) {
      developer.log('⚠️ Failed to save personality: $e');
    }
  }
}
