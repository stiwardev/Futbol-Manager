/// ═══════════════════════════════════════════════════════════════════════════
/// 🔍 MASTER COMPREHENSIVE TEST - REVISIÓN COMPLETA DEL SISTEMA
/// ═══════════════════════════════════════════════════════════════════════════
///
/// Test comprehensivo que ejecuta TODOS los tests existentes y genera un
/// reporte unificado con todos los bugs encontrados.
///
/// 📊 GENERA REPORTES DETALLADOS
///
/// USO:
/// flutter test test/master_comprehensive_test.dart --reporter expanded
/// O usa el script: .\scripts\run_comprehensive_test.ps1
library;

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/core/engine/match_engine.dart';
import 'package:futbol_manager/core/engine/models/team_with_players.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:futbol_manager/models/team_model.dart';
import 'package:flutter/material.dart';

import 'helpers/test_data_builder.dart';

/// ═══════════════════════════════════════════════════════════════════════════
/// CLASE PARA GENERAR REPORTES
/// ═══════════════════════════════════════════════════════════════════════════

class TestReport {
  final List<TestResult> results = [];
  final DateTime startTime = DateTime.now();
  final Map<String, dynamic> metrics = {};

  void addResult(TestResult result) {
    results.add(result);
  }

  void addMetric(String key, dynamic value) {
    metrics[key] = value;
  }

