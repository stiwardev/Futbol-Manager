import 'package:flutter_test/flutter_test.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Mock de gestión de plantilla con lógica real de validación
// ─────────────────────────────────────────────────────────────────────────────

class SquadPlayer {
  final String id;
  final String name;
  final String position; // GK, DF, MF, FW
  final int rating;
  int salary; // €k/week
  bool isInjured;
  bool isSuspended;
  bool isYouth;
  bool isCapitan;
  int contractWeeksRemaining;

  SquadPlayer({
    required this.id,
    required this.name,
    required this.position,
    required this.rating,
    required this.salary,
    this.isInjured = false,
    this.isSuspended = false,
    this.isYouth = false,
    this.isCapitan = false,
    this.contractWeeksRemaining = 52,
  });
}

class MockSquadEngine {
  static const int minSquadSize = 16;
  static const int maxSquadSize = 25;
  static const int startingXI = 11;

  final List<SquadPlayer> _players = [];
  String? _captainId;

  List<SquadPlayer> get allPlayers => List.unmodifiable(_players);
  List<SquadPlayer> get availablePlayers =>
      _players.where((p) => !p.isInjured && !p.isSuspended).toList();
  List<SquadPlayer> get injuredPlayers =>
      _players.where((p) => p.isInjured).toList();
  List<SquadPlayer> get suspendedPlayers =>
      _players.where((p) => p.isSuspended).toList();
  int get squadSize => _players.length;
  bool get isSquadValid =>
      squadSize >= minSquadSize && squadSize <= maxSquadSize;
  bool get hasEnoughGoalkeepers =>
      _players.where((p) => p.position == 'GK').isNotEmpty;

  void addPlayer(SquadPlayer player) {
    if (squadSize >= maxSquadSize) {
      throw Exception(
        'Plantilla llena: máximo $maxSquadSize jugadores permitidos',
      );
    }
    if (_players.any((p) => p.id == player.id)) {
      throw Exception('Jugador ${player.id} ya está en la plantilla');
    }
    _players.add(player);
  }

  void removePlayer(String playerId) {
    final idx = _players.indexWhere((p) => p.id == playerId);
    if (idx == -1) throw Exception('Jugador no encontrado: $playerId');
    if (squadSize <= minSquadSize) {
      throw Exception(
        'No se puede reducir la plantilla por debajo del mínimo ($minSquadSize)',
      );
    }
    if (_captainId == playerId) _captainId = null;
    _players.removeAt(idx);
  }

  void injurePlayer(String playerId, {int weeksOut = 4}) {
    final idx = _players.indexWhere((p) => p.id == playerId);
    if (idx == -1) throw Exception('Jugador no encontrado: $playerId');
    _players[idx].isInjured = true;
  }

  void recoverPlayer(String playerId) {
    final idx = _players.indexWhere((p) => p.id == playerId);
    if (idx == -1) throw Exception('Jugador no encontrado: $playerId');
    _players[idx].isInjured = false;
  }

  void suspendPlayer(String playerId, {int matchesSuspended = 1}) {
    final idx = _players.indexWhere((p) => p.id == playerId);
    if (idx == -1) throw Exception('Jugador no encontrado: $playerId');
    _players[idx].isSuspended = true;
  }

  void clearSuspension(String playerId) {
    final idx = _players.indexWhere((p) => p.id == playerId);
    if (idx == -1) throw Exception('Jugador no encontrado: $playerId');
    _players[idx].isSuspended = false;
  }

  bool setCapitan(String playerId) {
    if (!_players.any((p) => p.id == playerId)) return false;
    _captainId = playerId;
    for (final p in _players) {
      p.isCapitan = false;
    }
    final idx = _players.indexWhere((p) => p.id == playerId);
    _players[idx].isCapitan = true;
    return true;
  }

  SquadPlayer? getCapitan() {
    if (_captainId == null) return null;
    return _players.firstWhere((p) => p.id == _captainId!);
  }

  // Seleccionar el XI inicial óptimo (mejor rating)
  List<SquadPlayer> selectStartingXI() {
    final available = availablePlayers;
    if (available.length < startingXI) {
      throw Exception(
        'No hay suficientes jugadores disponibles (${available.length}/$startingXI)',
      );
    }
    available.sort((a, b) => b.rating.compareTo(a.rating));
    return available.take(startingXI).toList();
  }

  // Validación de formación
  bool isFormationValid(String formation) {
    final parts = formation.split('-');
    if (parts.length < 2 || parts.length > 4) return false;
    final nums = parts.map(int.tryParse).toList();
    if (nums.any((n) => n == null || n <= 0)) return false;
    // +1 portero siempre
    return nums.fold(0, (sum, n) => sum + n!) == 10;
  }

  // Total de salarios semanales
  int get totalWeeklySalaryK => _players.fold(0, (sum, p) => sum + p.salary);

