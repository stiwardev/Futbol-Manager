import 'dart:math';
import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../logging/app_logger.dart';
import '../services/player_rating_changes_service.dart';
import '../services/interfaces.dart';
import '../services/game_clock.dart';
import '../utils/position_helper.dart';

/// Player Development System
///
/// Manages player growth, aging, and evolution:
/// - Weekly skill progression based on training and playing time
/// - Age-related performance curves
/// - Position-specific development
/// - Injury recovery handling
/// - Rating recalculation based on performance
///
/// This class implements [DevelopmentEngine] interface for dependency injection.
///
/// ARCHITECTURE NOTES:
/// - Receives PlayerRatingChangesService via constructor (DI friendly)
/// - No longer creates rating service internally
/// - All calculations are encapsulated with clear side effects
/// - Batch processing for better performance
///
/// USAGE:
/// ```dart
/// final engine = PlayerDevelopmentEngine(
///   dataManager: dataManager,
///   ratingService: playerRatingChangesService,
/// );
/// await engine.processWeeklyDevelopment();
/// await engine.developPlayer(playerRecord);
/// ```
class PlayerDevelopmentEngine implements DevelopmentEngine {
  final DataManager _dataManager;
  final PlayerRatingChangesService _ratingChangesService;
  final Random _random;

  /// Creates a new PlayerDevelopmentEngine with dependency injection
  ///
  /// Parameters:
  /// - [dataManager]: Data manager for repository access
  /// - [ratingChangesService]: Service for tracking player rating changes
  /// - [seed]: Random seed for deterministic simulation (optional; útil en tests)
  PlayerDevelopmentEngine({
    required DataManager dataManager,
    required PlayerRatingChangesService ratingChangesService,
    int? seed,
  }) : _dataManager = dataManager,
       _ratingChangesService = ratingChangesService,
       _random = seed != null ? Random(seed) : Random() {
    if (kDebugMode) {
      debugPrint('✓ PlayerDevelopmentEngine initialized with dependencies');
    }
  }

  /// Legacy constructor for backward compatibility
  ///
  /// DO NOT USE in new code. Use the named constructor above.
  /// This exists only to maintain compatibility with existing code.
  ///
  /// DEPRECATED: Will be removed in v2.0
  @Deprecated(
    'Use PlayerDevelopmentEngine(dataManager: ...) constructor instead',
  )
  factory PlayerDevelopmentEngine.legacy(DataManager dataManager) {
    return PlayerDevelopmentEngine(
      dataManager: dataManager,
      ratingChangesService: PlayerRatingChangesService(),
    );
  }

  /// Procesa el desarrollo semanal de todos los jugadores
  /// OPTIMIZADO: Solo procesa jugadores de la liga activa del usuario en paralelo
  @override
  Future<void> processWeeklyDevelopment() async {
    // Limpiar badges de la semana anterior antes de calcular los nuevos
    _ratingChangesService.clearAll();

    // CRITICAL FIX P0.5: Process ALL players, not just active league
    // Equipos CPU en otras ligas también necesitan desarrollarse

    try {
      // Get all players in the system (with pagination to avoid memory overload)
      final allPlayers = <db.Player>[];
      int pageSize = 500;
      int offset = 0;

      while (true) {
        final batch = await _dataManager.playerRepository.getAllPlayers(
          limit: pageSize,
          offset: offset,
        );

        if (batch.isEmpty) break;

        allPlayers.addAll(batch);
        offset += pageSize;
      }

      // RET-FIX: los retirados (transferStatus='retired') no deben seguir en el
      // desarrollo semanal (ni crecer ni envejecer). Antes se re-procesaban cada
      // jornada y ensuciaban la población.
      allPlayers.removeWhere((p) => p.transferStatus == 'retired');

      if (allPlayers.isEmpty) {
        if (kDebugMode) {
          debugPrint('⚠️  No players found for development');
        }
        return;
      }

      debugPrint(
        '⚙️  Procesando desarrollo de ${allPlayers.length} jugadores de TODAS las ligas',
      );

      // Procesar todos los jugadores en lotes paralelos (más rápido)
      // Batch size = 20 para no sobrecargar el sistema
      await _processPlayersInBatches(allPlayers, batchSize: 20);

      debugPrint(
        '✅ Desarrollo semanal completado para ${allPlayers.length} jugadores',
      );
    } catch (e, st) {
      debugPrint('❌ Error en processWeeklyDevelopment: $e\n$st');
      rethrow;
    }
  }