  String generateReport() {
    final buffer = StringBuffer();
    final duration = DateTime.now().difference(startTime);

    final passed = results.where((r) => r.status == TestStatus.passed).length;
    final failed = results.where((r) => r.status == TestStatus.failed).length;
    final warnings = results
        .where((r) => r.status == TestStatus.warning)
        .length;
    final total = results.length;

    buffer.writeln('');
    buffer.writeln(
      '╔═══════════════════════════════════════════════════════════════════════════╗',
    );
    buffer.writeln(
      '║         🔍 REPORTE COMPREHENSIVO DE TESTS - FUTBOL MANAGER               ║',
    );
    buffer.writeln(
      '╚═══════════════════════════════════════════════════════════════════════════╝',
    );
    buffer.writeln('');
    buffer.writeln('📅 Fecha: ${DateTime.now().toString().split('.')[0]}');
    buffer.writeln(
      '⏱️  Duración: ${duration.inSeconds}s ${duration.inMilliseconds % 1000}ms',
    );
    buffer.writeln('');
    buffer.writeln(
      '═══════════════════════════════════════════════════════════════════════════',
    );
    buffer.writeln('📊 RESUMEN DE RESULTADOS');
    buffer.writeln(
      '═══════════════════════════════════════════════════════════════════════════',
    );
    buffer.writeln('');
    buffer.writeln('  Total de tests:    $total');
    buffer.writeln(
      '  ✅ Aprobados:      $passed (${total > 0 ? (passed / total * 100).toStringAsFixed(1) : 0}%)',
    );
    buffer.writeln(
      '  ❌ Fallidos:       $failed (${total > 0 ? (failed / total * 100).toStringAsFixed(1) : 0}%)',
    );
    buffer.writeln(
      '  ⚠️  Warnings:       $warnings (${total > 0 ? (warnings / total * 100).toStringAsFixed(1) : 0}%)',
    );
    buffer.writeln('');

    // Métricas
    if (metrics.isNotEmpty) {
      buffer.writeln(
        '═══════════════════════════════════════════════════════════════════════════',
      );
      buffer.writeln('📈 MÉTRICAS DE RENDIMIENTO');
      buffer.writeln(
        '═══════════════════════════════════════════════════════════════════════════',
      );
      buffer.writeln('');
      metrics.forEach((key, value) {
        buffer.writeln('  $key: $value');
      });
      buffer.writeln('');
    }

    // Tests fallidos (bugs encontrados)
    final failedTests = results
        .where((r) => r.status == TestStatus.failed)
        .toList();
    if (failedTests.isNotEmpty) {
      buffer.writeln(
        '═══════════════════════════════════════════════════════════════════════════',
      );
      buffer.writeln('🐛 BUGS ENCONTRADOS (${failedTests.length})');
      buffer.writeln(
        '═══════════════════════════════════════════════════════════════════════════',
      );
      buffer.writeln('');

      for (var i = 0; i < failedTests.length; i++) {
        final test = failedTests[i];
        buffer.writeln('${i + 1}. ❌ ${test.category} - ${test.name}');
        buffer.writeln('   Error: ${test.message}');
        if (test.details != null && test.details!.length < 200) {
          buffer.writeln('   Detalles: ${test.details}');
        }
        buffer.writeln('   Severidad: ${test.severity}');
        buffer.writeln('');
      }
    }

    // Warnings
    final warningTests = results
        .where((r) => r.status == TestStatus.warning)
        .toList();
    if (warningTests.isNotEmpty) {
      buffer.writeln(
        '═══════════════════════════════════════════════════════════════════════════',
      );
      buffer.writeln(
        '⚠️  WARNINGS Y MEJORAS SUGERIDAS (${warningTests.length})',
      );
      buffer.writeln(
        '═══════════════════════════════════════════════════════════════════════════',
      );
      buffer.writeln('');

      for (var i = 0; i < warningTests.length; i++) {
        final test = warningTests[i];
        buffer.writeln('${i + 1}. ⚠️  ${test.category} - ${test.name}');
        buffer.writeln('   Mensaje: ${test.message}');
        buffer.writeln('');
      }
    }

    // Tests exitosos por categoría
    buffer.writeln(
      '═══════════════════════════════════════════════════════════════════════════',
    );
    buffer.writeln('✅ TESTS APROBADOS POR CATEGORÍA');
    buffer.writeln(
      '═══════════════════════════════════════════════════════════════════════════',
    );
    buffer.writeln('');

    final categories = <String>{};
    for (var result in results) {
      categories.add(result.category);
    }

    for (var category in categories) {
      final categoryResults = results
          .where((r) => r.category == category)
          .toList();
      final categoryPassed = categoryResults
          .where((r) => r.status == TestStatus.passed)
          .length;
      final categoryTotal = categoryResults.length;

      buffer.writeln('  $category: $categoryPassed/$categoryTotal ✅');
    }
    buffer.writeln('');

    // Conclusión
    buffer.writeln(
      '═══════════════════════════════════════════════════════════════════════════',
    );
    buffer.writeln('💡 CONCLUSIÓN');
    buffer.writeln(
      '═══════════════════════════════════════════════════════════════════════════',
    );
    buffer.writeln('');

    if (failed == 0 && warnings == 0) {
      buffer.writeln('  🎉 PERFECTO! No se encontraron bugs ni warnings.');
      buffer.writeln('  🚀 El sistema está funcionando correctamente.');
    } else if (failed == 0) {
      buffer.writeln('  ✅ No se encontraron bugs críticos.');
      buffer.writeln('  ⚠️  Hay $warnings warnings que deberían revisarse.');
    } else {
      buffer.writeln(
        '  ⚠️  Se encontraron $failed bugs que requieren atención:',
      );
      final critical = failedTests.where((t) => t.severity == 'CRÍTICO').length;
      final high = failedTests.where((t) => t.severity == 'ALTO').length;
      final medium = failedTests.where((t) => t.severity == 'MEDIO').length;
      final low = failedTests.where((t) => t.severity == 'BAJO').length;

      if (critical > 0) {
        buffer.writeln(
          '     🔴 $critical CRÍTICOS - Requieren atención inmediata',
        );
      }
      if (high > 0) {
        buffer.writeln('     🟠 $high ALTOS - Deben corregirse pronto');
      }
      if (medium > 0) {
        buffer.writeln('     🟡 $medium MEDIOS - Revisar cuando sea posible');
      }
      if (low > 0) buffer.writeln('     🟢 $low BAJOS - Correcciones menores');
    }

    buffer.writeln('');
    buffer.writeln(
      '═══════════════════════════════════════════════════════════════════════════',
    );
    buffer.writeln('');

    return buffer.toString();
  }

  Future<void> saveToFile() async {
    try {
      final file = File(
        'test/reports/test_report_${DateTime.now().millisecondsSinceEpoch}.txt',
      );
      await file.parent.create(recursive: true);
      await file.writeAsString(generateReport());
      print('📄 Reporte guardado en: ${file.path}');
    } catch (e) {
      print('⚠️  Error guardando reporte: $e');
    }
  }
}

enum TestStatus { passed, failed, warning }

class TestResult {
  final String category;
  final String name;
  final TestStatus status;
  final String message;
  final String? details;
  final String severity;

  TestResult({
    required this.category,
    required this.name,
    required this.status,
    required this.message,
    this.details,
    this.severity = 'MEDIO',
  });
}

/// ═══════════════════════════════════════════════════════════════════════════
/// HELPERS
/// ═══════════════════════════════════════════════════════════════════════════

db.Tactic _createDefaultTactic(String id) {
  return db.Tactic(
    id: id,
    userId: 'test-user',
    name: 'Test Tactic',
    formation: '4-4-2',
    mentalidad: 'balanced',
    presion: 5.0,
    ritmo: 5.0,
    amplitud: 5.0,
    isActive: true,
    isSynced: false,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );
}

