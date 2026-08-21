/// ══════════════════════════════════════════════════════════════════════════
/// 🎮 TEST DE SIMULACIÓN DE JUGADOR REAL — CON INTERACCIONES REALES
/// ══════════════════════════════════════════════════════════════════════════
///
/// Este test simula a un JUGADOR REAL jugando el juego completo:
/// - Navega por TODAS las vistas
/// - TOCA botones, filtros, opciones, tabs reales
/// - Interactúa: cambia filtros, escribe en búsquedas, selecciona opciones
/// - Detecta crashes, errores, bugs y problemas de UX
/// - Genera reporte detallado de problemas encontrados
///
/// 🎯 OBJETIVO: Encontrar TODOS los bugs jugables del juego
///
/// USO:
/// flutter test test/real_player_simulation_test.dart --reporter expanded
library;

// ignore_for_file: avoid_print

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/core/state/game_state.dart';
import 'package:futbol_manager/views/dashboard/dashboard_screen.dart';
import 'package:futbol_manager/views/squad/squad_screen.dart';
import 'package:futbol_manager/views/tactics/tactics_screen.dart';
import 'package:futbol_manager/views/market/market_screen.dart';
import 'package:futbol_manager/views/league/league_table_screen.dart';
import 'package:futbol_manager/views/finances/finances_screen.dart';
import 'package:futbol_manager/views/infrastructure/infrastructure_screen.dart';
import 'package:futbol_manager/views/academy/youth_academy_screen.dart';
import 'package:futbol_manager/views/objectives/season_objectives_screen.dart';
import 'package:futbol_manager/views/calendar/season_calendar_screen.dart';
import 'package:futbol_manager/views/competitions/competitions_screen.dart';
import 'package:futbol_manager/views/inbox/inbox_screen.dart';
import 'package:futbol_manager/views/news/club_news_feed_screen.dart';
import 'package:futbol_manager/views/training/training_schedule_screen.dart';

import 'helpers/test_data_builder.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CLASES DE REPORTE
// ─────────────────────────────────────────────────────────────────────────────

class BugReport {
  final List<Bug> bugs = [];
  final List<UXIssue> uxIssues = [];
  final List<PerformanceIssue> performanceIssues = [];
  final DateTime startTime = DateTime.now();

  void addBug(Bug bug) {
    bugs.add(bug);
    print('    ❌ BUG [${bug.severity}] en ${bug.screen}: ${bug.error}');
  }

  void addUXIssue(UXIssue issue) {
    uxIssues.add(issue);
    print('    ⚠️  UX en ${issue.screen}: ${issue.issue}');
  }

  void addPerformanceIssue(PerformanceIssue issue) {
    performanceIssues.add(issue);
    print('    🐢 PERF en ${issue.screen}: ${issue.timeMs}ms');
  }

  String generateReport() {
    final buffer = StringBuffer();
    final duration = DateTime.now().difference(startTime);

    buffer.writeln('');
    buffer.writeln(
      '╔═══════════════════════════════════════════════════════════════════════════╗',
    );
    buffer.writeln(
      '║      🎮 REPORTE DE SIMULACIÓN DE JUGADOR REAL — FUTBOL MANAGER            ║',
    );
    buffer.writeln(
      '╚═══════════════════════════════════════════════════════════════════════════╝',
    );
    buffer.writeln('');
    buffer.writeln('📅 Fecha: ${DateTime.now().toString().split('.')[0]}');
    buffer.writeln(
      '⏱️  Duración: ${duration.inMinutes}m ${duration.inSeconds % 60}s',
    );
    buffer.writeln('');
    buffer.writeln(
      '───────────────────────────────────────────────────────────────────────────',
    );
    buffer.writeln('📊 RESUMEN');
    buffer.writeln(
      '───────────────────────────────────────────────────────────────────────────',
    );
    buffer.writeln('');
    buffer.writeln('  🐛 Bugs encontrados:              ${bugs.length}');
    buffer.writeln('  😕 Problemas de UX:               ${uxIssues.length}');
    buffer.writeln(
      '  🐢 Problemas de rendimiento:      ${performanceIssues.length}',
    );
    buffer.writeln('');

    if (bugs.isNotEmpty) {
      buffer.writeln(
        '───────────────────────────────────────────────────────────────────────────',
      );
      buffer.writeln('🐛 BUGS ENCONTRADOS (${bugs.length})');
      buffer.writeln(
        '───────────────────────────────────────────────────────────────────────────',
      );
      buffer.writeln('');
      for (var i = 0; i < bugs.length; i++) {
        final bug = bugs[i];
        buffer.writeln(
          '${i + 1}. [${bug.severity}] ${bug.screen} — ${bug.action}',
        );
        buffer.writeln('   Error: ${bug.error}');
        buffer.writeln('   Cómo reproducir: ${bug.howToReproduce}');
        if (bug.stackTrace != null && bug.stackTrace!.length < 500) {
          buffer.writeln('   Stack: ${bug.stackTrace}');
        }
        buffer.writeln('');
      }
    }

    if (uxIssues.isNotEmpty) {
      buffer.writeln(
        '───────────────────────────────────────────────────────────────────────────',
      );
      buffer.writeln('😕 PROBLEMAS DE UX (${uxIssues.length})');
      buffer.writeln(
        '───────────────────────────────────────────────────────────────────────────',
      );
      buffer.writeln('');
      for (var i = 0; i < uxIssues.length; i++) {
        final issue = uxIssues[i];
        buffer.writeln('${i + 1}. ${issue.screen} — ${issue.issue}');
        buffer.writeln('   Impacto: ${issue.impact}');
        buffer.writeln('   Sugerencia: ${issue.suggestion}');
        buffer.writeln('');
      }
    }

    if (performanceIssues.isNotEmpty) {
      buffer.writeln(
        '───────────────────────────────────────────────────────────────────────────',
      );
      buffer.writeln(
        '🐢 PROBLEMAS DE RENDIMIENTO (${performanceIssues.length})',
      );
      buffer.writeln(
        '───────────────────────────────────────────────────────────────────────────',
      );
      buffer.writeln('');
      for (var i = 0; i < performanceIssues.length; i++) {
        final issue = performanceIssues[i];
        buffer.writeln('${i + 1}. ${issue.screen} — ${issue.action}');
        buffer.writeln(
          '   Tiempo: ${issue.timeMs}ms (esperado: <${issue.expectedMs}ms)',
        );
        buffer.writeln('');
      }
    }

    buffer.writeln(
      '───────────────────────────────────────────────────────────────────────────',
    );
    buffer.writeln('💡 CONCLUSIÓN FINAL');
    buffer.writeln(
      '───────────────────────────────────────────────────────────────────────────',
    );
    buffer.writeln('');

    final critical = bugs.where((b) => b.severity == 'CRÍTICO').length;
    final high = bugs.where((b) => b.severity == 'ALTO').length;
    final medium = bugs.where((b) => b.severity == 'MEDIO').length;

    if (bugs.isEmpty && uxIssues.isEmpty && performanceIssues.isEmpty) {
      buffer.writeln(
        '  🎉 PERFECTO! El juego funciona sin errores detectables.',
      );
      buffer.writeln('  ✨ Experiencia de jugador: EXCELENTE');
    } else {
      if (critical > 0) {
        buffer.writeln(
          '  🔴 $critical BUGS CRÍTICOS — Juego no es jugable en estas áreas',
        );
      }
      if (high > 0) {
        buffer.writeln(
          '  🟠 $high BUGS ALTOS — Afectan significativamente la experiencia',
        );
      }
      if (medium > 0) {
        buffer.writeln(
          '  🟡 $medium BUGS MEDIOS — Problemas menores pero molestos',
        );
      }
      if (uxIssues.isNotEmpty) {
        buffer.writeln('  😕 UX mejorable en ${uxIssues.length} áreas');
      }
      if (performanceIssues.isNotEmpty) {
        buffer.writeln(
          '  🐢 Optimización requerida en ${performanceIssues.length} áreas',
        );
      }
    }

    buffer.writeln('');
    buffer.writeln(
      '───────────────────────────────────────────────────────────────────────────',
    );
    buffer.writeln('');
    return buffer.toString();
  }