  /// Procesa jugadores en lotes paralelos para mejor rendimiento
  ///
  /// CRITICAL FIX P2.3: Error handling in parallel processing
  /// - Previously: If 1 player failed → entire batch failed (eagerError: true by default)
  /// - Now: If 1 player fails → log error but continue with rest (eagerError: false)
  /// - Prevents cascade failures: 1 corrupted player ≠ 500 players unprocessed
  Future<void> _processPlayersInBatches(
    List<db.Player> players, {
    int batchSize = 15,
  }) async {
    for (var i = 0; i < players.length; i += batchSize) {
      final batch = players.skip(i).take(batchSize).toList();

      // Procesar este lote en paralelo CON manejo de errores
      try {
        final results = await Future.wait(
          batch.map((player) => _developPlayerSafe(player)),
          eagerError: false, // P2.3: Continue on error instead of failing fast
        );

        // Count successes and failures
        final successes = results.where((r) => r == true).length;
        final failures = results.where((r) => r == false).length;

        if (failures > 0) {
          debugPrint(
            '⚠️  Batch processed: $successes succeeded, $failures failed',
          );
        }
      } catch (e) {
        debugPrint('❌ Error processing batch: $e');
        // Continue to next batch
      }
    }
  }

  /// Safe wrapper for _developPlayer that catches exceptions
  Future<bool> _developPlayerSafe(db.Player player) async {
    try {
      await _developPlayer(player);
      return true;
    } catch (e) {
      debugPrint('⚠️  Failed to develop ${player.name}: $e');
      return false; // Return false instead of throwing
    }
  }

  /// Desarrolla un jugador individual
  @override
  Future<db.Player> developPlayer(db.Player player) async {
    await _developPlayerInternal(player);
    // Return the updated player record
    return await _dataManager.playerRepository.getPlayer(player.id) ?? player;
  }

  /// Internal method for developing a player
  ///
  /// This is the actual implementation, separated to allow
  /// interface contract while maintaining existing internal logic.
  Future<void> _developPlayerInternal(db.Player player) async {
    await _developPlayer(player);
  }

  /// Desarrolla un jugador individual
  Future<void> _developPlayer(db.Player player) async {
    // IMPORTANTE: Inicializar stats si no existen (jugadores cargados de JSON)
    await _ensurePlayerStatsInitialized(player);

    // Calcular crecimiento semanal
    final growth = await _calculateWeeklyGrowth(player);

    // Aplicar crecimiento
    final updatedStats = _applyGrowth(player, growth);

    // Actualizar edad si es cumpleaños
    final updatedAge = _checkBirthday(player);

    // Guardar rating anterior para comparación
    final oldRating = player.rating;

    // Calcular nuevo rating de forma gradual y realista
    final newRating = _calculateNewRatingGradual(player, updatedStats);

    // Registrar cambio de rating si hay diferencia
    if (oldRating != newRating) {
      _ratingChangesService.recordChange(player.id, oldRating, newRating);
    }

    // Guardar cambios
    await _dataManager.playerRepository.updatePlayer(
      player.id,
      speed: updatedStats['speed']!.toInt(),
      technique: updatedStats['technique']!.toInt(),
      physical: updatedStats['physical']!.toInt(),
      age: updatedAge,
      currentForm: updatedStats['form']!.toDouble(),
      rating: newRating,
    );
  }