  // Jugadores con contrato expirando (< 26 semanas = 6 meses)
  List<SquadPlayer> get playersWithExpiringContracts =>
      _players.where((p) => p.contractWeeksRemaining < 26).toList();
}

// ─────────────────────────────────────────────────────────────────────────────

List<SquadPlayer> _buildDefaultSquad() {
  final positions = [
    ...List.generate(2, (i) => 'GK'),
    ...List.generate(6, (i) => 'DF'),
    ...List.generate(6, (i) => 'MF'),
    ...List.generate(4, (i) => 'FW'),
  ];
  return positions
      .asMap()
      .entries
      .map(
        (e) => SquadPlayer(
          id: 'player_${e.key}',
          name: 'Jugador ${e.key}',
          position: e.value,
          rating: 70 + (e.key % 15),
          salary: 40 + (e.key * 2),
        ),
      )
      .toList();
}

void main() {
  late MockSquadEngine engine;

  setUp(() {
    engine = MockSquadEngine();
    for (final p in _buildDefaultSquad()) {
      engine.addPlayer(p);
    }
  });

  group('SquadEngine - Tamaño y Validación de Plantilla', () {
    test('CRÍTICO: Plantilla de 18 jugadores es válida', () {
      expect(engine.squadSize, equals(18));
      expect(engine.isSquadValid, isTrue);
      print('✅ Plantilla válida con ${engine.squadSize} jugadores');
    });

    test('CRÍTICO: No se puede añadir más de 25 jugadores', () {
      // Añadir hasta llegar a 25
      var counter = 100;
      while (engine.squadSize < 25) {
        engine.addPlayer(
          SquadPlayer(
            id: 'extra_${counter++}',
            name: 'Extra',
            position: 'MF',
            rating: 60,
            salary: 20,
          ),
        );
      }
      expect(engine.squadSize, equals(25));
      expect(
        () => engine.addPlayer(
          SquadPlayer(
            id: 'overflow',
            name: 'Too Much',
            position: 'FW',
            rating: 75,
            salary: 30,
          ),
        ),
        throwsException,
      );
      print('✅ Excepción al superar 25 jugadores en la plantilla');
    });

    test('VALIDACIÓN: No se puede reducir por debajo del mínimo (16)', () {
      // Reducir hasta exactamente el mínimo (16 jugadores)
      while (engine.squadSize > MockSquadEngine.minSquadSize) {
        try {
          engine.removePlayer(engine.allPlayers.last.id);
        } catch (_) {
          break;
        }
      }
      // Con exactamente 16 jugadores (== mínimo), intentar eliminar uno más debe lanzar excepción
      expect(
        () => engine.removePlayer(engine.allPlayers.last.id),
        throwsException,
        reason: 'No debe bajar de 16 jugadores',
      );
      print(
        '✅ Excepción al reducir plantilla por debajo de ${MockSquadEngine.minSquadSize}',
      );
    });

    test('No se puede añadir el mismo jugador dos veces', () {
      expect(() => engine.addPlayer(engine.allPlayers.first), throwsException);
      print('✅ Excepción al añadir jugador duplicado');
    });

    test('La plantilla tiene al menos 1 portero', () {
      expect(engine.hasEnoughGoalkeepers, isTrue);
      print(
        '✅ Plantilla tiene ${engine.allPlayers.where((p) => p.position == "GK").length} porteros',
      );
    });
  });

  group('SquadEngine - Lesiones y Sanciones', () {
    test('CRÍTICO: Jugador lesionado no aparece en disponibles', () {
      final player = engine.allPlayers.first;
      engine.injurePlayer(player.id);
      expect(engine.availablePlayers.any((p) => p.id == player.id), isFalse);
      expect(engine.injuredPlayers.any((p) => p.id == player.id), isTrue);
      print('✅ Jugador lesionado excluido de disponibles');
    });

    test('Recuperar a un jugador lo devuelve a disponibles', () {
      final player = engine.allPlayers.first;
      engine.injurePlayer(player.id);
      engine.recoverPlayer(player.id);
      expect(engine.availablePlayers.any((p) => p.id == player.id), isTrue);
      print('✅ Jugador recuperado disponible');
    });

    test('Jugador sancionado no aparece en disponibles', () {
      final player = engine.allPlayers.last;
      engine.suspendPlayer(player.id);
      expect(engine.availablePlayers.any((p) => p.id == player.id), isFalse);
      expect(engine.suspendedPlayers.any((p) => p.id == player.id), isTrue);
      print('✅ Jugador sancionado excluido de disponibles');
    });

    test('Levantar sanción devuelve el jugador', () {
      final player = engine.allPlayers.last;
      engine.suspendPlayer(player.id);
      engine.clearSuspension(player.id);
      expect(engine.availablePlayers.any((p) => p.id == player.id), isTrue);
      print('✅ Sanción levantada, jugador disponible');
    });
  });

  group('SquadEngine - Capitán', () {
    test('CRÍTICO: Asignar capitán funciona correctamente', () {
      final player = engine.allPlayers[2];
      final result = engine.setCapitan(player.id);
      expect(result, isTrue);
      expect(engine.getCapitan()?.id, equals(player.id));
      print('✅ Capitán asignado: ${player.name}');
    });

    test('Solo un jugador puede ser capitán a la vez', () {
      engine.setCapitan(engine.allPlayers[0].id);
      engine.setCapitan(engine.allPlayers[1].id);
      final capitanes = engine.allPlayers.where((p) => p.isCapitan).toList();
      expect(capitanes.length, equals(1));
      print('✅ Solo 1 capitán: ${capitanes.first.name}');
    });

    test('Al eliminar al capitán, getCapitan() retorna null', () {
      // Necesitamos más de minSquadSize para poder quitar uno
      if (engine.squadSize > MockSquadEngine.minSquadSize) {
        final last = engine.allPlayers.last;
        engine.setCapitan(last.id);
        engine.removePlayer(last.id);
        expect(engine.getCapitan(), isNull);
        print('✅ Capitán null después de eliminarlo');
      } else {
        print('⚠️ Saltado: plantilla en mínimo');
      }
    });

    test('setCapitan retorna false para ID inexistente', () {
      expect(engine.setCapitan('id_inexistente'), isFalse);
      print('✅ setCapitan retorna false para ID no existente');
    });
  });

  group('SquadEngine - Selección de XI Inicial', () {
    test('CRÍTICO: selectStartingXI devuelve exactamente 11 jugadores', () {
      final xi = engine.selectStartingXI();
      expect(xi.length, equals(11));
      print('✅ XI inicial seleccionado: ${xi.length} jugadores');
    });

    test('El XI inicial contiene los 11 jugadores de mayor rating', () {
      final xi = engine.selectStartingXI();
      final xiRatings = xi.map((p) => p.rating).toList();
      final allRatings = engine.availablePlayers.map((p) => p.rating).toList()
        ..sort((a, b) => b.compareTo(a));
      final top11Ratings = allRatings.take(11).toList();
      xiRatings.sort((a, b) => b.compareTo(a));
      expect(xiRatings, equals(top11Ratings));
      print('✅ XI por rating: $xiRatings');
    });

    test('Con < 11 jugadores disponibles, lanza excepción', () {
      // Lesionar todos excepto 7
      int toInjure = engine.availablePlayers.length - 7;
      for (int i = 0; i < toInjure; i++) {
        engine.injurePlayer(engine.availablePlayers.first.id);
      }
      expect(() => engine.selectStartingXI(), throwsException);
      print('✅ Excepción con menos de 11 disponibles');
    });
  });

  group('SquadEngine - Validación de Formaciones', () {
    test('Formaciones válidas son aceptadas', () {
      expect(engine.isFormationValid('4-3-3'), isTrue);
      expect(engine.isFormationValid('4-4-2'), isTrue);
      expect(engine.isFormationValid('4-5-1'), isTrue);
      expect(engine.isFormationValid('3-5-2'), isTrue);
      expect(engine.isFormationValid('5-3-2'), isTrue);
      expect(engine.isFormationValid('4-2-3-1'), isTrue);
      expect(engine.isFormationValid('3-4-2-1'), isTrue);
      print('✅ Todas las formaciones válidas reconocidas correctamente');
    });

    test('Formaciones inválidas son rechazadas', () {
      expect(engine.isFormationValid('5-5-5'), isFalse); // suma 15, no 10
      expect(engine.isFormationValid('1-1'), isFalse); // suma 2
      expect(engine.isFormationValid('0-5-5'), isFalse); // contiene 0
      expect(engine.isFormationValid('abc'), isFalse); // no numérico
      print('✅ Formaciones inválidas correctamente rechazadas');
    });
  });

  group('SquadEngine - Finanzas de Plantilla', () {
    test('Total salarial es la suma de todos los contratos', () {
      final expected = engine.allPlayers.fold(0, (sum, p) => sum + p.salary);
      expect(engine.totalWeeklySalaryK, equals(expected));
      print('✅ Total salarial: ${engine.totalWeeklySalaryK}k/semana');
    });

    test('Jugadores con contrato a punto de expirar identificados', () {
      // Modificar contrato de 2 jugadores a < 26 semanas
      engine.allPlayers[0].contractWeeksRemaining = 10;
      engine.allPlayers[1].contractWeeksRemaining = 20;
      final expiring = engine.playersWithExpiringContracts;
      expect(expiring.length, equals(2));
      print(
        '✅ Jugadores con contrato expirando: ${expiring.map((p) => '${p.name}:${p.contractWeeksRemaining}sem').toList()}',
      );
    });
  });
}
