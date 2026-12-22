import 'dart:math';
import '../../data/repositories/youth_prospects_repository.dart';
import '../../data/repositories/player_repository.dart';
import '../../data/repositories/facilities_repository.dart';
import '../../data/repositories/game_state_repository.dart';
import '../../data/local/database.dart' as db;
import '../logging/app_logger.dart';
import '../utils/market_values.dart';
import '../utils/position_helper.dart';

/// Gestiona la cantera: generación, desarrollo y promoción de prospectos
class YouthAcademyManager {
  final YouthProspectsRepository _prospectsRepo;
  final PlayerRepository _playerRepo;
  final FacilitiesRepository _facilitiesRepo;
  final GameStateRepository _gameStateRepo;
  final Random _random = Random();

  YouthAcademyManager({
    required YouthProspectsRepository prospectsRepo,
    required PlayerRepository playerRepo,
    required FacilitiesRepository facilitiesRepo,
    required GameStateRepository gameStateRepo,
  }) : _prospectsRepo = prospectsRepo,
       _playerRepo = playerRepo,
       _facilitiesRepo = facilitiesRepo,
       _gameStateRepo = gameStateRepo;

  /// Obtiene el nivel de infraestructura de cantera (1-5)
  Future<int> _getAcademyLevel(String teamId) async {
    final facilities = await _facilitiesRepo.getFacilities(teamId);
    final academy = facilities.firstWhere(
      (f) => f.facilityType == 'youth_academy',
      orElse: () => db.Facility(
        id: '',
        userId: '',
        facilityType: 'youth_academy',
        name: 'Cantera',
        level: 1,
        status: 'active',
        isSynced: false,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
    return academy.level;
  }

  /// Realiza un scouting y genera 1-3 nuevos prospectos
  /// La calidad depende del nivel de la cantera
  ///
  /// BALANCEO: Ahora tiene costo progresivo según nivel:
  /// - Nivel 1-3: $1M
  /// - Nivel 4-5: $2M
  ///
  /// Retorna: {prospectIds: [...], cost: 1 o 2}
  Future<Map<String, dynamic>> scoutNewTalents(
    String teamId,
    int currentFunds,
  ) async {
    final academyLevel = await _getAcademyLevel(teamId);
    final prospects = await _prospectsRepo.getAllYouthProspects();

    // Límite de 30 prospectos
    if (prospects.length >= 30) {
      throw Exception('Cantera llena (máximo 30 prospectos)');
    }

    // ── COSTO DE SCOUTING (BALANCEO) ──
    final scoutingCosts = {
      1: 1000000, // $1M
      2: 1000000, // $1M
      3: 1000000, // $1M
      4: 2000000, // $2M
      5: 2000000, // $2M
    };
    final scoutingCost = scoutingCosts[academyLevel] ?? 1000000;

    // Verificar fondos suficientes
    if (currentFunds < scoutingCost ~/ 1000000) {
      throw Exception(
        'Fondos insuficientes para scouting. Se necesitan €${(scoutingCost / 1000000).toStringAsFixed(1)}M',
      );
    }

    // Cantidad de prospectos según nivel: 1-3
    final count = 1 + _random.nextInt(min(3, academyLevel));
    final created = <String>[];

    for (int i = 0; i < count && prospects.length + i < 30; i++) {
      final prospectId = await _generateProspect(teamId, academyLevel);
      created.add(prospectId);
    }

    return {
      'prospectIds': created,
      'cost': scoutingCost ~/ 1000000, // En millones
    };
  }

  /// Genera un prospecto aleatorio
  /// Nivel de cantera influye en:
  /// - Potential rating (55-85)
  /// - Development speed
  /// - Scout rating precision
  Future<String> _generateProspect(String teamId, int academyLevel) async {
    // Nombre y nacionalidad según nivel de cantera
    final origin = _getPlayerOrigin(academyLevel);
    final name = origin['name']!;
    final nationality = origin['nationality']!;

    // ── SISTEMA DE POSICIONES MEJORADO (como FIFA) ──
    final primaryPositions = [
      'GK', // Portero
      'CB', // Central
      'LB', // Lateral izquierdo
      'RB', // Lateral derecho
      'CDM', // Mediocentro defensivo
      'CM', // Centrocampista
      'CAM', // Mediapunta
      'LM', // Medio izquierdo
      'RM', // Medio derecho
      'LW', // Extremo izquierdo
      'RW', // Extremo derecho
      'ST', // Delantero centro
    ];

    final primaryPosition =
        primaryPositions[_random.nextInt(primaryPositions.length)];

    // Posición secundaria basada en la primaria (como FIFA)
    final secondaryPosition = _getLogicalSecondaryPosition(primaryPosition);

    // Posición objetivo (para desarrollo a largo plazo) - 30% de cambiar
    final targetPosition = _random.nextDouble() < 0.3
        ? _getTargetPosition(primaryPosition)
        : null;

    // ── CARACTERÍSTICAS FÍSICAS ──
    // Altura realista según posición
    final height = _generateRealisticHeight(primaryPosition);

    // Pie preferido (distribución realista)
    final preferredFoot = _generatePreferredFoot();

    // ── RASGOS DE PERSONALIDAD (como FIFA) ──
    final personalities = [
      'Ambicioso', // Se esfuerza por mejorar
      'Profesional', // Disciplinado y trabajador
      'Determinado', // Fuerte mentalidad
      'Temperamental', // Difícil de manejar
      'Equilibrado', // Sin rasgos extremos
      'Líder', // Influencia en vestuario
      'Reservado', // Tímido pero efectivo
    ];
    final personality = personalities[_random.nextInt(personalities.length)];

    // ── WORK RATE (Ritmo de trabajo - como FIFA) ──
    final workRates = [
      'High/High',
      'High/Med',
      'Med/High',
      'Med/Med',
      'Med/Low',
    ];
    final workRate = workRates[_random.nextInt(workRates.length)];

    // Edad: 16-19 años
    final age = 16 + _random.nextInt(4);

    // ── POTENCIAL MEJORADO (basado en nivel de cantera) ──
    // Nivel 1: 55-68 (canteranos normales)
    // Nivel 2: 60-73 (con algo de calidad)
    // Nivel 3: 65-78 (buenos prospectos)
    // Nivel 4: 70-83 (muy buenos prospectos)
    // Nivel 5: 75-88 (prospectos de élite, futuros cracks)
    final potentialBase = 55 + (academyLevel * 5);
    final potentialRange = 13; // Más realista
    final potential = potentialBase + _random.nextInt(potentialRange);

    // Current rating: 60-75 del potencial (más realista)
    final currentPercentage = 0.60 + (_random.nextDouble() * 0.15);
    final currentRating = (potential * currentPercentage).round().clamp(40, 65);

    // Scout rating: precisión aumenta con nivel de cantera
    final scoutAccuracy = academyLevel * 3; // 3-15 puntos de error
    final scoutError = _random.nextInt(scoutAccuracy * 2 + 1) - scoutAccuracy;
    final scoutRating = (potential + scoutError).clamp(40, 99);

    // Development speed: mayor en canteras mejores + bonos por personalidad
    var developmentSpeed = 3 + academyLevel + _random.nextInt(3);
    if (personality == 'Ambicioso') developmentSpeed += 1;
    if (personality == 'Profesional') developmentSpeed += 1;
    if (personality == 'Temperamental') developmentSpeed -= 1;

    // Mapear posición para display
    final positionDisplay = _getPositionDisplay(primaryPosition);

    // Crear jugador base con la posición específica
    final playerId = await _playerRepo.createPlayerFast(
      teamId: teamId,
      name: name,
      // POS-FIX: la fila de jugador usa la posición general en español; el
      // código FIFA se conserva solo para display del prospecto.
      position: PositionHelper.normalizeGeneralPosition(primaryPosition),
      positionDetail: positionDisplay,
      nationality: nationality,
      age: age,
      rating: currentRating,
      potential: potential,
      marketValue: 0,
      salary: 0, // Los canteranos no cobran hasta promoción
    );

    // Crear prospecto con TODAS las nuevas características
    final prospectId = await _prospectsRepo.createYouthProspect(
      playerId: playerId,
      potentialRating: potential,
      currentRating: currentRating,
      scoutRating: scoutRating,
      recruitmentSource: 'scouting',
      developmentSpeed: developmentSpeed,
      yearsInAcademy: 0,
      promotionReadyPct: 0,
      secondaryPosition: secondaryPosition,
      targetPosition: targetPosition,
      preferredFoot: preferredFoot,
      height: height,
      personality: personality,
      workRate: workRate,
    );

    return prospectId;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // MÉTODOS AUXILIARES PARA GENERACIÓN DE CARACTERÍSTICAS (como FIFA)
  // ══════════════════════════════════════════════════════════════════════════

  /// Devuelve nombre y nacionalidad según el nivel de cantera
  /// Nivel 1: Solo España
  /// Nivel 2: España + Portugal, Francia
  /// Nivel 3: Europa Occidental
  /// Nivel 4: Europa + América Latina
  /// Nivel 5: Global (África, Asia)
  Map<String, String> _getPlayerOrigin(int academyLevel) {
    const pools = <String, Map<String, List<String>>>{
      'España': {
        'first': [
          'Lucas',
          'Diego',
          'Mateo',
          'Santiago',
          'Nicolás',
          'Sebastián',
          'Alejandro',
          'Daniel',
          'Gabriel',
          'Martín',
          'Pablo',
          'Carlos',
          'Javier',
          'Fernando',
          'Adrián',
        ],
        'last': [
          'García',
          'Rodríguez',
          'Martínez',
          'González',
          'López',
          'Hernández',
          'Pérez',
          'Sánchez',
          'Ramírez',
          'Torres',
          'Flores',
          'Gómez',
          'Díaz',
          'Moreno',
          'Ruiz',
        ],
      },
      'Portugal': {
        'first': [
          'João',
          'Diogo',
          'Rui',
          'Gonçalo',
          'Tiago',
          'Bruno',
          'Pedro',
          'Sérgio',
          'André',
          'Nuno',
        ],
        'last': [
          'Pereira',
          'Fernandes',
          'Santos',
          'Costa',
          'Silva',
          'Carvalho',
          'Rodrigues',
          'Sousa',
          'Lopes',
          'Andrade',
        ],
      },
      'Francia': {
        'first': [
          'Hugo',
          'Baptiste',
          'Thomas',
          'Antoine',
          'Kylian',
          'Théo',
          'Adrien',
          'Ousmane',
          'Lucas',
          'Ferland',
        ],
        'last': [
          'Martin',
          'Dupont',
          'Giroud',
          'Griezmann',
          'Pavard',
          'Hernandez',
          'Rabiot',
          'Camavinga',
          'Tchouaméni',
          'Coman',
        ],
      },
      'Italia': {
        'first': [
          'Lorenzo',
          'Matteo',
          'Federico',
          'Nicolò',
          'Alessandro',
          'Davide',
          'Marco',
          'Andrea',
          'Giacomo',
          'Luca',
        ],
        'last': [
          'Rossi',
          'Ferrari',
          'Ricci',
          'Bruno',
          'Barella',
          'Tonali',
          'Verratti',
          'Donnarumma',
          'Bastoni',
          'Pellegrini',
        ],
      },
      'Alemania': {
        'first': [
          'Jonas',
          'Finn',
          'Leon',
          'Lukas',
          'Maximilian',
          'Felix',
          'Jan',
          'Franz',
          'Florian',
          'Kai',
        ],
        'last': [
          'Müller',
          'Schneider',
          'Fischer',
          'Weber',
          'Havertz',
          'Wirtz',
          'Gnabry',
          'Kimmich',
          'Rüdiger',
          'Brandt',
        ],
      },
      'Países Bajos': {
        'first': [
          'Daan',
          'Sven',
          'Lars',
          'Jasper',
          'Ruben',
          'Thijs',
          'Xavi',
          'Noa',
          'Frenkie',
          'Cody',
        ],
        'last': [
          'van Dijk',
          'de Bruijn',
          'Bakker',
          'Depay',
          'Gakpo',
          'Frimpong',
          'Timber',
          'de Jong',
          'Simons',
          'Gravenberch',
        ],
      },
      'Brasil': {
        'first': [
          'Gabriel',
          'Lucas',
          'Rodrigo',
          'Felipe',
          'Rafael',
          'Matheus',
          'Bruno',
          'Endrick',
          'Vinícius',
          'Rodrygo',
        ],
        'last': [
          'Silva',
          'Santos',
          'Oliveira',
          'Souza',
          'Lima',
          'Pereira',
          'Junior',
          'Costa',
          'Araújo',
          'Ferreira',
        ],
      },
      'Argentina': {
        'first': [
          'Franco',
          'Lionel',
          'Ezequiel',
          'Nicolás',
          'Ángel',
          'Lautaro',
          'Julián',
          'Dante',
          'Eduardo',
          'Rodrigo',
        ],
        'last': [
          'Romero',
          'Fernández',
          'González',
          'Rodríguez',
          'Martínez',
          'López',
          'Almada',
          'Medina',
          'Álvarez',
          'Mac Allister',
        ],
      },
      'Colombia': {
        'first': [
          'James',
          'Johan',
          'Juan',
          'Luis',
          'Edwin',
          'Carlos',
          'Duván',
          'Jhon',
          'Richard',
          'Lerma',
        ],
        'last': [
          'Rodríguez',
          'García',
          'Martínez',
          'Sánchez',
          'González',
          'Zapata',
          'Córdoba',
          'Borré',
          'Cuadrado',
          'Díaz',
        ],
      },
      'Uruguay': {
        'first': [
          'Federico',
          'Diego',
          'Luis',
          'Martín',
          'Nahitan',
          'Rodrigo',
          'Edinson',
          'Sebastián',
          'Matías',
          'Darwin',
        ],
        'last': [
          'Suárez',
          'Cavani',
          'Bentancur',
          'Valverde',
          'Nández',
          'Godín',
          'Núñez',
          'Coates',
          'Vecino',
          'Torres',
        ],
      },
      'Nigeria': {
        'first': [
          'Victor',
          'Kelechi',
          'Wilfred',
          'Alex',
          'Emmanuel',
          'Frank',
          'Destiny',
          'Samuel',
          'Taiwo',
          'Calvin',
        ],
        'last': [
          'Osimhen',
          'Iheanacho',
          'Ndidi',
          'Lookman',
          'Ighalo',
          'Okoye',
          'Udogie',
          'Chukwueze',
          'Awoniyi',
          'Bassey',
        ],
      },
      'Senegal': {
        'first': [
          'Sadio',
          'Idrissa',
          'Ismaïla',
          'Moussa',
          'Cheikh',
          'Mbaye',
          'Pape',
          'Nampalys',
          'Habib',
          'Lamine',
        ],
        'last': [
          'Mané',
          'Gueye',
          'Sarr',
          'Kouyaté',
          'Diallo',
          'Mendy',
          'Jackson',
          'Diedhiou',
          'Diatta',
          'Yamal',
        ],
      },
      'Japón': {
        'first': [
          'Takefusa',
          'Daichi',
          'Junya',
          'Ayase',
          'Takumi',
          'Hiroki',
          'Kaoru',
          'Shoya',
          'Ritsu',
          'Wataru',
        ],
        'last': [
          'Kubo',
          'Kamada',
          'Ito',
          'Ueda',
          'Minamino',
          'Endo',
          'Mitoma',
          'Doan',
          'Sakai',
          'Nagatomo',
        ],
      },
      'Corea del Sur': {
        'first': [
          'Heung-Min',
          'In-Beom',
          'Ui-Jo',
          'Chang-Hoon',
          'Junho',
          'Seungwoo',
          'Hyeon-gyu',
          'Min-Jae',
        ],
        'last': ['Son', 'Hwang', 'Oh', 'Kwon', 'Na', 'Jung', 'Lee', 'Kim'],
      },
    };

    // Pools de nacionalidades por nivel con pesos
    final levelNationalities = <int, List<Map<String, Object>>>{
      1: [
        {'n': 'España', 'w': 100},
      ],
      2: [
        {'n': 'España', 'w': 60},
        {'n': 'Portugal', 'w': 20},
        {'n': 'Francia', 'w': 20},
      ],
      3: [
        {'n': 'España', 'w': 25},
        {'n': 'Portugal', 'w': 15},
        {'n': 'Francia', 'w': 15},
        {'n': 'Alemania', 'w': 15},
        {'n': 'Italia', 'w': 15},
        {'n': 'Países Bajos', 'w': 15},
      ],
      4: [
        {'n': 'España', 'w': 12},
        {'n': 'Portugal', 'w': 10},
        {'n': 'Francia', 'w': 8},
        {'n': 'Brasil', 'w': 22},
        {'n': 'Argentina', 'w': 20},
        {'n': 'Colombia', 'w': 12},
        {'n': 'Uruguay', 'w': 10},
        {'n': 'Alemania', 'w': 6},
      ],
      5: [
        {'n': 'España', 'w': 8},
        {'n': 'Portugal', 'w': 6},
        {'n': 'Francia', 'w': 6},
        {'n': 'Brasil', 'w': 15},
        {'n': 'Argentina', 'w': 12},
        {'n': 'Colombia', 'w': 7},
        {'n': 'Uruguay', 'w': 5},
        {'n': 'Nigeria', 'w': 10},
        {'n': 'Senegal', 'w': 8},
        {'n': 'Japón', 'w': 9},
        {'n': 'Corea del Sur', 'w': 9},
        {'n': 'Alemania', 'w': 5},
      ],
    };

    final pool = levelNationalities[academyLevel] ?? levelNationalities[1]!;
    final totalWeight = pool.fold<int>(0, (s, e) => s + (e['w'] as int));
    final roll = _random.nextInt(totalWeight);
    int cumulative = 0;
    String nationality = 'España';
    for (final entry in pool) {
      cumulative += entry['w'] as int;
      if (roll < cumulative) {
        nationality = entry['n'] as String;
        break;
      }
    }

    final nameData = pools[nationality]!;
    final firstName =
        nameData['first']![_random.nextInt(nameData['first']!.length)];
    final lastName =
        nameData['last']![_random.nextInt(nameData['last']!.length)];
    return {'name': '$firstName $lastName', 'nationality': nationality};
  }

  /// Obtiene una posición secundaria lógica basada en la principal
  String _getLogicalSecondaryPosition(String primaryPosition) {
    final secondaryOptions = {
      'GK': null, // Los porteros no tienen posición alternativa
      'CB': 'CDM', // Centrales pueden jugar de pivote
      'LB': 'LWB', // Laterales como carrileros
      'RB': 'RWB',
      'CDM': 'CM', // Pivotes como centrocampistas
      'CM': 'CAM', // Centros como mediapuntas
      'CAM': 'ST', // Mediapuntas como delanteros
      'LM': 'LW', // Medios como extremos
      'RM': 'RW',
      'LW': 'ST', // Extremos como delanteros
      'RW': 'ST',
      'ST': 'CF', // Delanteros en variantes
    };

    final secondary = secondaryOptions[primaryPosition];
    return secondary ?? primaryPosition;
  }

  /// Obtiene una posición objetivo para desarrollo a largo plazo
  String? _getTargetPosition(String currentPosition) {
    // Solo algunas posiciones tienen transiciones lógicas
    final possibleTargets = {
      'LB': ['LWB', 'LM'], // Laterales → carrileros/medios
      'RB': ['RWB', 'RM'],
      'CDM': ['CB', 'CM'], // Pivotes → centrales/centros
      'CM': ['CDM', 'CAM'], // Centros → arriba/abajo
      'LM': ['LW', 'LB'], // Medios → extremos/laterales
      'RM': ['RW', 'RB'],
      'LW': ['ST', 'LM'], // Extremos → delanteros
      'RW': ['ST', 'RM'],
      'CAM': ['CM', 'ST'], // Mediapuntas → centro/delantero
    };

    final targets = possibleTargets[currentPosition];
    if (targets == null) return null;

    return targets[_random.nextInt(targets.length)];
  }

  /// Genera altura realista según la posición (en cm)
  int _generateRealisticHeight(String position) {
    // Distribuciones realistas por posición
    switch (position) {
      case 'GK':
        return 185 + _random.nextInt(11); // 185-195 cm
      case 'CB':
      case 'CDM':
        return 180 + _random.nextInt(11); // 180-190 cm
      case 'ST':
      case 'CF':
        return 175 + _random.nextInt(16); // 175-190 cm
      case 'CAM':
      case 'CM':
        return 170 + _random.nextInt(16); // 170-185 cm
      case 'LW':
      case 'RW':
      case 'LM':
      case 'RM':
        return 168 + _random.nextInt(15); // 168-182 cm
      case 'LB':
      case 'RB':
      case 'LWB':
      case 'RWB':
        return 172 + _random.nextInt(13); // 172-184 cm
      default:
        return 175 + _random.nextInt(15); // 175-189 cm (default)
    }
  }

  /// Genera pie preferido con distribución realista
  String _generatePreferredFoot() {
    final roll = _random.nextDouble();
    if (roll < 0.70) return 'Derecho'; // 70% diestros
    if (roll < 0.90) return 'Izquierdo'; // 20% zurdos
    return 'Ambos'; // 10% ambidiestros
  }

  /// Obtiene el nombre completo de la posición para display
  String _getPositionDisplay(String positionCode) {
    const positionNames = {
      'GK': 'Portero',
      'CB': 'Defensa Central',
      'LB': 'Lateral Izquierdo',
      'RB': 'Lateral Derecho',
      'LWB': 'Carrilero Izquierdo',
      'RWB': 'Carrilero Derecho',
      'CDM': 'Mediocentro Defensivo',
      'CM': 'Centrocampista',
      'CAM': 'Mediapunta',
      'LM': 'Centrocampista Izquierdo',
      'RM': 'Centrocampista Derecho',
      'LW': 'Extremo Izquierdo',
      'RW': 'Extremo Derecho',
      'ST': 'Delantero Centro',
      'CF': 'Delantero',
    };

    return positionNames[positionCode] ?? positionCode;
  }

  /// Desarrolla todos los prospectos (llamado cada jornada por TimeManager)
  /// El desarrollo depende de:
  /// - Development speed del prospecto
  /// - Nivel de la cantera
  /// - Años en la academia
  ///
  /// [currentGameweek]: FIX-CANTERA-AÑOS — el desarrollo SÍ corre cada
  /// jornada, pero [yearsInAcademy] solo incrementa al cierre de temporada
  /// (jornada múltiplo de 38). Antes sumaba +1 POR JORNADA y la UI mostraba
  /// "38 años en academia" tras una temporada.
  Future<void> developProspects(String teamId, {int? currentGameweek}) async {
    final prospects = await _prospectsRepo.getAllYouthProspects();
    final academyLevel = await _getAcademyLevel(teamId);
    final isSeasonEnd = currentGameweek != null && currentGameweek > 0 &&
        currentGameweek % 38 == 0;

    for (final prospect in prospects) {
      await _developProspect(prospect, academyLevel, isSeasonEnd: isSeasonEnd);
    }
  }

  Future<void> _developProspect(
    db.YouthProspect prospect,
    int academyLevel, {
    bool isSeasonEnd = false,
  }) async {
    // Incremento base según development speed
    final baseGrowth = (prospect.developmentSpeed ?? 5) / 10.0;

    // Bonus por nivel de cantera (5-25%)
    final academyBonus = academyLevel * 0.05;

    // Penalty si está cerca del potencial
    // OBJ-FIX: guard contra potentialRating <= 0 (datos corruptos) → NaN.
    final potentialRating = prospect.potentialRating > 0
        ? prospect.potentialRating
        : 1;
    final progressPct = prospect.currentRating / potentialRating;
    final potentialPenalty = progressPct > 0.8 ? 0.5 : 1.0;

    // Crecimiento final
    final growth = (baseGrowth * (1 + academyBonus) * potentialPenalty);
    // GROWTH-ROUND-FIX: redondeo ESTOCÁSTICO. Antes `growth.round()` descartaba
    // el decimal en CADA tick: con developmentSpeed 3-12 el growth típico era
    // 0.3-0.6 en canteras nivel 1-2 → redondeaba a 0 jornada tras jornada y
    // esos canteranos quedaban CONGELADOS para siempre (lotería al crearlos).
    // El estocástico convierte la parte fraccionaria en probabilidad: +0.4
    // sube un 40% de las veces → el crecimiento ESPERADO es idéntico al
    // fraccional, sin migración de esquema.
    final int growthInt;
    final whole = growth.floor();
    final fraction = growth - whole;
    if (_random.nextDouble() < fraction) {
      growthInt = whole + 1;
    } else {
      growthInt = whole;
    }
    final newRating = min(
      prospect.potentialRating,
      prospect.currentRating + growthInt,
    );

    // Calcular % listo para promoción (80% = listo)
    final readyPct = ((newRating / potentialRating) * 100).round();

    // Actualizar prospecto
    await _prospectsRepo.updateYouthProspect(
      prospect.id,
      currentRating: newRating,
      promotionReadyPct: readyPct,
      // FIX-CANTERA-AÑOS: solo +1 al cerrar temporada (ver developProspects).
      yearsInAcademy:
          isSeasonEnd ? prospect.yearsInAcademy + 1 : prospect.yearsInAcademy,
    );

    // Actualizar rating del jugador también
    final player = await _playerRepo.getPlayer(prospect.playerId);
    if (player != null) {
      await _playerRepo.updatePlayer(
        prospect.playerId,
        rating: newRating,
        age: player.age, // Se mantiene, el aging es anual
      );
    }
  }

  /// Promociona un prospecto al primer equipo
  /// - Lo quita de YouthProspects
  /// - Le asigna salario base
  /// - Le da valor de mercado
  Future<void> promoteToFirstTeam(String prospectId) async {
    final prospect = await _prospectsRepo.getYouthProspect(prospectId);
    if (prospect == null) {
      throw Exception('Prospecto no encontrado');
    }

    final player = await _playerRepo.getPlayer(prospect.playerId);
    if (player == null) {
      throw Exception('Jugador del prospecto no encontrado');
    }

    // FIN-01-FIX: la columna players.salary es €/SEMANA (seed 40k-500k, p.ej.
    // De Bruyne 400k). El cálculo original `(rating/100)*2.000.000` daba
    // 1-1,6M €/semana (comentario decía "0.5-2M ANUALES" pero nunca se dividía
    // por 52): un canterano de 17 años cobraba 3-4x más que la mayor estrella
    // → masa salarial explotaba. Se convierte a semanal (÷52) y se acota al
    // rango realista del juego.
    final salary = ((prospect.currentRating / 100) * 2000000 / 52)
        .round()
        .clamp(5000, 80000)
        .toInt();

    // VAL-FIX: valorar con la tabla canónica del mercado (rating actual ×
    // edad × hueco de potencial), igual que el resto de jugadores. La fórmula
    // vieja `potential * 500K * (1 + ageFactor)` daba ~€76M para un canterano
    // de 17 años con potencial 85 (≈10x su valor real de mercado).
    final marketValue = MarketValues.estimate(
      rating: prospect.currentRating,
      age: player.age,
      potential: prospect.potentialRating,
    );

    await _playerRepo.updatePlayer(
      prospect.playerId,
      salary: salary,
      marketValue: marketValue,
      transferStatus: null, // Disponible para venta
      // SIGNING-OBJ-FIX: yearsAtClub = 1 al promocionar. El objetivo
      // "fichajes estrella" cuenta `rating >= 85 && yearsAtClub == 0`: sin
      // esto, un canterano promovido con rating alto se contaba como
      // FICHAJE. Con 1 queda excluido (y la leyenda de club sigue midiendo
      // >= 5 años sin verse afectada).
      yearsAtClub: 1,
    );

    // OBJ-FIX: registrar la promoción para que los objetivos "Promover N
    // canteranos" midan el evento real y no cualquier joven de la plantilla.
    try {
      final gs = await _gameStateRepo.getGameState();
      final season = gs?.currentSeason;
      if (season != null && season.isNotEmpty) {
        await _playerRepo.recordYouthPromotion(
          season: season,
          playerId: prospect.playerId,
          playerName: player.name,
        );
      }
    } catch (e) {
      // Non-critical: el objetivo puede quedar desfasado, pero la promoción
      // nunca debe fallar por el tracking.
      AppLogger.warning(
        'youth_academy: tracking de promoción de ${prospect.playerId} '
        'falló (promoción continúa): $e',
      );
    }

    // Eliminar de cantera
    await _prospectsRepo.deleteYouthProspect(prospectId);
  }

  /// Vende un prospecto a otro club
  /// Genera ingresos según potential, edad y desarrollo
  ///
  /// BALANCEO (DOC-SYNC): penalizaciones anti-exploit. Los importes reales
  /// dependen del scoutBonus (hasta 1.65 con ojeador top), así que los
  /// techos aproximados con ojeador de nivel alto son:
  /// - Menor de 18 sin desarrollo (0-20%): ~€450K máx (pérdida vs €1M scouting)
  /// - 18 años sin desarrollo: ~€330K máx
  /// - 19+ años sin desarrollo: ~€470K máx
  /// - En desarrollo (20-60%): -50% a -10% valor (empezar a recuperar)
  /// - Desarrollado (60-80%): valor creciente
  /// - Listo para equipo (80-100%): Valor completo
  Future<int> sellProspect(String prospectId, {int? fixedPrice}) async {
    final prospect = await _prospectsRepo.getYouthProspect(prospectId);
    if (prospect == null) {
      throw Exception('Prospecto no encontrado');
    }

    final player = await _playerRepo.getPlayer(prospect.playerId);
    if (player == null) {
      throw Exception('Jugador del prospecto no encontrado');
    }

    // Si se proporciona precio fijo (negociado con un club), usarlo directamente
    if (fixedPrice != null) {
      await _playerRepo.deletePlayer(prospect.playerId);
      await _prospectsRepo.deleteYouthProspect(prospectId);
      return fixedPrice;
    }

    // Valor base reducido (era 100K, ahora 80K por punto de potential)
    final baseValue = prospect.potentialRating * 80000;
    final scoutBonus = (prospect.scoutRating ?? 60) / 60.0;
    var transferFee = (baseValue * scoutBonus).round();

    // ── PENALIZACIÓN POR EDAD Y DESARROLLO (BALANCEO) ──
    final age = player.age;
    final developmentPct = prospect.promotionReadyPct;

    double penaltyMultiplier = 1.0;

    if (developmentPct < 20) {
      // Sin desarrollo - pérdida garantizada vs costo de scouting
      if (age < 18) {
        penaltyMultiplier = 0.04; // -96% → máx ~$200K
      } else if (age == 18) {
        penaltyMultiplier = 0.07; // -93% → máx ~$350K
      } else {
        penaltyMultiplier = 0.10; // -90% → máx ~$500K
      }
    } else if (developmentPct < 60) {
      // En desarrollo - penalización moderada
      penaltyMultiplier = 0.50 + (developmentPct - 20) / 100;
      // 20% → 0.50, 40% → 0.70, 60% → 0.90
    } else if (developmentPct < 80) {
      // Bien desarrollado - penalización leve
      penaltyMultiplier = 0.75 + (developmentPct - 60) / 80;
      // 60% → 0.75, 70% → 0.88, 80% → 1.00
    }
    // 80%+ → Valor completo (multiplier = 1.0)

    // Aplicar penalización
    transferFee = (transferFee * penaltyMultiplier).round();

    // ── PENALIZACIÓN POR "FÁBRICA DE PROSPECTOS" (BALANCEO) ──
    // Aquí se podría implementar un sistema de contador de ventas
    // por temporada, pero requeriría tracking adicional
    // Por ahora, la penalización por desarrollo ya balancea mucho

    // Eliminar jugador y prospecto
    await _playerRepo.deletePlayer(prospect.playerId);
    await _prospectsRepo.deleteYouthProspect(prospectId);

    return transferFee;
  }

  /// Despide un prospecto sin compensación
  Future<void> releaseProspect(String prospectId) async {
    final prospect = await _prospectsRepo.getYouthProspect(prospectId);
    if (prospect == null) return;

    await _playerRepo.deletePlayer(prospect.playerId);
    await _prospectsRepo.deleteYouthProspect(prospectId);
  }
}