  /// Inicializa las stats del jugador si no existen (jugadores de JSON),
  /// y repara ratings/stats corruptos causados por el bug ?? 0 → clamp = 1.
  Future<void> _ensurePlayerStatsInitialized(db.Player player) async {
    bool needsUpdate = false;
    int? speed = player.speed;
    int? technique = player.technique;
    int? physical = player.physical;
    double? currentForm = player.currentForm;
    int? fixedRating;

    // ENG-11-FIX: solo reparar stats corruptas si TODAS están ≤5 (o nulas).
    // Antes, UNA stat baja legítima (portero lento con speed 3, central de
    // bajo ritmo) re-rollaba las TRES a ~75-85 y destruía el perfil del
    // especialista.
    final hasCorruptedStats =
        (player.speed != null && player.speed! <= 5) &&
        (player.technique != null && player.technique! <= 5) &&
        (player.physical != null && player.physical! <= 5);
    final ratingIsCorrupted =
        player.rating <= 5 && (player.potential ?? 0) > 30;

    // Si no hay stats, o si están corruptos, inicializarlos desde el rating real
    if (player.speed == null ||
        player.technique == null ||
        player.physical == null ||
        hasCorruptedStats) {
      // Si el rating también está corrompido, estimarlo desde el potencial
      final baseRating = ratingIsCorrupted
          ? _estimateRatingFromPotential(player)
          : player.rating;

      // Variación aleatoria ±5 para crear diversidad entre jugadores
      speed = (baseRating + _random.nextInt(11) - 5).clamp(1, 99);
      technique = (baseRating + _random.nextInt(11) - 5).clamp(1, 99);
      physical = (baseRating + _random.nextInt(11) - 5).clamp(1, 99);
      needsUpdate = true;
    }

    // Reparar rating corrompido independientemente de las stats
    if (ratingIsCorrupted) {
      fixedRating = _estimateRatingFromPotential(player);
      needsUpdate = true;
    }

    // Asegurar que currentForm tenga un valor válido
    if (player.currentForm <= 0 || player.currentForm > 10) {
      currentForm = 7.0; // Forma neutral
      needsUpdate = true;
    }

    if (needsUpdate) {
      await _dataManager.playerRepository.updatePlayer(
        player.id,
        speed: speed,
        technique: technique,
        physical: physical,
        currentForm: currentForm,
        rating: fixedRating,
      );
    }
  }

  /// Estima el rating actual de un jugador a partir de su potencial y edad.
  /// Se usa para reparar ratings corruptos que fueron reseteados a 1.
  int _estimateRatingFromPotential(db.Player player) {
    final potential = (player.potential ?? 70).clamp(40, 99);
    final age = player.age;
    if (age <= 20) return (potential * 0.80).round().clamp(40, 99);
    if (age <= 24) return (potential * 0.88).round().clamp(50, 99);
    if (age <= 28) return (potential * 0.93).round().clamp(55, 99);
    if (age <= 32) return (potential * 0.90).round().clamp(55, 99);
    return (potential * 0.85).round().clamp(50, 99);
  }

  /// Calcula el crecimiento semanal de un jugador
  Future<Map<String, double>> _calculateWeeklyGrowth(db.Player player) async {
    double speedGrowth = 0;
    double techniqueGrowth = 0;
    double physicalGrowth = 0;
    double formChange = 0;

    // Factores base por edad
    final ageFactor = _getAgeDevelopmentFactor(player.age);

    // Tiempo de juego (jugadores que juegan más crecen más)
    final playingTimeBonus = _calculatePlayingTimeBonus(player);

    // Calidad de instalaciones
    final facilityBonus = await _calculateFacilityBonus(player.teamId);

    // Moral del jugador
    final moraleBonus = _calculateMoraleBonus(player);

    // Potencial máximo (límite de crecimiento)
    final potentialLimit = _calculatePotentialLimit(player);

    // Crecimiento base por posición
    // POS-FIX: normaliza cualquier formato (FIFA/español) para que las tasas
    // específicas de posición apliquen siempre, no solo con datos en español.
    final positionGrowth = _getPositionGrowthRates(
      PositionHelper.normalizeGeneralPosition(player.position),
    );

    // Calcular crecimiento para cada stat
    speedGrowth =
        (positionGrowth['speed']! *
                ageFactor *
                playingTimeBonus *
                facilityBonus *
                moraleBonus)
            .clamp(0, max(0.0, potentialLimit - (player.speed ?? 0)));
    techniqueGrowth =
        (positionGrowth['technique']! *
                ageFactor *
                playingTimeBonus *
                facilityBonus *
                moraleBonus)
            .clamp(0, max(0.0, potentialLimit - (player.technique ?? 0)));
    physicalGrowth =
        (positionGrowth['physical']! *
                ageFactor *
                playingTimeBonus *
                facilityBonus *
                moraleBonus)
            .clamp(0, max(0.0, potentialLimit - (player.physical ?? 0)));

    // Cambios en forma (pequeños y graduales como en FIFA)
    // La forma fluctúa entre 5 y 9 principalmente, con 7 como neutral
    final currentForm = player.currentForm;

    // Tendencia a volver a 7 (forma neutral)
    final tendencyToNeutral = (7.0 - currentForm) * 0.1;

    // Variación aleatoria pequeña (-0.3 a +0.3)
    final randomVariation = (_random.nextDouble() - 0.5) * 0.6;

    // Penalización si está lesionado
    final injuryPenalty = player.isInjured ? -0.5 : 0.0;

    // Cambio total (limitado para evitar saltos bruscos)
    formChange = (tendencyToNeutral + randomVariation + injuryPenalty).clamp(
      -0.5,
      0.5,
    );

    return {
      'speed': speedGrowth,
      'technique': techniqueGrowth,
      'physical': physicalGrowth,
      'form': formChange,
    };
  }