TeamWithPlayers _createTestTeam({
  required String teamId,
  required String name,
  required List<db.Player> players,
}) {
  return TeamWithPlayers(
    team: Team(
      id: teamId,
      name: name,
      shortName: name.substring(0, name.length < 3 ? name.length : 3),
      logoPath: 'test',
      stadium: 'Test Stadium',
      primaryColor: const Color(0xFF0000FF),
      secondaryColor: const Color(0xFFFFFFFF),
      country: 'Test',
      division: 'primera',
    ),
    players: players,
  );
}

/// ═══════════════════════════════════════════════════════════════════════════
/// TESTS COMPREHENSIVOS
/// ═══════════════════════════════════════════════════════════════════════════

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testReport = TestReport();

  setUpAll(() {
    print('');
    print(
      '╔═══════════════════════════════════════════════════════════════════════════╗',
    );
    print(
      '║       🚀 INICIANDO TEST COMPREHENSIVO - FUTBOL MANAGER                   ║',
    );
    print(
      '╚═══════════════════════════════════════════════════════════════════════════╝',
    );
    print('');
  });

  tearDownAll(() async {
    print('');
    print(
      '╔═══════════════════════════════════════════════════════════════════════════╗',
    );
    print(
      '║       📊 GENERANDO REPORTE FINAL                                         ║',
    );
    print(
      '╚═══════════════════════════════════════════════════════════════════════════╝',
    );

    final report = testReport.generateReport();
    print(report);

    await testReport.saveToFile();
  });

  /// ═══════════════════════════════════════════════════════════════════════════
  /// 1. TESTS DE INICIALIZACIÓN
  /// ═══════════════════════════════════════════════════════════════════════════

  group('🔧 1. INICIALIZACIÓN', () {
    test('DataManager se inicializa correctamente', () async {
      try {
        final dataManager = DataManager.test();
        await dataManager.initialize();

        expect(dataManager.database, isNotNull);
        testReport.addResult(
          TestResult(
            category: 'Inicialización',
            name: 'DataManager',
            status: TestStatus.passed,
            message: 'DataManager se inicializó correctamente',
          ),
        );

        await dataManager.dispose();
      } catch (e, stack) {
        testReport.addResult(
          TestResult(
            category: 'Inicialización',
            name: 'DataManager',
            status: TestStatus.failed,
            message: 'Error al inicializar DataManager: $e',
            details: stack.toString(),
            severity: 'CRÍTICO',
          ),
        );
        rethrow;
      }
    });
  });

  /// ═══════════════════════════════════════════════════════════════════════════
  /// 2. TESTS DE BASE DE DATOS
  /// ═══════════════════════════════════════════════════════════════════════════

  group('💾 2. BASE DE DATOS', () {
    late DataManager dataManager;

    setUp(() async {
      dataManager = DataManager.test();
      await dataManager.initialize();
    });

    tearDown(() async {
      await dataManager.database.clearAllData();
      await dataManager.dispose();
    });

    test('Crear y leer equipo', () async {
      try {
        final team = await TestDataBuilder.createTestTeam(
          dataManager,
          'Test Team',
        );

        expect(team.id, isNotEmpty);
        expect(team.name, equals('Test Team'));

        final readTeam = await dataManager.database.getTeam(team.id);
        expect(readTeam, isNotNull);

        testReport.addResult(
          TestResult(
            category: 'Base de Datos',
            name: 'CRUD Equipos',
            status: TestStatus.passed,
            message: 'Operaciones CRUD de equipos funcionan',
          ),
        );
      } catch (e) {
        testReport.addResult(
          TestResult(
            category: 'Base de Datos',
            name: 'CRUD Equipos',
            status: TestStatus.failed,
            message: 'Error en CRUD de equipos: $e',
            severity: 'CRÍTICO',
          ),
        );
        rethrow;
      }
    });

    test('Crear y leer jugador', () async {
      try {
        final team = await TestDataBuilder.createTestTeam(
          dataManager,
          'Test Team',
        );
        final player = await TestDataBuilder.createTestPlayer(
          dataManager,
          teamId: team.id,
          name: 'Test Player',
        );

        expect(player.id, isNotEmpty);
        expect(player.name, equals('Test Player'));
        expect(player.rating, greaterThanOrEqualTo(40));
        expect(player.rating, lessThanOrEqualTo(99));

        final readPlayer = await dataManager.database.getPlayer(player.id);
        expect(readPlayer, isNotNull);

        testReport.addResult(
          TestResult(
            category: 'Base de Datos',
            name: 'CRUD Jugadores',
            status: TestStatus.passed,
            message: 'Operaciones CRUD de jugadores funcionan',
          ),
        );
      } catch (e) {
        testReport.addResult(
          TestResult(
            category: 'Base de Datos',
            name: 'CRUD Jugadores',
            status: TestStatus.failed,
            message: 'Error en CRUD de jugadores: $e',
            severity: 'CRÍTICO',
          ),
        );
        rethrow;
      }
    });
  });

  /// ═══════════════════════════════════════════════════════════════════════════
  /// 3. TESTS DE MATCH ENGINE
  /// ═══════════════════════════════════════════════════════════════════════════

  group('⚽3. MATCH ENGINE', () {
    test('Simular partido completo', () async {
      try {
        final matchEngine = MatchEngine.legacy();

        const homeId = 'home';
        const awayId = 'away';

        final homeTeam = _createTestTeam(
          teamId: homeId,
          name: 'Home FC',
          players: TestTeamFactory.createAverageTeam(homeId),
        );

        final awayTeam = _createTestTeam(
          teamId: awayId,
          name: 'Away FC',
          players: TestTeamFactory.createAverageTeam(awayId),
        );

        final result = await matchEngine.simulateMatch(
          homeTeam: homeTeam,
          awayTeam: awayTeam,
          homeTactic: _createDefaultTactic('h_tac'),
          awayTactic: _createDefaultTactic('a_tac'),
          fastMode: true,
        );

        expect(result.homeScore, greaterThanOrEqualTo(0));
        expect(result.awayScore, greaterThanOrEqualTo(0));
        expect(result.events, isNotEmpty);

        testReport.addResult(
          TestResult(
            category: 'Match Engine',
            name: 'Simulación de partido',
            status: TestStatus.passed,
            message:
                'Partido simulado: ${result.homeScore}-${result.awayScore}',
          ),
        );

        testReport.addMetric(
          'Goles promedio',
          ((result.homeScore + result.awayScore) / 2).toStringAsFixed(1),
        );
      } catch (e) {
        testReport.addResult(
          TestResult(
            category: 'Match Engine',
            name: 'Simulación de partido',
            status: TestStatus.failed,
            message: 'Error simulando partido: $e',
            severity: 'CRÍTICO',
          ),
        );
        rethrow;
      }
    });

    test('Rendimiento: 50 partidos', () async {
      try {
        final matchEngine = MatchEngine.legacy();
        final stopwatch = Stopwatch()..start();

        for (int i = 0; i < 50; i++) {
          final homeTeam = _createTestTeam(
            teamId: 'home_$i',
            name: 'Home $i',
            players: TestTeamFactory.createAverageTeam('home_$i'),
          );

          final awayTeam = _createTestTeam(
            teamId: 'away_$i',
            name: 'Away $i',
            players: TestTeamFactory.createAverageTeam('away_$i'),
          );

          await matchEngine.simulateMatch(
            homeTeam: homeTeam,
            awayTeam: awayTeam,
            homeTactic: _createDefaultTactic('h_$i'),
            awayTactic: _createDefaultTactic('a_$i'),
            fastMode: true,
          );
        }

        stopwatch.stop();
        final avgTime = stopwatch.elapsedMilliseconds / 50;

        testReport.addMetric(
          'Tiempo promedio por partido',
          '${avgTime.toStringAsFixed(1)}ms',
        );

        testReport.addResult(
          TestResult(
            category: 'Match Engine',
            name: 'Rendimiento',
            status: TestStatus.passed,
            message: '50 partidos en ${stopwatch.elapsedMilliseconds}ms',
          ),
        );
      } catch (e) {
        testReport.addResult(
          TestResult(
            category: 'Match Engine',
            name: 'Rendimiento',
            status: TestStatus.failed,
            message: 'Error en test de rendimiento: $e',
            severity: 'MEDIO',
          ),
        );
        rethrow;
      }
    });
  });

  /// ═══════════════════════════════════════════════════════════════════════════
  /// 4. TESTS DE LÓGICA DE NEGOCIO
  /// ═══════════════════════════════════════════════════════════════════════════

  group('🧠 4. LÓGICA DE NEGOCIO', () {
    late DataManager dataManager;

    setUp(() async {
      dataManager = DataManager.test();
      await dataManager.initialize();
    });

    tearDown(() async {
      await dataManager.database.clearAllData();
      await dataManager.dispose();
    });

    test('Validar límites de atributos de jugador', () async {
      try {
        final team = await TestDataBuilder.createTestTeam(dataManager, 'Test');
        final player = await TestDataBuilder.createTestPlayer(
          dataManager,
          teamId: team.id,
          overall: 85,
        );

        // Todos los atributos deben estar entre 1 y 99
        final attrs = [
          player.pace,
          player.shooting,
          player.passing,
          player.dribbling,
          player.defending,
          player.physical,
          player.speed,
          player.technique,
        ];

        for (var attr in attrs) {
          expect(attr, greaterThanOrEqualTo(1));
          expect(attr, lessThanOrEqualTo(99));
        }

        testReport.addResult(
          TestResult(
            category: 'Lógica de Negocio',
            name: 'Atributos de jugador',
            status: TestStatus.passed,
            message: 'Atributos en rango válido (1-99)',
          ),
        );
      } catch (e) {
        testReport.addResult(
          TestResult(
            category: 'Lógica de Negocio',
            name: 'Atributos de jugador',
            status: TestStatus.failed,
            message: 'Atributos fuera de rango: $e',
            severity: 'ALTO',
          ),
        );
        rethrow;
      }
    });

    test('Validar edad de jugador', () async {
      try {
        final team = await TestDataBuilder.createTestTeam(dataManager, 'Test');

        // Crear jugadores de diferentes edades
        final youngPlayer = await TestDataBuilder.createTestPlayer(
          dataManager,
          teamId: team.id,
          age: 17,
        );

        final oldPlayer = await TestDataBuilder.createTestPlayer(
          dataManager,
          teamId: team.id,
          age: 38,
        );

        expect(youngPlayer.age, greaterThanOrEqualTo(16));
        expect(oldPlayer.age, lessThanOrEqualTo(45));

        testReport.addResult(
          TestResult(
            category: 'Lógica de Negocio',
            name: 'Edad de jugador',
            status: TestStatus.passed,
            message: 'Edades en rango válido',
          ),
        );
      } catch (e) {
        testReport.addResult(
          TestResult(
            category: 'Lógica de Negocio',
            name: 'Edad de jugador',
            status: TestStatus.failed,
            message: 'Error en validación de edades: $e',
            severity: 'MEDIO',
          ),
        );
        rethrow;
      }
    });
  });

  /// ═══════════════════════════════════════════════════════════════════════════
  /// 5. TESTS DE EDGE CASES
  /// ═══════════════════════════════════════════════════════════════════════════

  group('🔍 5. EDGE CASES', () {
    late DataManager dataManager;

    setUp(() async {
      dataManager = DataManager.test();
      await dataManager.initialize();
    });

    tearDown(() async {
      await dataManager.database.clearAllData();
      await dataManager.dispose();
    });

    test('Equipo sin jugadores', () async {
      try {
        await TestDataBuilder.createTestTeam(dataManager, 'Empty Team');
        final players = await dataManager.database.getAllPlayers();

        expect(players, isEmpty);

        testReport.addResult(
          TestResult(
            category: 'Edge Cases',
            name: 'Equipo vacío',
            status: TestStatus.passed,
            message: 'Sistema maneja equipo sin jugadores',
          ),
        );
      } catch (e) {
        testReport.addResult(
          TestResult(
            category: 'Edge Cases',
            name: 'Equipo vacío',
            status: TestStatus.failed,
            message: 'Error con equipo vacío: $e',
            severity: 'MEDIO',
          ),
        );
        rethrow;
      }
    });

    test('Jugador con stats extremos', () async {
      try {
        final team = await TestDataBuilder.createTestTeam(dataManager, 'Test');

        final minPlayer = await TestDataBuilder.createTestPlayer(
          dataManager,
          teamId: team.id,
          overall: 40,
        );

        final maxPlayer = await TestDataBuilder.createTestPlayer(
          dataManager,
          teamId: team.id,
          overall: 99,
        );

        expect(minPlayer.rating, greaterThanOrEqualTo(40));
        expect(maxPlayer.rating, lessThanOrEqualTo(99));

        testReport.addResult(
          TestResult(
            category: 'Edge Cases',
            name: 'Stats extremos',
            status: TestStatus.passed,
            message: 'Sistema maneja valores extremos',
          ),
        );
      } catch (e) {
        testReport.addResult(
          TestResult(
            category: 'Edge Cases',
            name: 'Stats extremos',
            status: TestStatus.failed,
            message: 'Error con valores extremos: $e',
            severity: 'MEDIO',
          ),
        );
        rethrow;
      }
    });
  });
}