  Future<void> saveToFile() async {
    try {
      final file = File(
        'test/reports/player_simulation_${DateTime.now().millisecondsSinceEpoch}.txt',
      );
      await file.parent.create(recursive: true);
      await file.writeAsString(generateReport());
      print('📄 Reporte guardado en: ${file.path}');
    } catch (e) {
      print('⚠️  Error guardando reporte: $e');
    }
  }
}

class Bug {
  final String screen;
  final String action;
  final String error;
  final String howToReproduce;
  final String severity;
  final String? stackTrace;

  Bug({
    required this.screen,
    required this.action,
    required this.error,
    required this.howToReproduce,
    required this.severity,
    this.stackTrace,
  });
}

class UXIssue {
  final String screen;
  final String issue;
  final String impact;
  final String suggestion;

  UXIssue({
    required this.screen,
    required this.issue,
    required this.impact,
    required this.suggestion,
  });
}

class PerformanceIssue {
  final String screen;
  final String action;
  final int timeMs;
  final int expectedMs;
  final String impact;

  PerformanceIssue({
    required this.screen,
    required this.action,
    required this.timeMs,
    required this.expectedMs,
    required this.impact,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN
// ─────────────────────────────────────────────────────────────────────────────

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final bugReport = BugReport();

  setUpAll(() {
    print(
      '\n╔════════════════════════════════════════════════════════════════════════╗',
    );
    print(
      '║      🎮 INICIANDO SIMULACIÓN DE JUGADOR REAL — CON INTERACCIONES       ║',
    );
    print(
      '╚════════════════════════════════════════════════════════════════════════╝\n',
    );
  });

  tearDownAll(() async {
    print('');
    print(
      '╔════════════════════════════════════════════════════════════════════════╗',
    );
    print(
      '║      📊 GENERANDO REPORTE DE BUGS...                                  ║',
    );
    print(
      '╚════════════════════════════════════════════════════════════════════════╝',
    );
    final report = bugReport.generateReport();
    print(report);
    await bugReport.saveToFile();
  });

  group('🎮 SIMULACIÓN COMPLETA CON INTERACCIONES', () {
    late DataManager dataManager;
    late String teamId;

    // ─────────────────────────── SETUP ────────────────────────────────────

    Future<void> setupGameEnvironment() async {
      print('\n🎮 Configurando entorno de juego...');
      dataManager = DataManager.test();
      await dataManager.initialize();
      teamId = 'test_team_user';

      await dataManager.userProfileRepository.saveUserProfile(
        selectedTeamId: teamId,
        triggerSync: false,
      );

      final team = await TestDataBuilder.createTestTeam(
        dataManager,
        'My Team FC',
        id: teamId,
        leagueId: 'test_league',
        budget: 100000000,
      );

      await dataManager.gameStateRepository.saveGameState(
        fundsMillions: 100,
        energyPct: 100,
        approvalPct: 75,
        currentSeason: '2024/25',
        currentWeek: 1,
        currentGameweek: 1,
        teamId: team.id,
        teamName: team.name,
        leagueId: 'test_league',
        leagueName: 'Test League',
        triggerSync: false,
      );

      // 25 jugadores con posiciones variadas
      for (int i = 0; i < 25; i++) {
        await TestDataBuilder.createTestPlayer(
          dataManager,
          teamId: team.id,
          name: 'Player ${i + 1}',
          overall: 70 + (i % 10),
        );
      }

      // 5 equipos rivales
      final List<String> allTeamIds = [teamId];
      for (int i = 0; i < 5; i++) {
        final rival = await TestDataBuilder.createTestTeam(
          dataManager,
          'Rival Team ${i + 1}',
          leagueId: 'test_league',
        );
        allTeamIds.add(rival.id);
      }

      // Clasificación inicial para todos los equipos de la liga
      for (int i = 0; i < allTeamIds.length; i++) {
        await dataManager.leagueRepository.createLeagueEntryFast(
          competitionId: 'test_league',
          teamId: allTeamIds[i],
          position: i + 1,
        );
      }

      print(
        '✅ Entorno configurado: 25 jugadores, 5 rivales, 100M presupuesto, clasificación\n',
      );
    }

    Widget wrapWithProviders(Widget child) {
      return DataManagerProvider(
        dataManager: dataManager,
        child: GameStateScope(
          state: GameState(),
          child: MaterialApp(theme: ThemeData.dark(), home: child),
        ),
      );
    }

    // Bombea el widget hasta que esté listo para interacción
    Future<void> pumpReady(WidgetTester tester, String screenName) async {
      final sw = Stopwatch()..start();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 200));
      sw.stop();
      if (sw.elapsedMilliseconds > 1200) {
        bugReport.addPerformanceIssue(
          PerformanceIssue(
            screen: screenName,
            action: 'Carga inicial',
            timeMs: sw.elapsedMilliseconds,
            expectedMs: 800,
            impact: 'Pantalla tarda en renderizar — puede frustrar al jugador',
          ),
        );
      }
    }

    // Ejecuta una acción y reporta si falla en lugar de abortar todo el test
    Future<void> tryAction({
      required String screen,
      required String action,
      required String howToReproduce,
      String severity = 'MEDIO',
      required Future<void> Function() run,
    }) async {
      try {
        await run();
        print('      ✅ $action');
      } catch (e, stack) {
        bugReport.addBug(
          Bug(
            screen: screen,
            action: action,
            error: e.toString(),
            howToReproduce: howToReproduce,
            severity: severity,
            stackTrace: stack.toString(),
          ),
        );
      }
    }

    // Desmonta limpiamente para evitar timers pendientes
    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(Container());
      await tester.pump(const Duration(milliseconds: 100));
    }

    setUpAll(() async {
      await setupGameEnvironment();
    });

    tearDownAll(() async {
      await dataManager.database.clearAllData();
      await dataManager.dispose();
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 1: DASHBOARD
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('🏠 Sesión 1: Dashboard — Pantalla principal', (tester) async {
      print('\n🏠 SESIÓN 1: Abriendo Dashboard...\n');
      await tester.pumpWidget(wrapWithProviders(const DashboardScreen()));
      await pumpReady(tester, 'Dashboard');
      // Drenar la cola de microtasks para que el StreamBuilder reciba el
      // primer valor del stream de Drift (gameState del DB).
      // pump() sin duración procesa la cola de microtasks/Futures inmediatamente.
      for (int i = 0; i < 10; i++) {
        await tester.pump();
      }

      await tryAction(
        screen: 'Dashboard',
        action: 'Pantalla cargada sin crash',
        howToReproduce: 'Abrir el juego',
        severity: 'CRÍTICO',
        run: () async {
          expect(find.byType(DashboardScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Dashboard',
        action: 'Nombre del equipo visible',
        howToReproduce: 'Abrir Dashboard → Debe verse nombre del equipo',
        severity: 'ALTO',
        run: () async {
          // DB stream necesita tiempo extra para emitir el primer valor.
          for (int i = 0; i < 6; i++) {
            await tester.pump();
          }
          // El Dashboard muestra el nombre en mayúsculas (.toUpperCase())
          // así que 'My Team FC' aparece como 'MY TEAM FC'
          final hasTeamName =
              find.textContaining('MY TEAM').evaluate().isNotEmpty ||
              find.textContaining('MY TEAM FC').evaluate().isNotEmpty;
          if (!hasTeamName) {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Dashboard',
                issue: 'Nombre del equipo no visible en Dashboard al abrir',
                impact: 'El jugador no sabe qué equipo maneja',
                suggestion: 'Mostrar nombre del equipo en la cabecera',
              ),
            );
          }
        },
      );

      // NOTA: El Dashboard es una pantalla interna — la nav bar viene del
      // widget padre (MainNavigationScreen). Aquí verificamos que el Dashboard
      // renderiza su contenido principal correctamente.
      await tryAction(
        screen: 'Dashboard',
        action: 'Dashboard renderiza contenido principal',
        howToReproduce: 'Abrir Dashboard → Debe verse contenido del juego',
        severity: 'ALTO',
        run: () async {
          final hasContent =
              find.byType(Scaffold).evaluate().isNotEmpty ||
              find.byType(Column).evaluate().isNotEmpty ||
              find.byType(SingleChildScrollView).evaluate().isNotEmpty ||
              find.byType(ListView).evaluate().isNotEmpty;
          if (!hasContent) {
            throw Exception(
              'El Dashboard no renderiza ningún contenido visible',
            );
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 2: PLANTILLA
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('👥 Sesión 2: Plantilla — Gestión de jugadores', (
      tester,
    ) async {
      print('\n👥 SESIÓN 2: Revisando plantilla de jugadores...\n');
      await tester.pumpWidget(wrapWithProviders(const SquadScreen()));
      await pumpReady(tester, 'Squad');
      await tester.pump(const Duration(milliseconds: 300));

      await tryAction(
        screen: 'Plantilla',
        action: 'Pantalla de plantilla cargada',
        howToReproduce: 'Ir a Plantilla',
        severity: 'CRÍTICO',
        run: () async {
          expect(find.byType(SquadScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Plantilla',
        action: 'Jugadores visibles (tenemos 25)',
        howToReproduce: 'Ir a Plantilla → Debe mostrar la lista de jugadores',
        severity: 'CRÍTICO',
        run: () async {
          final playerCards = find.byType(GestureDetector);
          if (playerCards.evaluate().isEmpty) {
            throw Exception(
              'No se muestran jugadores con 25 en el equipo — posible fallo de carga de datos',
            );
          }
        },
      );

      await tryAction(
        screen: 'Plantilla',
        action: 'Abrir diálogo de filtros de posición',
        howToReproduce: 'Ir a Plantilla → Tap icono filtro (arriba derecha)',
        severity: 'MEDIO',
        run: () async {
          final filterBtn = find.byIcon(Icons.filter_list_rounded);
          if (filterBtn.evaluate().isNotEmpty) {
            await tester.tap(filterBtn.first);
            await tester.pump(const Duration(milliseconds: 300));
            final ex = tester.takeException();
            if (ex != null) throw ex;
            final hasDialog =
                find.byType(Dialog).evaluate().isNotEmpty ||
                find.byType(AlertDialog).evaluate().isNotEmpty ||
                find.byType(BottomSheet).evaluate().isNotEmpty ||
                find.byType(SimpleDialog).evaluate().isNotEmpty ||
                find.text('Portero').evaluate().isNotEmpty ||
                find.text('Defensa').evaluate().isNotEmpty;
            if (!hasDialog) {
              bugReport.addUXIssue(
                UXIssue(
                  screen: 'Plantilla',
                  issue:
                      'El botón de filtro no abre diálogo ni muestra opciones',
                  impact: 'No se puede filtrar jugadores por posición',
                  suggestion:
                      'Verificar que _showFilterDialog() sea llamado correctamente',
                ),
              );
            } else {
              // Cerrar diálogo
              final cancelBtn = find.text('Cancelar');
              if (cancelBtn.evaluate().isNotEmpty) {
                await tester.tap(cancelBtn.first);
                await tester.pump(const Duration(milliseconds: 200));
              } else {
                await tester.tapAt(const Offset(20, 20));
                await tester.pump(const Duration(milliseconds: 200));
              }
            }
          } else {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Plantilla',
                issue:
                    'No se encuentra el icono de filtro (Icons.filter_list_rounded)',
                impact: 'No hay acceso al filtro de posiciones',
                suggestion:
                    'Asegurar que el icono de filtro esté siempre visible',
              ),
            );
          }
        },
      );

      await tryAction(
        screen: 'Plantilla',
        action: 'Tap en jugador → abrir detalle',
        howToReproduce: 'Ir a Plantilla → Tap en el primer jugador de la lista',
        severity: 'ALTO',
        run: () async {
          final cards = find.byType(GestureDetector);
          if (cards.evaluate().length >= 2) {
            await tester.tap(cards.at(1));
            await tester.pumpAndSettle(const Duration(milliseconds: 500));
            final ex = tester.takeException();
            if (ex != null) throw ex;
            // Si navegó a pantalla de detalle, volver
            final backBtn = find.byIcon(Icons.arrow_back_rounded);
            if (backBtn.evaluate().isNotEmpty) {
              await tester.tap(backBtn.first);
              await tester.pumpAndSettle();
            }
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 3: TÁCTICAS
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('⚽ Sesión 3: Tácticas — Campo de juego', (tester) async {
      print('\n⚽ SESIÓN 3: Configurando tácticas...\n');
      await tester.pumpWidget(wrapWithProviders(const TacticsScreen()));
      await pumpReady(tester, 'Tactics');
      await tester.pump(const Duration(milliseconds: 400));

      await tryAction(
        screen: 'Tácticas',
        action: 'Pantalla de tácticas cargada',
        howToReproduce: 'Ir a Tácticas',
        severity: 'CRÍTICO',
        run: () async {
          expect(find.byType(TacticsScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Tácticas',
        action: 'Campo de juego con marcadores visible',
        howToReproduce:
            'Ir a Tácticas → El campo debe mostrar jugadores posicionados',
        severity: 'ALTO',
        run: () async {
          final hasField =
              find.byType(CustomPaint).evaluate().isNotEmpty ||
              find.byType(Stack).evaluate().isNotEmpty;
          if (!hasField) {
            throw Exception(
              'El campo de tácticas no se renderiza — Stack/CustomPaint faltante',
            );
          }
        },
      );

      await tryAction(
        screen: 'Tácticas',
        action: 'Scroll en lista de sustitutos',
        howToReproduce: 'Ir a Tácticas → Scroll hacia abajo',
        severity: 'BAJO',
        run: () async {
          final scrollable = find.byType(SingleChildScrollView);
          if (scrollable.evaluate().isNotEmpty) {
            await tester.drag(scrollable.first, const Offset(0, -100));
            await tester.pump(const Duration(milliseconds: 200));
            final ex = tester.takeException();
            if (ex != null) throw ex;
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 4: MERCADO
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('💰 Sesión 4: Mercado — Transferencias', (tester) async {
      print('\n💰 SESIÓN 4: Explorando mercado de transferencias...\n');
      await tester.pumpWidget(wrapWithProviders(const MarketScreen()));
      await pumpReady(tester, 'Market');
      await tester.pump(const Duration(milliseconds: 400));

      await tryAction(
        screen: 'Mercado',
        action: 'Pantalla de mercado cargada',
        howToReproduce: 'Ir a Mercado',
        severity: 'CRÍTICO',
        run: () async {
          expect(find.byType(MarketScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Mercado',
        action:
            'Todos los tabs visibles (COMPRA / NEGOCIAR / PRÉSTAMO / LIBRES / VENDER)',
        howToReproduce: 'Ir a Mercado → Ver fila de tabs',
        severity: 'ALTO',
        run: () async {
          expect(
            find.text('COMPRA'),
            findsOneWidget,
            reason: 'Tab COMPRA debe estar visible',
          );
          expect(
            find.text('VENDER'),
            findsOneWidget,
            reason: 'Tab VENDER debe estar visible',
          );
        },
      );

      await tryAction(
        screen: 'Mercado',
        action: 'Banner de ventana de transferencias visible',
        howToReproduce: 'Ir a Mercado → Ver estado del mercado',
        severity: 'MEDIO',
        run: () async {
          final hasWindowInfo =
              find.textContaining('Ventana').evaluate().isNotEmpty ||
              find.textContaining('cerrado').evaluate().isNotEmpty ||
              find.textContaining('abierto').evaluate().isNotEmpty ||
              find.textContaining('verano').evaluate().isNotEmpty ||
              find.textContaining('invierno').evaluate().isNotEmpty;
          if (!hasWindowInfo) {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Mercado',
                issue: 'No aparece el estado de la ventana de transferencias',
                impact: 'El jugador no sabe si puede fichar jugadores',
                suggestion:
                    'Mostrar banner con estado del mercado (abierto/cerrado)',
              ),
            );
          }
        },
      );

      await tryAction(
        screen: 'Mercado',
        action: 'Tap tab NEGOCIAR',
        howToReproduce: 'Ir a Mercado → Tap tab "NEGOCIAR"',
        severity: 'MEDIO',
        run: () async {
          await tester.tap(find.text('NEGOCIAR'));
          await tester.pump(const Duration(milliseconds: 300));
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Mercado',
        action: 'Tap tab LIBRES',
        howToReproduce: 'Ir a Mercado → Tap tab "LIBRES"',
        severity: 'MEDIO',
        run: () async {
          await tester.tap(find.text('LIBRES'));
          await tester.pump(const Duration(milliseconds: 300));
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Mercado',
        action: 'Tap tab VENDER',
        howToReproduce: 'Ir a Mercado → Tap tab "VENDER"',
        severity: 'ALTO',
        run: () async {
          await tester.tap(find.text('VENDER'));
          await tester.pump(const Duration(milliseconds: 400));
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Mercado',
        action: 'Filtro "Portero" en tab COMPRA',
        howToReproduce: 'Ir a Mercado → Tab COMPRA → Tap chip "Portero"',
        severity: 'MEDIO',
        run: () async {
          await tester.tap(find.text('COMPRA'));
          await tester.pump(const Duration(milliseconds: 200));
          final porteroChip = find.text('Portero');
          if (porteroChip.evaluate().isNotEmpty) {
            await tester.tap(porteroChip.first);
            await tester.pump(const Duration(milliseconds: 300));
            final ex = tester.takeException();
            if (ex != null) throw ex;
          }
        },
      );

      await tryAction(
        screen: 'Mercado',
        action: 'Filtro "Defensa" activo',
        howToReproduce: 'Ir a Mercado → Tab COMPRA → Tap chip "Defensa"',
        severity: 'MEDIO',
        run: () async {
          final defChip = find.text('Defensa');
          if (defChip.evaluate().isNotEmpty) {
            await tester.tap(defChip.first);
            await tester.pump(const Duration(milliseconds: 300));
            final ex = tester.takeException();
            if (ex != null) throw ex;
          }
        },
      );

      await tryAction(
        screen: 'Mercado',
        action: 'Buscar jugador por nombre en buscador',
        howToReproduce: 'Ir a Mercado → Escribir "Player" en el buscador',
        severity: 'MEDIO',
        run: () async {
          final todosChip = find.text('Todos');
          if (todosChip.evaluate().isNotEmpty) {
            await tester.tap(todosChip.first);
            await tester.pump(const Duration(milliseconds: 200));
          }
          final searchField = find.byType(TextField);
          if (searchField.evaluate().isNotEmpty) {
            await tester.tap(searchField.first);
            await tester.enterText(searchField.first, 'Player');
            await tester.pump(const Duration(milliseconds: 300));
            final ex = tester.takeException();
            if (ex != null) throw ex;
            await tester.enterText(searchField.first, '');
            await tester.pump(const Duration(milliseconds: 200));
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 5: CLASIFICACIÓN
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('📊 Sesión 5: Clasificación — Tabla de la liga', (
      tester,
    ) async {
      print('\n📊 SESIÓN 5: Viendo clasificación...\n');
      await tester.pumpWidget(wrapWithProviders(const LeagueTableScreen()));
      await pumpReady(tester, 'LeagueTable');
      await tester.pump(const Duration(milliseconds: 300));

      await tryAction(
        screen: 'Clasificación',
        action: 'Tabla de clasificación cargada',
        howToReproduce: 'Ir a Clasificación',
        severity: 'ALTO',
        run: () async {
          expect(find.byType(LeagueTableScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Clasificación',
        action: 'Equipo propio aparece en la tabla',
        howToReproduce: 'Ir a Clasificación → Buscar "My Team FC"',
        severity: 'ALTO',
        run: () async {
          final hasOwnTeam =
              find.textContaining('My Team').evaluate().isNotEmpty ||
              find.textContaining('My Team FC').evaluate().isNotEmpty;
          if (!hasOwnTeam) {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Clasificación',
                issue: 'El equipo del jugador no aparece en la clasificación',
                impact: 'No puede ver su posición en la liga',
                suggestion:
                    'Asegurar que el equipo del jugador está en la misma liga',
              ),
            );
          }
        },
      );

      await tryAction(
        screen: 'Clasificación',
        action: 'Scroll en la tabla',
        howToReproduce: 'Ir a Clasificación → Scroll hacia abajo',
        severity: 'BAJO',
        run: () async {
          final scrollable = find.byType(Scrollable);
          if (scrollable.evaluate().isNotEmpty) {
            await tester.drag(scrollable.first, const Offset(0, -150));
            await tester.pump(const Duration(milliseconds: 200));
            final ex = tester.takeException();
            if (ex != null) throw ex;
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 6: FINANZAS
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('💵 Sesión 6: Finanzas — Presupuesto', (tester) async {
      print('\n💵 SESIÓN 6: Revisando finanzas...\n');
      await tester.pumpWidget(wrapWithProviders(const FinancesScreen()));
      await pumpReady(tester, 'Finances');
      await tester.pump(const Duration(milliseconds: 500));

      await tryAction(
        screen: 'Finanzas',
        action: 'Pantalla de finanzas cargada',
        howToReproduce: 'Ir a Finanzas',
        severity: 'CRÍTICO',
        run: () async {
          expect(find.byType(FinancesScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Finanzas',
        action: 'Presupuesto disponible visible (100M)',
        howToReproduce: 'Ir a Finanzas → Ver tarjeta de presupuesto',
        severity: 'ALTO',
        run: () async {
          final hasBudget =
              find.textContaining('100').evaluate().isNotEmpty ||
              find.textContaining('M').evaluate().isNotEmpty ||
              find.textContaining('Presupuesto').evaluate().isNotEmpty;
          if (!hasBudget) {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Finanzas',
                issue: 'No se muestra el presupuesto disponible',
                impact: 'El jugador no sabe cuánto dinero tiene para fichar',
                suggestion:
                    'Mostrar claramente el presupuesto en la cabecera de Finanzas',
              ),
            );
          }
        },
      );

      await tryAction(
        screen: 'Finanzas',
        action: 'Abrir diálogo de filtros de transacciones',
        howToReproduce: 'Ir a Finanzas → Tap icono tune (filtro)',
        severity: 'BAJO',
        run: () async {
          final tuneBtn = find.byIcon(Icons.tune_rounded);
          if (tuneBtn.evaluate().isNotEmpty) {
            await tester.tap(tuneBtn.first);
            await tester.pump(const Duration(milliseconds: 300));
            final ex = tester.takeException();
            if (ex != null) throw ex;
            final cancelBtn = find.text('Cancelar');
            if (cancelBtn.evaluate().isNotEmpty) {
              await tester.tap(cancelBtn.first);
              await tester.pump();
            } else {
              await tester.tapAt(const Offset(20, 20));
              await tester.pump();
            }
          }
        },
      );

      await tryAction(
        screen: 'Finanzas',
        action: 'Scroll por secciones de finanzas',
        howToReproduce: 'Ir a Finanzas → Scroll hacia abajo',
        severity: 'BAJO',
        run: () async {
          final scrollable = find.byType(SingleChildScrollView);
          if (scrollable.evaluate().isNotEmpty) {
            await tester.drag(scrollable.first, const Offset(0, -300));
            await tester.pump(const Duration(milliseconds: 200));
            final ex = tester.takeException();
            if (ex != null) throw ex;
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 7: INFRAESTRUCTURA
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('🏟️ Sesión 7: Infraestructura — Instalaciones', (
      tester,
    ) async {
      print('\n🏟️ SESIÓN 7: Gestionando infraestructura...\n');
      await tester.pumpWidget(wrapWithProviders(const InfrastructureScreen()));
      await pumpReady(tester, 'Infrastructure');
      await tester.pump(const Duration(milliseconds: 400));

      await tryAction(
        screen: 'Infraestructura',
        action: 'Pantalla de infraestructura cargada',
        howToReproduce: 'Ir a Infraestructura',
        severity: 'ALTO',
        run: () async {
          expect(find.byType(InfrastructureScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Infraestructura',
        action: 'Instalaciones visibles o mensaje de estado vacío',
        howToReproduce: 'Ir a Infraestructura → Ver lista de instalaciones',
        severity: 'MEDIO',
        run: () async {
          final hasContent =
              find.textContaining('instalac').evaluate().isNotEmpty ||
              find.textContaining('Estadio').evaluate().isNotEmpty ||
              find.textContaining('Entrenamiento').evaluate().isNotEmpty ||
              find.textContaining('Mejorar').evaluate().isNotEmpty ||
              find.textContaining('No hay').evaluate().isNotEmpty ||
              find.byType(Card).evaluate().isNotEmpty;
          if (!hasContent) {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Infraestructura',
                issue:
                    'Pantalla en blanco — no muestra instalaciones ni mensaje vacío',
                impact: 'El jugador no puede gestionar el estadio',
                suggestion:
                    'Inicializar instalaciones básicas al crear el juego',
              ),
            );
          } else {
            // Verificar si las instalaciones se inicializaron automáticamente
            final hasInstallations =
                find.textContaining('Mejorar').evaluate().isNotEmpty ||
                find.textContaining('Construir').evaluate().isNotEmpty;
            if (!hasInstallations) {
              bugReport.addUXIssue(
                UXIssue(
                  screen: 'Infraestructura',
                  issue:
                      'Las instalaciones no se inicializan automáticamente con el juego',
                  impact:
                      'El jugador ve "No hay instalaciones" al empezar una nueva partida',
                  suggestion:
                      'Crear instalaciones básicas (estadio, entrenamiento, médico) al iniciar',
                ),
              );
            }
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 8: CANTERA
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('🌱 Sesión 8: Cantera — Jóvenes talentos', (tester) async {
      print('\n🌱 SESIÓN 8: Revisando cantera...\n');
      await tester.pumpWidget(wrapWithProviders(const YouthAcademyScreen()));
      await pumpReady(tester, 'YouthAcademy');
      await tester.pump(const Duration(milliseconds: 400));

      await tryAction(
        screen: 'Cantera',
        action: 'Pantalla de cantera cargada',
        howToReproduce: 'Ir a Cantera',
        severity: 'MEDIO',
        run: () async {
          expect(find.byType(YouthAcademyScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Cantera',
        action: 'Contenido de cantera visible',
        howToReproduce: 'Ir a Cantera → Ver estado de la cantera',
        severity: 'BAJO',
        run: () async {
          final hasContent =
              find.byType(ListView).evaluate().isNotEmpty ||
              find.byType(GridView).evaluate().isNotEmpty ||
              find.textContaining('cantera').evaluate().isNotEmpty ||
              find.textContaining('Cantera').evaluate().isNotEmpty ||
              find.textContaining('No hay').evaluate().isNotEmpty ||
              find.byType(Card).evaluate().isNotEmpty;
          if (!hasContent) {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Cantera',
                issue:
                    'Pantalla de cantera completamente vacía sin mensaje informativo',
                impact: 'El jugador no entiende qué hace esta sección',
                suggestion:
                    'Mostrar estado de la cantera aunque no haya jugadores',
              ),
            );
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 9: OBJETIVOS
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('🎯 Sesión 9: Objetivos — Metas de temporada', (tester) async {
      print('\n🎯 SESIÓN 9: Viendo objetivos de temporada...\n');
      await tester.pumpWidget(
        wrapWithProviders(const SeasonObjectivesScreen()),
      );
      await pumpReady(tester, 'Objectives');
      await tester.pump(const Duration(milliseconds: 300));

      await tryAction(
        screen: 'Objetivos',
        action: 'Pantalla de objetivos cargada',
        howToReproduce: 'Ir a Objetivos',
        severity: 'MEDIO',
        run: () async {
          expect(find.byType(SeasonObjectivesScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Objetivos',
        action: 'Objetivos de temporada visibles',
        howToReproduce: 'Ir a Objetivos → Ver lista de objetivos',
        severity: 'MEDIO',
        run: () async {
          final hasObjectives =
              find.byType(ListView).evaluate().isNotEmpty ||
              find.textContaining('Objetivo').evaluate().isNotEmpty ||
              find.textContaining('objetivo').evaluate().isNotEmpty ||
              find.textContaining('temporada').evaluate().isNotEmpty ||
              find.textContaining('No hay').evaluate().isNotEmpty ||
              find.byType(Card).evaluate().isNotEmpty;
          if (!hasObjectives) {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Objetivos',
                issue: 'No se muestran objetivos de temporada al iniciar',
                impact: 'El jugador no sabe qué debe lograr en la temporada',
                suggestion:
                    'Generar objetivos automáticamente al crear la partida',
              ),
            );
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 10: CALENDARIO
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('📅 Sesión 10: Calendario — Partidos', (tester) async {
      print('\n📅 SESIÓN 10: Revisando calendario de partidos...\n');
      await tester.pumpWidget(wrapWithProviders(const SeasonCalendarScreen()));
      await pumpReady(tester, 'Calendar');
      await tester.pump(const Duration(milliseconds: 400));

      await tryAction(
        screen: 'Calendario',
        action: 'Calendario de partidos cargado',
        howToReproduce: 'Ir a Calendario',
        severity: 'ALTO',
        run: () async {
          expect(find.byType(SeasonCalendarScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Calendario',
        action: 'Partidos del calendario visibles',
        howToReproduce: 'Ir a Calendario → Ver lista de jornadas y partidos',
        severity: 'ALTO',
        run: () async {
          final hasMatches =
              find.byType(ListView).evaluate().isNotEmpty ||
              find.textContaining('Jornada').evaluate().isNotEmpty ||
              find.textContaining('vs').evaluate().isNotEmpty ||
              find.textContaining('partido').evaluate().isNotEmpty ||
              find.textContaining('No hay').evaluate().isNotEmpty ||
              find.byType(Card).evaluate().isNotEmpty;
          if (!hasMatches) {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Calendario',
                issue: 'El calendario no muestra partidos programados',
                impact: 'El jugador no sabe cuándo juega',
                suggestion:
                    'Generar el calendario de fixtures al iniciar la temporada',
              ),
            );
          }
        },
      );

      await tryAction(
        screen: 'Calendario',
        action: 'Scroll por partidos futuros',
        howToReproduce: 'Ir a Calendario → Scroll hacia abajo',
        severity: 'BAJO',
        run: () async {
          final scrollable = find.byType(Scrollable);
          if (scrollable.evaluate().isNotEmpty) {
            await tester.drag(scrollable.first, const Offset(0, -300));
            await tester.pump(const Duration(milliseconds: 200));
            final ex = tester.takeException();
            if (ex != null) throw ex;
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 11: COMPETICIONES
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('🏆 Sesión 11: Competiciones — Copas y torneos', (
      tester,
    ) async {
      print('\n🏆 SESIÓN 11: Viendo competiciones...\n');
      await tester.pumpWidget(wrapWithProviders(const CompetitionsScreen()));
      await pumpReady(tester, 'Competitions');
      await tester.pump(const Duration(milliseconds: 300));

      await tryAction(
        screen: 'Competiciones',
        action: 'Pantalla de competiciones cargada',
        howToReproduce: 'Ir a Competiciones',
        severity: 'MEDIO',
        run: () async {
          expect(find.byType(CompetitionsScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Competiciones',
        action: 'Competiciones o liga visible',
        howToReproduce: 'Ir a Competiciones → Ver torneos disponibles',
        severity: 'BAJO',
        run: () async {
          final hasContent =
              find.byType(ListView).evaluate().isNotEmpty ||
              find.textContaining('Liga').evaluate().isNotEmpty ||
              find.textContaining('Copa').evaluate().isNotEmpty ||
              find.textContaining('Competici').evaluate().isNotEmpty ||
              find.byType(Card).evaluate().isNotEmpty;
          if (!hasContent) {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Competiciones',
                issue: 'No se muestran competiciones disponibles',
                impact: 'El jugador no ve en qué torneos participa su equipo',
                suggestion: 'Mostrar siempre la liga principal del equipo',
              ),
            );
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 12: BUZÓN
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('📨 Sesión 12: Buzón — Mensajes', (tester) async {
      print('\n📨 SESIÓN 12: Revisando buzón de mensajes...\n');
      await tester.pumpWidget(wrapWithProviders(const InboxScreen()));
      await pumpReady(tester, 'Inbox');
      await tester.pump(const Duration(milliseconds: 300));

      await tryAction(
        screen: 'Buzón',
        action: 'Pantalla de buzón cargada',
        howToReproduce: 'Ir a Buzón',
        severity: 'MEDIO',
        run: () async {
          expect(find.byType(InboxScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Buzón',
        action: 'Estado del buzón visible (mensajes o vacío)',
        howToReproduce: 'Ir a Buzón → Ver mensajes o mensaje de buzón vacío',
        severity: 'BAJO',
        run: () async {
          final hasContent =
              find.byType(ListView).evaluate().isNotEmpty ||
              find.textContaining('mensaj').evaluate().isNotEmpty ||
              find.textContaining('Mensaj').evaluate().isNotEmpty ||
              find.textContaining('vacío').evaluate().isNotEmpty ||
              find.textContaining('No hay').evaluate().isNotEmpty ||
              find.byType(Card).evaluate().isNotEmpty;
          if (!hasContent) {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Buzón',
                issue: 'Buzón sin contenido ni mensaje de estado vacío',
                impact: 'El jugador no sabe si el buzón funciona',
                suggestion:
                    'Mostrar "No tienes mensajes nuevos" cuando el buzón está vacío',
              ),
            );
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 13: NOTICIAS
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('📰 Sesión 13: Noticias — Feed del club', (tester) async {
      print('\n📰 SESIÓN 13: Leyendo noticias del club...\n');
      await tester.pumpWidget(wrapWithProviders(const ClubNewsFeedScreen()));
      await pumpReady(tester, 'News');
      await tester.pump(const Duration(milliseconds: 300));

      await tryAction(
        screen: 'Noticias',
        action: 'Feed de noticias cargado',
        howToReproduce: 'Ir a Noticias',
        severity: 'BAJO',
        run: () async {
          expect(find.byType(ClubNewsFeedScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Noticias',
        action: 'Noticias o estado vacío visible',
        howToReproduce: 'Ir a Noticias → Ver noticias del club',
        severity: 'BAJO',
        run: () async {
          final hasContent =
              find.byType(ListView).evaluate().isNotEmpty ||
              find.textContaining('noticia').evaluate().isNotEmpty ||
              find.textContaining('Noticia').evaluate().isNotEmpty ||
              find.textContaining('No hay').evaluate().isNotEmpty ||
              find.byType(Card).evaluate().isNotEmpty;
          if (!hasContent) {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Noticias',
                issue: 'Feed de noticias vacío sin indicación al usuario',
                impact:
                    'El jugador no recibe feedback sobre los eventos del juego',
                suggestion:
                    'Generar noticias automáticamente (fichajes, resultados, etc.)',
              ),
            );
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  SESIÓN 14: ENTRENAMIENTO — Con interacciones reales
    // ═════════════════════════════════════════════════════════════════════
    testWidgets('🏋️ Sesión 14: Entrenamiento — Planificar y GUARDAR', (
      tester,
    ) async {
      print('\n🏋️ SESIÓN 14: Planificando entrenamiento semanal...\n');
      await tester.pumpWidget(
        wrapWithProviders(const TrainingScheduleScreen()),
      );
      await pumpReady(tester, 'Training');
      await tester.pump(const Duration(milliseconds: 400));

      await tryAction(
        screen: 'Entrenamiento',
        action: 'Pantalla de entrenamiento cargada',
        howToReproduce: 'Ir a Entrenamiento',
        severity: 'MEDIO',
        run: () async {
          expect(find.byType(TrainingScheduleScreen), findsOneWidget);
          final ex = tester.takeException();
          if (ex != null) throw ex;
        },
      );

      await tryAction(
        screen: 'Entrenamiento',
        action: 'Opciones de entrenamiento visibles',
        howToReproduce:
            'Ir a Entrenamiento → Ver opciones (Ataque/Defensa/Físico/etc.)',
        severity: 'ALTO',
        run: () async {
          await tester.pump(const Duration(milliseconds: 500));
          final hasOptions =
              find.textContaining('Ataque').evaluate().isNotEmpty ||
              find.textContaining('Defensa').evaluate().isNotEmpty ||
              find.textContaining('Físico').evaluate().isNotEmpty ||
              find.textContaining('Técnica').evaluate().isNotEmpty ||
              find.textContaining('Equilibrado').evaluate().isNotEmpty;
          if (!hasOptions) {
            throw Exception(
              'No se muestran las opciones de tipo de entrenamiento (Ataque/Defensa/Físico/...)',
            );
          }
        },
      );

      await tryAction(
        screen: 'Entrenamiento',
        action: 'Seleccionar enfoque "Ataque"',
        howToReproduce:
            'Ir a Entrenamiento → Tap en opción "Ataque" (o "⚔️ Ataque")',
        severity: 'ALTO',
        run: () async {
          final ataqueOption = find.textContaining('Ataque');
          if (ataqueOption.evaluate().isNotEmpty) {
            await tester.tap(ataqueOption.first);
            await tester.pump(const Duration(milliseconds: 300));
            final ex = tester.takeException();
            if (ex != null) throw ex;
          } else {
            throw Exception('No se encontró la opción "Ataque"');
          }
        },
      );

      await tryAction(
        screen: 'Entrenamiento',
        action: 'Impacto esperado se actualiza al cambiar enfoque',
        howToReproduce:
            'Ir a Entrenamiento → Seleccionar Ataque → Ver sección Impacto',
        severity: 'MEDIO',
        run: () async {
          final hasImpact =
              find.textContaining('Velocidad').evaluate().isNotEmpty ||
              find.textContaining('Impacto').evaluate().isNotEmpty ||
              find.textContaining('mejora').evaluate().isNotEmpty ||
              find.textContaining('atributo').evaluate().isNotEmpty;
          if (!hasImpact) {
            bugReport.addUXIssue(
              UXIssue(
                screen: 'Entrenamiento',
                issue:
                    'La sección de impacto esperado no se actualiza al cambiar enfoque',
                impact: 'El jugador no sabe qué atributos mejorará',
                suggestion:
                    'Mostrar en tiempo real los atributos que se mejorarán con cada tipo',
              ),
            );
          }
        },
      );

      await tryAction(
        screen: 'Entrenamiento',
        action: 'Seleccionar enfoque "Defensa"',
        howToReproduce: 'Ir a Entrenamiento → Tap en opción "Defensa"',
        severity: 'MEDIO',
        run: () async {
          final defensaOption = find.textContaining('Defensa');
          if (defensaOption.evaluate().isNotEmpty) {
            await tester.tap(defensaOption.first);
            await tester.pump(const Duration(milliseconds: 300));
            final ex = tester.takeException();
            if (ex != null) throw ex;
          }
        },
      );

      await tryAction(
        screen: 'Entrenamiento',
        action: 'Seleccionar enfoque "Físico"',
        howToReproduce: 'Ir a Entrenamiento → Tap en opción "Físico"',
        severity: 'MEDIO',
        run: () async {
          final fisicoOption = find.textContaining('Físico');
          if (fisicoOption.evaluate().isNotEmpty) {
            await tester.tap(fisicoOption.first);
            await tester.pump(const Duration(milliseconds: 300));
            final ex = tester.takeException();
            if (ex != null) throw ex;
          }
        },
      );

      await tryAction(
        screen: 'Entrenamiento',
        action: 'Guardar plan de entrenamiento',
        howToReproduce:
            'Ir a Entrenamiento → Tap "GUARDAR PLAN DE ENTRENAMIENTO"',
        severity: 'ALTO',
        run: () async {
          final saveBtnFinder = find.text('GUARDAR PLAN DE ENTRENAMIENTO');
          // Usar scrollUntilVisible para manejar el botón al final del ListView
          try {
            await tester.scrollUntilVisible(
              saveBtnFinder,
              150,
              scrollable: find.byType(Scrollable).last,
            );
          } catch (_) {
            // Fallback: drag manual
            final listView = find.byType(ListView);
            if (listView.evaluate().isNotEmpty) {
              await tester.drag(listView.first, const Offset(0, -500));
              await tester.pump(const Duration(milliseconds: 200));
            }
          }

          await tester.pump(const Duration(milliseconds: 200));

          if (saveBtnFinder.evaluate().isNotEmpty) {
            await tester.tap(saveBtnFinder.first);
            await tester.pump(const Duration(milliseconds: 700));

            // Verificar SnackBar de éxito o error
            final hasSuccess =
                find.textContaining('guardado').evaluate().isNotEmpty ||
                find.textContaining('Guardado').evaluate().isNotEmpty ||
                find.textContaining('✅').evaluate().isNotEmpty;
            final hasError =
                find.textContaining('Error').evaluate().isNotEmpty ||
                find.textContaining('error').evaluate().isNotEmpty ||
                find.textContaining('❌').evaluate().isNotEmpty;

            if (hasError) {
              throw Exception(
                'Guardar entrenamiento muestra error — el guardado falla',
              );
            }
            if (!hasSuccess) {
              bugReport.addUXIssue(
                UXIssue(
                  screen: 'Entrenamiento',
                  issue:
                      'Sin confirmación visual al guardar el plan de entrenamiento',
                  impact: 'El jugador no sabe si el guardado fue exitoso',
                  suggestion:
                      'Mostrar SnackBar "✅ Plan de entrenamiento guardado"',
                ),
              );
            }
            final ex = tester.takeException();
            if (ex != null) throw ex;
          } else {
            // El botón existe pero está fuera del viewport visible
            final btnOffstage = find.text(
              'GUARDAR PLAN DE ENTRENAMIENTO',
              skipOffstage: false,
            );
            if (btnOffstage.evaluate().isNotEmpty) {
              bugReport.addUXIssue(
                UXIssue(
                  screen: 'Entrenamiento',
                  issue:
                      'El botón "GUARDAR" existe pero está oculto sin hacer scroll',
                  impact:
                      'En pantallas pequeñas el jugador puede no ver el botón guardar',
                  suggestion:
                      'Poner el botón en área fija (sticky bottom), no dentro del ListView',
                ),
              );
            } else {
              throw Exception(
                'No se encuentra el botón "GUARDAR PLAN DE ENTRENAMIENTO" — puede que el texto haya cambiado',
              );
            }
          }
        },
      );

      await unmount(tester);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  RESUMEN FINAL
    // ═════════════════════════════════════════════════════════════════════
    test('📊 Resumen: Resultados de la simulación', () {
      print('\n');
      print('════════════════════════════════════════════════════════════');
      print('📊 RESULTADOS FINALES DE LA SESIÓN DE SIMULACIÓN');
      print('════════════════════════════════════════════════════════════');
      print('   🐛 Bugs encontrados:    ${bugReport.bugs.length}');
      print('   😕 Problemas de UX:     ${bugReport.uxIssues.length}');
      print('   🐢 Problemas de perf:   ${bugReport.performanceIssues.length}');
      print('════════════════════════════════════════════════════════════\n');

      if (bugReport.bugs.isNotEmpty) {
        print('🔴 BUGS ENCONTRADOS:');
        for (final bug in bugReport.bugs) {
          print('   • [${bug.severity}] ${bug.screen}: ${bug.action}');
          print('     → ${bug.error}');
        }
        print('');
      }

      if (bugReport.uxIssues.isNotEmpty) {
        print('⚠️  PROBLEMAS DE UX:');
        for (final issue in bugReport.uxIssues) {
          print('   • ${issue.screen}: ${issue.issue}');
        }
        print('');
      }
    });
  });
}