  /// Aplica el crecimiento a las stats del jugador
  Map<String, num> _applyGrowth(db.Player player, Map<String, double> growth) {
    // Usar player.rating como base cuando los stats son nulos (jugadores de seed)
    // Evita el bug donde speed ?? 0 → clamp(1,99) = 1, que luego corrompe el rating
    final baseRating = player.rating;
    return {
      'speed': ((player.speed ?? baseRating) + growth['speed']!).round().clamp(
        1,
        99,
      ),
      'technique': ((player.technique ?? baseRating) + growth['technique']!)
          .round()
          .clamp(1, 99),
      'physical': ((player.physical ?? baseRating) + growth['physical']!)
          .round()
          .clamp(1, 99),
      'form': (player.currentForm + growth['form']!).clamp(1.0, 10.0),
    };
  }

  /// Calcula el cambio de rating de forma GRADUAL como en FIFA
  /// - Los cambios son sutiles: máximo +2/-2 por semana
  /// - Se basa en el rating actual, no en recalcular desde cero
  /// - Factores: edad, forma, tiempo de juego, moral
  int _calculateNewRatingGradual(db.Player player, Map<String, num> stats) {
    final currentRating = player.rating;
    final age = player.age;
    final form = stats['form']!;

    // Factor de edad (determina si crece o decrece)
    // Valores MUY pequeños para progresión gradual en 38 jornadas
    double ageEffect = 0.0;

    if (age < 18) {
      ageEffect = 0.12; // Jóvenes crecen ~4-5 puntos/temporada
    } else if (age <= 21) {
      ageEffect = 0.10; // Pico de crecimiento ~3-4 puntos/temporada
    } else if (age <= 24) {
      ageEffect = 0.06; // Crecimiento normal ~2-3 puntos/temporada
    } else if (age <= 27) {
      ageEffect = 0.03; // Crecimiento lento ~1 punto/temporada
    } else if (age <= 30) {
      ageEffect = 0.0; // Estable, puede subir/bajar levemente
    } else if (age <= 32) {
      ageEffect = -0.04; // Empieza a decaer ~-1 a -2 puntos/temporada
    } else {
      ageEffect = -0.08; // Decaimiento notable ~-2 a -3 puntos/temporada
    }

    // Factor de forma (7 es neutral)
    // Forma buena ayuda al desarrollo, mala lo frena
    final formEffect = (form - 7) * 0.03; // Máximo ±0.09

    // Factor aleatorio muy pequeño para variabilidad
    final randomEffect = (_random.nextDouble() - 0.5) * 0.06; // ±0.03

    // Cambio total (puede ser positivo o negativo)
    final totalChange = ageEffect + formEffect + randomEffect;

    // Limitar el cambio exacto a ±0.5 puntos por semana
    final exactChange = totalChange.clamp(-0.5, 0.5);

    // SISTEMA PROBABILÍSTICO PROFESIONAL (como FIFA):
    // La parte entera se aplica siempre
    final integerPart = exactChange.truncate();

    // La parte decimal determina la PROBABILIDAD de un cambio adicional
    // Ejemplo: 0.15 = 15% de probabilidad de +1 adicional
    final decimalPart = (exactChange - integerPart).abs();

    // Aplicar cambio entero + posible cambio probabilístico
    final probabilisticChange = _random.nextDouble() < decimalPart
        ? (exactChange > 0 ? 1 : -1)
        : 0;

    final ratingChange = integerPart + probabilisticChange;

    // Aplicar cambio gradual (con límite de seguridad ±1 por semana)
    final rawNewRating =
        (currentRating + ratingChange.clamp(-1, 1)).clamp(1, 99);

    // ENG-01-FIX: el rating no debe crecer por encima del techo
    // (potencial/edad) sin forzar declive si ya lo supera.
    final ceiling = _calculatePotentialLimit(player).toInt();
    return _capGrowth(currentRating, rawNewRating, ceiling);
  }

  /// El envejecimiento es DETERMINISTA: +1 año al final de cada temporada
  /// (PlayerLifecycleEngine.processSeasonEnd). Antes se hacía aquí con
  /// probabilidad 1/52 semanal → ~48% de los jugadores NO cumplía años en una
  /// temporada y otros cumplían 2 veces (edades erráticas).
  int _checkBirthday(db.Player player) {
    return player.age;
  }

  /// Factor de desarrollo por edad
  double _getAgeDevelopmentFactor(int age) {
    if (age < 18) return 1.5; // Desarrollo rápido en juveniles
    if (age <= 21) return 1.2; // Pico de desarrollo
    if (age <= 24) return 1.0; // Desarrollo normal
    if (age <= 26) return 0.8; // Desarrollo lento
    if (age <= 30) return 0.3; // Desarrollo mínimo
    return 0.1; // Casi sin desarrollo
  }

  /// Bonus por tiempo de juego
  double _calculatePlayingTimeBonus(db.Player player) {
    // Esto requeriría tracking de minutos jugados
    // Por ahora, bonus aleatorio basado en forma
    final formBonus = player.currentForm / 10.0; // 0.1 a 1.0
    return 0.5 + formBonus * 0.5; // 0.5 a 1.0
  }

  /// Bonus por calidad de instalaciones
  Future<double> _calculateFacilityBonus(String teamId) async {
    // Obtener nivel de instalaciones de entrenamiento
    final facilities = await _dataManager.facilitiesRepository.getFacilities(
      teamId,
    );
    final trainingFacility = facilities
        .where((f) => f.facilityType == 'training')
        .firstOrNull;

    if (trainingFacility == null) return 0.5; // Sin instalaciones

    // Bonus basado en nivel (1-10) y eficiencia
    final levelBonus = trainingFacility.level / 10.0; // 0.1 a 1.0

    // Efficiency es un porcentaje (0-100): >=80=High, >=50=Medium, <50=Low
    final efficiency = trainingFacility.efficiency ?? 50.0;
    final efficiencyBonus = efficiency >= 80
        ? 1.2 // High
        : efficiency >= 50
        ? 1.0 // Medium
        : 0.8; // Low

    return levelBonus * efficiencyBonus;
  }

  /// Bonus por moral del jugador
  /// ENG-04-FIX: lee la moral REAL de la columna `players.morale` (que los
  /// partidos actualizan y applyMoraleDecay normaliza semanalmente). Antes se
  /// leía la tabla `player_morale`, que NADIE escribe → bonus siempre 1.0 y
  /// la moral no influía en el desarrollo.
  double _calculateMoraleBonus(db.Player player) {
    final morale = player.morale;
    if (morale == null) return 1.0;

    // Moral de 0-100 se convierte en multiplicador de 0.7-1.3
    return 0.7 + (morale / 100) * 0.6;
  }

  /// Límite de potencial por edad y calidad
  double _calculatePotentialLimit(db.Player player) {
    // Jóvenes tienen más potencial
    final ageLimit = player.age < 20
        ? 95
        : player.age < 25
        ? 90
        : player.age < 30
        ? 85
        : 80;

    // Ajuste por si es "joven promesa"
    final youthBonus = player.isYoungPlayer ? 5 : 0;

    final ageCap = (ageLimit + youthBonus).toDouble();

    // ENG-01-FIX: el potencial del jugador también debe limitar el
    // crecimiento (antes solo la edad: un juvenil de potential 40 crecía
    // igual que uno de 95, ambos convergían a 99).
    final potential = player.potential;
    if (potential == null) return ageCap;
    return min(ageCap, potential.toDouble());
  }

  /// ENG-01/02-FIX: techo de crecimiento (potencial/edad) sin forzar declive.
  /// Solo evita subir por encima del techo; si el valor actual ya lo supera
  /// (jugador sobreexigido) se mantiene; el declive natural sigue permitido.
  int _capGrowth(int current, int next, int ceiling) {
    if (next <= ceiling) return next; // por debajo del techo: cambio normal
    if (current >= ceiling) return current; // ya por encima: no bajar
    return ceiling; // alcanzar el techo
  }

  /// Tasas de crecimiento por posición
  /// Valores MUY reducidos para progresión gradual en 38 jornadas
  /// En una temporada completa, las stats principales subirán ~2-4 puntos
  Map<String, double> _getPositionGrowthRates(String position) {
    switch (position) {
      case 'delantero':
        return {
          'speed': 0.12, // Alta prioridad para delanteros
          'technique': 0.15, // Muy alta prioridad
          'physical': 0.08, // Baja prioridad
        };
      case 'medio':
        return {
          'speed': 0.10,
          'technique': 0.15, // Muy alta prioridad
          'physical': 0.12,
        };
      case 'defensa':
        return {
          'speed': 0.08,
          'technique': 0.10,
          'physical': 0.15, // Muy alta prioridad
        };
      case 'portero':
        return {'speed': 0.06, 'technique': 0.12, 'physical': 0.13};
      default:
        return {'speed': 0.10, 'technique': 0.10, 'physical': 0.10};
    }
  }

  // ── Training Week ─────────────────────────────────────────────────────────

  /// Applies a focused training week to all players of [teamId].
  /// [focus]: 'attack' | 'defense' | 'physical' | 'technique' | 'rest'
  /// Returns: { totalGained, playersImproved, details: List<Map> }
  Future<Map<String, dynamic>> processTrainingWeek(
    String teamId,
    String focus,
  ) async {
    final players = await _dataManager.playerRepository.getPlayersByTeam(
      teamId,
    );

    int totalGained = 0;
    int playersImproved = 0;
    final List<Map<String, dynamic>> details = [];

    for (final player in players) {
      if (player.isInjured) {
        details.add({
          'name': player.name,
          'speedDelta': 0,
          'techDelta': 0,
          'physDelta': 0,
          'formDelta': 0.0,
          'ratingBefore': player.rating,
          'ratingAfter': player.rating,
          'injured': true,
        });
        continue;
      }

      final ageFactor = _getAgeDevelopmentFactor(player.age);

      int speedDelta = 0;
      int techDelta = 0;
      int physDelta = 0;
      double formDelta = 0;

      switch (focus) {
        case 'attack':
          techDelta = (_random.nextDouble() < 0.4 * ageFactor) ? 1 : 0;
          speedDelta = (_random.nextDouble() < 0.3 * ageFactor) ? 1 : 0;
          formDelta = 0.3;
          break;
        case 'defense':
          physDelta = (_random.nextDouble() < 0.4 * ageFactor) ? 1 : 0;
          techDelta = (_random.nextDouble() < 0.2 * ageFactor) ? 1 : 0;
          formDelta = 0.2;
          break;
        case 'physical':
          physDelta = (_random.nextDouble() < 0.5 * ageFactor) ? 1 : 0;
          speedDelta = (_random.nextDouble() < 0.3 * ageFactor) ? 1 : 0;
          formDelta = 0.1;
          break;
        case 'technique':
          techDelta = (_random.nextDouble() < 0.5 * ageFactor) ? 1 : 0;
          formDelta = 0.3;
          break;
        case 'rest':
          formDelta = 1.5; // Solo recupera forma
          break;
        case 'balanced':
          // B8-FIX: el foco por defecto ahora sí tiene efecto (antes era un
          // no-op total porque no existía este caso en el switch).
          techDelta = (_random.nextDouble() < 0.25 * ageFactor) ? 1 : 0;
          speedDelta = (_random.nextDouble() < 0.2 * ageFactor) ? 1 : 0;
          physDelta = (_random.nextDouble() < 0.25 * ageFactor) ? 1 : 0;
          formDelta = 0.2;
          break;
      }

      final ratingBefore = player.rating;
      // Usar player.rating como base para stats nulos (evita bug ?? 0 → rating=1)
      final baseRating = player.rating;
      // ENG-02-FIX: techo de crecimiento (potencial/edad) para que el
      // entrenamiento no infle ratings/stats hasta 99 sin importar el
      // potencial del jugador (sin forzar declive si ya lo supera).
      final ceiling = _calculatePotentialLimit(player).toInt();
      final newSpeed = _capGrowth(
        player.speed ?? baseRating,
        ((player.speed ?? baseRating) + speedDelta).clamp(1, 99),
        ceiling,
      );
      final newTech = _capGrowth(
        player.technique ?? baseRating,
        ((player.technique ?? baseRating) + techDelta).clamp(1, 99),
        ceiling,
      );
      final newPhys = _capGrowth(
        player.physical ?? baseRating,
        ((player.physical ?? baseRating) + physDelta).clamp(1, 99),
        ceiling,
      );
      final newForm = (player.currentForm + formDelta).clamp(1.0, 10.0);

      // Calcular nuevo rating de forma GRADUAL desde el rating actual (no desde stats)
      // Esto evita que stats bajas corrompan el rating general del jugador.
      // El entrenamiento sube el rating en +1 sólo si hubo mejora real en stats.
      final statsImproved = speedDelta + techDelta + physDelta;
      final rawNewRating = (baseRating + (statsImproved > 0 ? 1 : 0)).clamp(
        1,
        99,
      );
      // ENG-02-FIX: +1 de rating SOLO si la mejora real de stats no lo
      // empuja por encima del techo (potencial/edad).
      final newRating = _capGrowth(baseRating, rawNewRating, ceiling);

      await _dataManager.playerRepository.updatePlayer(
        player.id,
        speed: newSpeed,
        technique: newTech,
        physical: newPhys,
        currentForm: newForm,
        rating: newRating,
      );

      final gained = speedDelta + techDelta + physDelta;
      if (gained > 0) {
        totalGained += gained;
        playersImproved++;
      }

      details.add({
        'name': player.name,
        'speedDelta': speedDelta,
        'techDelta': techDelta,
        'physDelta': physDelta,
        'formDelta': formDelta,
        'ratingBefore': ratingBefore,
        'ratingAfter': newRating,
        'injured': false,
        'speed': newSpeed,
        'technique': newTech,
        'physical': newPhys,
      });
    }

    return {
      'totalGained': totalGained,
      'playersImproved': playersImproved,
      'details': details,
    };
  }

  /// Procesa el envejecimiento y declive físico (+30 años)
  Future<void> processAgingDecline() async {
    final allPlayers = await _dataManager.playerRepository.getAllPlayers(
      limit: 10000, // H1-FIX: no truncar al top-100 por rating
    );

    for (final player
        in allPlayers.where((p) => p.age >= 30 && p.transferStatus != 'retired')) {
      final decline = _calculateAgeDecline(player);

      // Usar player.rating como base para stats nulos (evita bug ?? 0 → rating=1)
      final baseSpeed = player.speed ?? player.rating;
      final baseTech = player.technique ?? player.rating;
      final basePhys = player.physical ?? player.rating;

      // Declive probabilístico y GRADUAL. Antes se restaba -1 OVR fijo por
      // semana a TODOS los ≥30 (totalDecline siempre ≥0.1 desde los 30 →
      // -38 OVR por temporada → un veterano de 80 acababa en ~42 en un año).
      // Ahora la fracción del declive físico es la PROBABILIDAD de perder 1
      // punto esa semana (≈1-5 puntos por temporada según la edad).
      final speedDecline = _random.nextDouble() < decline['speed']! / 5 ? 1 : 0;
      final techDecline =
          _random.nextDouble() < decline['technique']! / 5 ? 1 : 0;
      final physDecline =
          _random.nextDouble() < decline['physical']! / 5 ? 1 : 0;

      final newSpeed = (baseSpeed - speedDecline).round().clamp(1, 99);
      final newTech = (baseTech - techDecline).round().clamp(1, 99);
      final newPhys = (basePhys - physDecline).round().clamp(1, 99);

      // Declive del rating con el mismo patrón probabilístico y gradual.
      final declineSteps = _calculateAgeDecline(player);
      final totalDecline =
          (declineSteps['speed']! +
              declineSteps['technique']! +
              declineSteps['physical']!) /
          3;
      final ratingDecline = _random.nextDouble() < totalDecline / 5 ? -1 : 0;
      final newRating = (player.rating + ratingDecline).clamp(1, 99);

      await _dataManager.playerRepository.updatePlayer(
        player.id,
        speed: newSpeed,
        technique: newTech,
        physical: newPhys,
        rating: newRating,
      );
    }
  }

  /// Calcula el declive por edad
  Map<String, double> _calculateAgeDecline(db.Player player) {
    final age = player.age;
    double declineRate = 0;

    if (age >= 35) {
      declineRate = 0.3; // Declive fuerte
    } else if (age >= 33) {
      declineRate = 0.2; // Declive moderado
    } else if (age >= 30) {
      declineRate = 0.1; // Declive leve
    }

    return {
      'speed': declineRate * 2, // Velocidad declina más
      'technique': declineRate * 0.5, // Técnica declina menos
      'physical': declineRate * 1.5, // Físico declina mucho
    };
  }

  /// Actualiza lesiones y recuperaciones
  /// OPTIMIZADO: Solo procesa jugadores de la liga activa
  Future<void> processInjuriesAndRecovery() async {
    // Obtener solo jugadores de la liga activa del usuario
    final gameState = await _dataManager.gameStateRepository.getGameState();
    if (gameState == null) return;

    List<db.Player> allPlayers = [];

    final userLeagueId = gameState.leagueId;
    final userTeamId = gameState.teamId;

    if (userLeagueId == null || userLeagueId.isEmpty) {
      // Solo jugadores del equipo del usuario
      if (userTeamId != null && userTeamId.isNotEmpty) {
        allPlayers = await _dataManager.playerRepository.getPlayersByTeam(
          userTeamId,
        );
      }
    } else {
      // Jugadores de todos los equipos de la liga activa
      final leagueTeams = await _dataManager.teamRepository.getTeamsByLeague(
        userLeagueId,
      );
      for (final team in leagueTeams) {
        final teamPlayers = await _dataManager.playerRepository
            .getPlayersByTeam(team.id);
        allPlayers.addAll(teamPlayers);
      }
    }

    final injuredPlayers = allPlayers.where((p) => p.isInjured).toList();

    for (final player in injuredPlayers) {
      // FIX-AUDIT-C3: recuperación por cuenta atrás determinista en vez de un
      // 20% aleatorio semanal. Antes injuryWeeksRemaining nunca se asignaba ni
      // se decrementaba: una lesión duraba lo que el RNG quisiera (podía ser 1
      // semana o 15). Ahora cada jornada resta 1 semana; a 0 el jugador
      // recupera. Las filas legacy sin semanas se tratan como 1 semana.
      final raw = player.injuryWeeksRemaining;
      final remaining = (raw == null || raw <= 0 ? 1 : raw) - 1;

      if (remaining <= 0) {
        await _dataManager.playerRepository.updatePlayer(
          player.id,
          isInjured: false,
          injuryWeeksRemaining: 0,
          currentForm: (player.currentForm - 1).clamp(1, 10).toDouble(),
        );

        // Crear noticia de recuperación
        await _createInjuryNews(player, 'recovery');
      } else {
        await _dataManager.playerRepository.updatePlayer(
          player.id,
          injuryWeeksRemaining: remaining,
        );
      }
    }

    // Nuevas lesiones (baja probabilidad)
    for (final player in allPlayers.where((p) => !p.isInjured)) {
      if (_random.nextDouble() < 0.02) {
        // 2% de probabilidad semanal
        await _dataManager.playerRepository.updatePlayer(
          player.id,
          isInjured: true,
          // FIX-AUDIT-C3: baja de 1-3 semanas coherente con el countdown.
          injuryWeeksRemaining: 1 + _random.nextInt(3),
          currentForm: (player.currentForm - 2).clamp(1, 10).toDouble(),
        );

        await _createInjuryNews(player, 'injury');
      }
    }
  }

  /// Crea noticia de lesión/recuperación
  Future<void> _createInjuryNews(db.Player player, String type) async {
    // ENG-20-FIX: ternario redundante (ambas ramas 'medical').
    final newsType = 'medical';
    final title = type == 'injury'
        ? 'Lesión para ${player.name}'
        : '${player.name} se recupera de lesión';

    final body = type == 'injury'
        ? '${player.name} estará fuera de las canchas por unas semanas debido a una lesión.'
        : '${player.name} ha vuelto a los entrenamientos después de su recuperación.';

    // FIX-AUDIT-RELOJ: la noticia se publica con la FECHA DEL JUEGO.
    String gameDate;
    try {
      final gs = await _dataManager.gameStateRepository.getGameState();
      gameDate = GameClock.isoDate(
        currentSeason: gs?.currentSeason,
        currentGameweek: gs?.currentGameweek ?? 1,
      );
    } catch (e) {
      // FIX-LOG: la noticia saldría con fecha real y NO con la del juego.
      AppLogger.warning(
        'development: sin GameState, noticia con fecha real en vez de '
        'fecha de juego: $e',
      );
      gameDate = DateTime.now().toIso8601String().substring(0, 10);
    }

    await _dataManager.newsRepository.createNews(
      newsType: newsType,
      category: type == 'injury' ? 'negative' : 'positive',
      title: title,
      body: body,
      publishDate: gameDate,
    );
  }
}
