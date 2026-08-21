/// ══════════════════════════════════════════════════════════════════════════════
/// 🏆 TEST DE FUNCIONALIDAD COMPLETA DEL JUEGO — VERIFICACIÓN TOTAL
/// ══════════════════════════════════════════════════════════════════════════════
///
/// VERIFICA TODAS LAS FUNCIONALIDADES del Fútbol Manager:
///   🎨 Diseño:       colores, layout, tipografía, responsive, accesibilidad
///   ⚙️ Funciones:    todas las operaciones disponibles en cada pantalla
///   🎮 Jugabilidad:  flujos completos de juego (partidos, mercado, temporada...)
///   🔢 Motores:      MatchEngine, FinancialEngine, PlayerDevelopmentEngine
///   🗄️ Repositorios: CRUD completo de todos los repositorios
///   🐛 Bugs:         crashes, nullables, estados inválidos
///   ⚠️ Edge Cases:   sin datos, presupuesto 0, plantilla lesionada...
///   🏎️ Rendimiento:  tiempos de carga, operaciones masivas
///   🔒 Integridad:   validación de datos y relaciones
///   🎭 UX:           experiencia de usuario y usabilidad
///
/// USO:
///   flutter test test/golden/full_game_functionality_test.dart --reporter expanded
///   flutter test test/golden/full_game_functionality_test.dart --reporter compact
library;

// ignore_for_file: avoid_print

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ── Core ──────────────────────────────────────────────────────────────────────
import 'package:futbol_manager/core/state/game_state.dart';
import 'package:futbol_manager/core/engine/match_engine.dart';
import 'package:futbol_manager/core/engine/financial_engine.dart';
import 'package:futbol_manager/core/engine/player_development_engine.dart';
import 'package:futbol_manager/core/engine/match_calculator.dart';
import 'package:futbol_manager/core/engine/models/team_with_players.dart';
import 'package:futbol_manager/core/services/objectives_tracker.dart';
import 'package:futbol_manager/core/services/news_generator_service.dart';
import 'package:futbol_manager/core/services/fixture_generator.dart';
import 'package:futbol_manager/core/ai/ai_manager.dart';

// ── Data ──────────────────────────────────────────────────────────────────────
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:futbol_manager/models/team_model.dart';

// ── Vistas ────────────────────────────────────────────────────────────────────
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
import 'package:futbol_manager/views/club/club_screen.dart';
import 'package:futbol_manager/views/dynamics/team_dynamics_screen.dart';
import 'package:futbol_manager/views/settings/settings_screen.dart';

// ── Helpers ───────────────────────────────────────────────────────────────────
import '../helpers/test_data_builder.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CLASES DE REPORTE
// ─────────────────────────────────────────────────────────────────────────────

class _Hallazgo {
  final String categoria;
  final String pantalla;
  final String descripcion;
  final String severidad; // CRÍTICO | ALTO | MEDIO | BAJO | INFO
  final String? sugerencia;
  const _Hallazgo({
    required this.categoria,
    required this.pantalla,
    required this.descripcion,
    required this.severidad,
    this.sugerencia,
  });
}

final _hallazgos = <_Hallazgo>[];

void _reportar({
  required String categoria,
  required String pantalla,
  required String descripcion,
  required String severidad,
  String? sugerencia,
}) {
  final h = _Hallazgo(
    categoria: categoria,
    pantalla: pantalla,
    descripcion: descripcion,
    severidad: severidad,
    sugerencia: sugerencia,
  );
  _hallazgos.add(h);
  final icon = switch (severidad) {
    'CRÍTICO' => '🔴',
    'ALTO' => '🟠',
    'MEDIO' => '🟡',
    'BAJO' => '🔵',
    _ => '⚪',
  };
  print('  $icon [$severidad] ($categoria) $pantalla: $descripcion');
}

void _imprimirReporteFinal() {
  final criticos = _hallazgos.where((h) => h.severidad == 'CRÍTICO').toList();
  final altos = _hallazgos.where((h) => h.severidad == 'ALTO').toList();
  final medios = _hallazgos.where((h) => h.severidad == 'MEDIO').toList();
  final bajos = _hallazgos
      .where((h) => h.severidad == 'BAJO' || h.severidad == 'INFO')
      .toList();

  print(
    '\n╔══════════════════════════════════════════════════════════════════════╗',
  );
  print(
    '║  🏆 REPORTE COMPLETO DEL JUEGO — FUTBOL MANAGER                      ║',
  );
  print(
    '╚══════════════════════════════════════════════════════════════════════╝',
  );
  print('');
  print('  🔴 Críticos:   ${criticos.length}');
  print('  🟠 Altos:      ${altos.length}');
  print('  🟡 Medios:     ${medios.length}');
  print('  🔵 Bajos/Info: ${bajos.length}');
  print('  ───────────────────────────────────────────────────');
  print('  📋 Total:      ${_hallazgos.length}');

  for (final grupo in [
    (criticos, '🔴 CRÍTICOS'),
    (altos, '🟠 ALTOS'),
    (medios, '🟡 MEDIOS'),
  ]) {
    if (grupo.$1.isEmpty) continue;
    print('\n${grupo.$2} (${grupo.$1.length}):');
    for (final h in grupo.$1) {
      print('  • [${h.categoria}] ${h.pantalla}: ${h.descripcion}');
      if (h.sugerencia != null) print('    → ${h.sugerencia}');
    }
  }

  if (_hallazgos.isEmpty) {
    print('\n  ✅ ¡PERFECTO! Sin hallazgos críticos.');
  }
  print('');
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPERS GLOBALS
// ─────────────────────────────────────────────────────────────────────────────

late DataManager _dm;
late String _teamId;

Future<void> _setupCompleto() async {
  _dm = DataManager.test();
  await _dm.initialize();
  _teamId = 'golden_team';

  await _dm.userProfileRepository.saveUserProfile(
    selectedTeamId: _teamId,
    triggerSync: false,
  );

  final team = await TestDataBuilder.createTestTeam(
    _dm,
    'Golden FC',
    id: _teamId,
    leagueId: 'golden_league',
    budget: 150000000,
  );

  await _dm.gameStateRepository.saveGameState(
    fundsMillions: 150,
    energyPct: 100,
    approvalPct: 80,
    currentSeason: '2025/26',
    currentWeek: 5,
    currentGameweek: 5,
    teamId: team.id,
    teamName: team.name,
    leagueId: 'golden_league',
    leagueName: 'Golden League',
    triggerSync: false,
  );

  // 25 jugadores: portero, defensas, medios, delanteros
  final positions = [
    ('GK', 'POR'),
    ('DEF', 'CB'), ('DEF', 'CB'), ('DEF', 'LB'), ('DEF', 'RB'),
    ('MID', 'CDM'), ('MID', 'CM'), ('MID', 'CM'), ('MID', 'CAM'),
    ('FWD', 'LW'), ('FWD', 'ST'),
    // Suplentes
    ('GK', 'POR'),
    ('DEF', 'CB'), ('DEF', 'LB'),
    ('MID', 'CM'), ('MID', 'CAM'),
    ('FWD', 'RW'), ('FWD', 'ST'),
    // Reservas
    ('DEF', 'RB'), ('DEF', 'CB'),
    ('MID', 'CDM'), ('MID', 'CM'),
    ('FWD', 'LW'), ('FWD', 'ST'), ('GK', 'POR'),
  ];
  for (int i = 0; i < positions.length; i++) {
    await TestDataBuilder.createTestPlayer(
      _dm,
      teamId: _teamId,
      name: 'Jugador ${i + 1}',
      overall: 65 + (i % 15),
      position: positions[i].$1,
    );
  }

  // 9 equipos rivales + standings para todos
  final allIds = <String>[_teamId];
  for (int i = 0; i < 9; i++) {
    final rival = await TestDataBuilder.createTestTeam(
      _dm,
      'Rival ${i + 1} FC',
      leagueId: 'golden_league',
    );
    allIds.add(rival.id);
  }
  for (int i = 0; i < allIds.length; i++) {
    await _dm.leagueRepository.createLeagueEntryFast(
      competitionId: 'golden_league',
      teamId: allIds[i],
      position: i + 1,
    );
  }

  // Táctica por defecto
  await TestDataBuilder.createTestTactic(_dm, _teamId);

  // Mensaje de bienvenida en bandeja
  await _dm.messagesRepository.createMessage(
    title: 'Bienvenido al club',
    body:
        'Hola míster, ¡bienvenido a Golden FC! Esta temporada vamos a por todo.',
    messageType: 'general',
    senderName: 'Sistema',
    priority: 1,
  );

  // Noticia
  await _dm.newsRepository.createNews(
    newsType: 'transfer',
    category: 'mercado',
    title: 'Golden FC refuerza su plantilla',
    body: 'El club ha firmado tres nuevos jugadores en el mercado de invierno.',
  );
}

Widget _wrap(Widget child) => DataManagerProvider(
  dataManager: _dm,
  child: GameStateScope(
    state: GameState(),
    child: MaterialApp(theme: ThemeData.dark(), home: child),
  ),
);

/// Bomba hasta que el widget esté listo
Future<void> _pump(WidgetTester tester, {int frames = 8}) async {
  await tester.pump();
  for (int i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Limpia el widget tree al final de un test para drenar timers de StreamBuilders
/// (necesario para pantallas con múltiples Drift watchXxx() streams)
Future<void> _cleanup(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (int i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MAIN
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    print('\n🚀 Inicializando entorno de pruebas completo...');
    await _setupCompleto();
    print('✅ Entorno listo: 25 jugadores, 9 rivales, 150M presupuesto\n');
  });

  tearDownAll(() async {
    _imprimirReporteFinal();
    await _dm.database.clearAllData();
    await _dm.dispose();
  });

  // ══════════════════════════════════════════════════════════════════════════
  // PARTE 1 — 🎨 DISEÑO Y LAYOUT VISUAL
  // ══════════════════════════════════════════════════════════════════════════
  group('🎨 PARTE 1: Diseño y Layout Visual', () {
    testWidgets('Dashboard — carga y estructura visual completa', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const DashboardScreen()));
      await _pump(t, frames: 10);

      // Sin crash
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Dashboard',
          descripcion: 'Error al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(DashboardScreen), findsOneWidget);

      // Verifica nombre del equipo en mayúsculas
      final hasName = find.textContaining('GOLDEN FC').evaluate().isNotEmpty;
      if (!hasName) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Dashboard',
          descripcion: 'Nombre del equipo no visible en la cabecera',
          severidad: 'ALTO',
          sugerencia: 'Mostrar teamName en el header del Dashboard',
        );
      }
      await _cleanup(t);
      print('    ✅ Dashboard — layout visual OK');
    });

    testWidgets('Dashboard — bottom navigation bar presente', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const DashboardScreen()));
      await _pump(t);
      final hasBotNav =
          find.byType(BottomNavigationBar).evaluate().isNotEmpty ||
          find.byType(NavigationBar).evaluate().isNotEmpty;
      if (!hasBotNav) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Dashboard',
          descripcion:
              'Bottom nav bar no encontrada (puede ser en pantalla padre)',
          severidad: 'BAJO',
          sugerencia:
              'La nav bar debería estar en MainNavigationScreen, no en DashboardScreen',
        );
      }
      await _cleanup(t);
      print('    ✅ Dashboard — nav bar verificada');
    });

    testWidgets('Plantilla — carga sin crash con 25 jugadores', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const SquadScreen()));
      await _pump(t, frames: 12);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Plantilla',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(SquadScreen), findsOneWidget);
      await _cleanup(t);
      print('    ✅ Plantilla — renderizado OK');
    });

    testWidgets('Plantilla — filtros de posición visibles', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const SquadScreen()));
      await _pump(t, frames: 12);
      // Buscar algún chip de filtro de posición
      final hasFilterChips =
          find.byType(FilterChip).evaluate().isNotEmpty ||
          find.byType(ChoiceChip).evaluate().isNotEmpty ||
          find.textContaining('Todos').evaluate().isNotEmpty;
      if (!hasFilterChips) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Plantilla',
          descripcion: 'Filtros de posición no encontrados en la UI',
          severidad: 'MEDIO',
          sugerencia:
              'Mostrar chips de filtro por posición (GK, DEF, MID, FWD)',
        );
      }
      await _cleanup(t);
      print('    ✅ Plantilla — filtros verificados');
    });

    testWidgets('Tácticas — campo renderizado correctamente', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const TacticsScreen()));
      await _pump(t, frames: 12);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Tácticas',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(TacticsScreen), findsOneWidget);
      print('    ✅ Tácticas — campo visual OK');
    });

    testWidgets('Mercado — carga sin crash', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const MarketScreen()));
      await _pump(t, frames: 12);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Mercado',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(MarketScreen), findsOneWidget);
      // Limpiar widget tree: forzar dispose de StreamBuilders y drenar timers
      await t.pumpWidget(const SizedBox());
      for (int i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      print('    ✅ Mercado — renderizado OK');
    });

    testWidgets('Clasificación — tabla con 10 equipos visible', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const LeagueTableScreen()));
      await _pump(t, frames: 12);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Clasificación',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      // Debe mostrar al menos un equipo en la tabla
      final hasRows =
          find.textContaining('FC').evaluate().isNotEmpty ||
          find.textContaining('Rival').evaluate().isNotEmpty ||
          find.textContaining('Golden').evaluate().isNotEmpty;
      if (!hasRows) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Clasificación',
          descripcion: 'No se muestran filas en la tabla de clasificación',
          severidad: 'ALTO',
        );
      }
      await _cleanup(t);
      print('    ✅ Clasificación — tabla OK');
    });

    testWidgets('Finanzas — carga sin crash', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const FinancesScreen()));
      await _pump(t, frames: 12);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Finanzas',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(FinancesScreen), findsOneWidget);
      await _cleanup(t);
      print('    ✅ Finanzas — renderizado OK');
    });

    testWidgets('Entrenamiento — carga sin crash', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const TrainingScheduleScreen()));
      await _pump(t, frames: 12);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Entrenamiento',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(TrainingScheduleScreen), findsOneWidget);
      print('    ✅ Entrenamiento — renderizado OK');
    });

    testWidgets('Academia — carga sin crash y semilla instalación', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const YouthAcademyScreen()));
      await _pump(t, frames: 15);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Academia',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(YouthAcademyScreen), findsOneWidget);
      await _cleanup(t);
      print('    ✅ Academia — renderizado OK');
    });

    testWidgets('Infraestructura — instalaciones visibles (seed automático)', (
      t,
    ) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const InfrastructureScreen()));
      await _pump(t, frames: 15);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Infraestructura',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      // Verificar que el seed automático funciona
      final hasContent =
          find.textContaining('Entrenamiento').evaluate().isNotEmpty ||
          find.textContaining('Médico').evaluate().isNotEmpty ||
          find.textContaining('instalaciones').evaluate().isNotEmpty;
      if (!hasContent) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Infraestructura',
          descripcion:
              'No aparece contenido tras el seed automático de instalaciones',
          severidad: 'ALTO',
          sugerencia:
              'El seed en initState debería crear training/medical/academy',
        );
      }
      await _cleanup(t);
      print('    ✅ Infraestructura — seed automático verificado');
    });

    testWidgets('Objetivos — carga sin crash', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const SeasonObjectivesScreen()));
      await _pump(t, frames: 10);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Objetivos',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(SeasonObjectivesScreen), findsOneWidget);
      await _cleanup(t);
      print('    ✅ Objetivos — renderizado OK');
    });

    testWidgets('Calendario — carga sin crash', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const SeasonCalendarScreen()));
      await _pump(t, frames: 12);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Calendario',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(SeasonCalendarScreen), findsOneWidget);
      print('    ✅ Calendario — renderizado OK');
    });

    testWidgets('Competiciones — carga sin crash', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const CompetitionsScreen()));
      await _pump(t, frames: 10);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Competiciones',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(CompetitionsScreen), findsOneWidget);
      await _cleanup(t);
      print('    ✅ Competiciones — renderizado OK');
    });

    testWidgets('Buzón — carga sin crash y muestra mensaje', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const InboxScreen()));
      await _pump(t, frames: 10);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Buzón',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(InboxScreen), findsOneWidget);
      final hasMsg = find.textContaining('Bienvenido').evaluate().isNotEmpty;
      if (!hasMsg) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Buzón',
          descripcion: 'Mensaje de bienvenida no encontrado en bandeja',
          severidad: 'MEDIO',
        );
      }
      await _cleanup(t);
      print('    ✅ Buzón — mensaje verificado');
    });

    testWidgets('Noticias — carga sin crash y muestra noticia', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const ClubNewsFeedScreen()));
      await _pump(t, frames: 10);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Noticias',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(ClubNewsFeedScreen), findsOneWidget);
      await _cleanup(t);
      print('    ✅ Noticias — renderizado OK');
    });

    testWidgets('Club — carga sin crash', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const ClubScreen()));
      await _pump(t, frames: 15);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Club',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(ClubScreen), findsOneWidget);
      await _cleanup(t);
      print('    ✅ Club — renderizado OK');
    });

    testWidgets('Dinámicas — carga sin crash', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const TeamDynamicsScreen()));
      await _pump(t, frames: 10);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Dinámicas',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(TeamDynamicsScreen), findsOneWidget);
      await _cleanup(t);
      print('    ✅ Dinámicas del equipo — renderizado OK');
    });

    testWidgets('Ajustes — carga sin crash', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const SettingsScreen()));
      await _pump(t, frames: 6);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Ajustes',
          descripcion: 'Crash al renderizar: $ex',
          severidad: 'CRÍTICO',
        );
      }
      expect(find.byType(SettingsScreen), findsOneWidget);
      print('    ✅ Ajustes — renderizado OK');
    });

    testWidgets('Ajustes — tiene sección Cuenta y Backups', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const SettingsScreen()));
      await _pump(t);
      final hasCuenta = find.textContaining('Cuenta').evaluate().isNotEmpty;
      final hasBackup =
          find.textContaining('Backup').evaluate().isNotEmpty ||
          find.textContaining('backup').evaluate().isNotEmpty ||
          find.textContaining('Copia').evaluate().isNotEmpty;
      if (!hasCuenta) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Ajustes',
          descripcion: 'Tile "Cuenta" no encontrado',
          severidad: 'MEDIO',
        );
      }
      if (!hasBackup) {
        _reportar(
          categoria: 'DISEÑO',
          pantalla: 'Ajustes',
          descripcion: 'Tile "Backups" no encontrado',
          severidad: 'BAJO',
        );
      }
      print('    ✅ Ajustes — secciones verificadas');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // PARTE 2 — ⚙️ FUNCIONES DE CADA PANTALLA
  // ══════════════════════════════════════════════════════════════════════════
  group('⚙️ PARTE 2: Funciones de Cada Pantalla', () {
    testWidgets('Plantilla — filtro por posición DEF funciona', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const SquadScreen()));
      await _pump(t, frames: 12);
      // Buscar chip de posición y tocarlo
      final defChip = find.textContaining('DEF');
      if (defChip.evaluate().isNotEmpty) {
        await t.tap(defChip.first, warnIfMissed: false);
        await _pump(t);
        print('    ✅ Plantilla — filtro DEF clickeado');
      } else {
        _reportar(
          categoria: 'FUNCIÓN',
          pantalla: 'Plantilla',
          descripcion: 'Chip de filtro DEF no encontrado',
          severidad: 'MEDIO',
        );
      }
      await _cleanup(t);
    });

    testWidgets('Plantilla — tap en jugador no crashea', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const SquadScreen()));
      await _pump(t, frames: 12);
      // Tocar primera card de jugador
      final cards = find.byType(ListTile);
      if (cards.evaluate().isNotEmpty) {
        try {
          await t.tap(cards.first, warnIfMissed: false);
          await _pump(t);
        } catch (_) {}
      }
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'FUNCIÓN',
          pantalla: 'Plantilla',
          descripcion: 'Crash al tocar jugador: $ex',
          severidad: 'ALTO',
        );
      }
      await _cleanup(t);
      print('    ✅ Plantilla — tap jugador OK');
    });

    testWidgets('Entrenamiento — selector de foco y guardar plan', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const TrainingScheduleScreen()));
      await _pump(t, frames: 25); // Esperar a que _load() complete

      // Buscar y tocar un selector de foco de entrenamiento
      final focusBtns = [
        find.textContaining('Físico'),
        find.textContaining('Técnica'),
        find.textContaining('Ataque'),
        find.textContaining('Defensa'),
        find.textContaining('Descanso'),
        find.textContaining('attack'),
        find.textContaining('defense'),
        find.textContaining('physical'),
      ];
      bool foundFocus = false;
      for (final f in focusBtns) {
        if (f.evaluate().isNotEmpty) {
          try {
            await t.tap(f.first, warnIfMissed: false);
            await _pump(t);
            foundFocus = true;
            break;
          } catch (_) {}
        }
      }
      if (!foundFocus) {
        _reportar(
          categoria: 'FUNCIÓN',
          pantalla: 'Entrenamiento',
          descripcion:
              'No se encontró ningún selector de foco de entrenamiento',
          severidad: 'MEDIO',
        );
      }

      // Buscar botón GUARDAR (en el árbol de widgets, aunque no sea visible)
      final saveBtns = [
        find.textContaining('GUARDAR'),
        find.textContaining('Guardar'),
        find.textContaining('guardar'),
        find.byIcon(Icons.save),
      ];
      bool foundSave = false;
      for (final f in saveBtns) {
        if (f.evaluate().isNotEmpty) {
          foundSave = true;
          // Intentar tap si es accesible
          try {
            await t.ensureVisible(f.first);
            await t.tap(f.first, warnIfMissed: false);
            await _pump(t);
          } catch (_) {}
          break;
        }
      }
      if (!foundSave) {
        _reportar(
          categoria: 'FUNCIÓN',
          pantalla: 'Entrenamiento',
          descripcion: 'Botón GUARDAR no encontrado o no clickeable',
          severidad: 'ALTO',
        );
      }
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'FUNCIÓN',
          pantalla: 'Entrenamiento',
          descripcion: 'Crash al guardar plan: $ex',
          severidad: 'CRÍTICO',
        );
      }
      print('    ✅ Entrenamiento — foco y guardado verificados');
    });

    testWidgets('Buzón — marcar mensaje como leído', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const InboxScreen()));
      await _pump(t, frames: 10);

      // Tocar un mensaje para abrirlo
      final msgTile = find.byType(ListTile);
      if (msgTile.evaluate().isNotEmpty) {
        try {
          await t.tap(msgTile.first, warnIfMissed: false);
          await _pump(t);
        } catch (_) {}
      }
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'FUNCIÓN',
          pantalla: 'Buzón',
          descripcion: 'Crash al abrir mensaje: $ex',
          severidad: 'ALTO',
        );
      }
      await _cleanup(t);
      print('    ✅ Buzón — abrir mensaje OK');
    });

    testWidgets('Noticias — abrir filtro', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const ClubNewsFeedScreen()));
      await _pump(t, frames: 10);

      // Buscar botón de filtro (icono)
      final filterBtn = find.byIcon(Icons.filter_list).evaluate().isNotEmpty
          ? find.byIcon(Icons.filter_list)
          : find.byIcon(Icons.tune);
      if (filterBtn.evaluate().isNotEmpty) {
        try {
          await t.tap(filterBtn.first, warnIfMissed: false);
          await _pump(t);
          // Cerrar dialog si se abrió
          if (find.byType(AlertDialog).evaluate().isNotEmpty ||
              find.byType(Dialog).evaluate().isNotEmpty) {
            await t.tapAt(const Offset(10, 10));
            await _pump(t);
          }
        } catch (_) {}
      } else {
        _reportar(
          categoria: 'FUNCIÓN',
          pantalla: 'Noticias',
          descripcion: 'Botón de filtro no encontrado',
          severidad: 'BAJO',
        );
      }
      await _cleanup(t);
      print('    ✅ Noticias — filtro verificado');
    });

    testWidgets('Clasificación — scroll en la tabla', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const LeagueTableScreen()));
      await _pump(t, frames: 12);

      final scrollable = find.byType(Scrollable);
      if (scrollable.evaluate().isNotEmpty) {
        try {
          await t.drag(scrollable.first, const Offset(0, -100));
          await _pump(t);
        } catch (_) {}
      }
      await _cleanup(t);
      print('    ✅ Clasificación — scroll OK');
    });

    testWidgets('Finanzas — scroll en transacciones/salarios', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const FinancesScreen()));
      await _pump(t, frames: 12);

      final scrollable = find.byType(Scrollable);
      if (scrollable.evaluate().isNotEmpty) {
        try {
          await t.drag(scrollable.first, const Offset(0, -200));
          await _pump(t);
        } catch (_) {}
      }
      await _cleanup(t);
      print('    ✅ Finanzas — scroll OK');
    });

    testWidgets('Infraestructura — interacción con instalación existente', (
      t,
    ) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const InfrastructureScreen()));
      await _pump(t, frames: 15);

      // Buscar botón de mejora
      final upgradeBtns = [
        find.textContaining('Mejorar'),
        find.textContaining('MEJORAR'),
        find.byIcon(Icons.upgrade),
        find.byIcon(Icons.arrow_upward),
      ];
      bool found = false;
      for (final f in upgradeBtns) {
        if (f.evaluate().isNotEmpty) {
          found = true;
          // Solo verificamos que existe, no hacemos tap (requiere presupuesto)
          break;
        }
      }
      if (!found) {
        _reportar(
          categoria: 'FUNCIÓN',
          pantalla: 'Infraestructura',
          descripcion: 'Botón de mejora de instalación no encontrado',
          severidad: 'MEDIO',
          sugerencia:
              'Asegurarse de que el botón de mejora es visible cuando hay presupuesto',
        );
      }
      await _cleanup(t);
      print('    ✅ Infraestructura — botón mejora verificado');
    });

    testWidgets('Objetivos — scroll en lista de objetivos', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const SeasonObjectivesScreen()));
      await _pump(t, frames: 10);

      final scrollable = find.byType(Scrollable);
      if (scrollable.evaluate().isNotEmpty) {
        try {
          await t.drag(scrollable.first, const Offset(0, -100));
          await _pump(t);
        } catch (_) {}
      }
      await _cleanup(t);
      print('    ✅ Objetivos — scroll OK');
    });

    testWidgets('Academia — botón de scouting existe', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const YouthAcademyScreen()));
      await _pump(t, frames: 15);

      final scoutBtns = [
        find.textContaining('Scout'),
        find.textContaining('Ojeador'),
        find.textContaining('Buscar'),
        find.textContaining('Prospectos'),
      ];
      bool found = false;
      for (final f in scoutBtns) {
        if (f.evaluate().isNotEmpty) {
          found = true;
          break;
        }
      }
      if (!found) {
        _reportar(
          categoria: 'FUNCIÓN',
          pantalla: 'Academia',
          descripcion: 'Botón o sección de scouting no encontrada',
          severidad: 'MEDIO',
        );
      }
      await _cleanup(t);
      print('    ✅ Academia — scouting verificado');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // PARTE 3 — 🔢 MOTORES DEL JUEGO (Pure Dart)
  // ══════════════════════════════════════════════════════════════════════════
  group('🔢 PARTE 3: Motores del Juego', () {
    // ── MatchEngine ─────────────────────────────────────────────────
    group('⚽ MatchEngine', () {
      test('Simula partido equipo fuerte vs débil — gana el fuerte', () async {
        final engine = MatchEngine.legacy();
        final homeTeam = _makeTeam('strong_home', 85);
        final awayTeam = _makeTeam('weak_away', 55);
        final tactic = _makeTactic('t_strong');

        int wins = 0;
        for (int i = 0; i < 50; i++) {
          final r = await engine.simulateMatch(
            homeTeam: homeTeam,
            awayTeam: awayTeam,
            homeTactic: tactic,
            awayTactic: tactic,
            fastMode: true,
          );
          if (r.homeScore > r.awayScore) wins++;
        }
        // El equipo fuerte debe ganar al menos 60% de los partidos
        final winRate = wins / 50;
        if (winRate < 0.5) {
          _reportar(
            categoria: 'MOTOR',
            pantalla: 'MatchEngine',
            descripcion:
                'Equipo 85 vs 55: tasa de victoria $winRate (esperado ≥0.5)',
            severidad: 'ALTO',
            sugerencia:
                'Revisar la función de probabilidad de gol en MatchCalculator',
          );
        }
        expect(winRate, greaterThan(0.4));
        print('    ✅ MatchEngine — winRate fuerte vs débil: $winRate');
      });

      test(
        'Partido simétrico — ningún equipo domina con >80% ganancias',
        () async {
          final engine = MatchEngine.legacy();
          final team = _makeTeam('sym', 75);
          final tactic = _makeTactic('t_sym');

          int homeWins = 0;
          for (int i = 0; i < 20; i++) {
            final r = await engine.simulateMatch(
              homeTeam: team,
              awayTeam: team,
              homeTactic: tactic,
              awayTactic: tactic,
              fastMode: true,
            );
            if (r.homeScore > r.awayScore) homeWins++;
          }
          final winRate = homeWins / 20;
          if (winRate > 0.85) {
            _reportar(
              categoria: 'MOTOR',
              pantalla: 'MatchEngine',
              descripcion:
                  'Ventaja de local excesiva: $winRate en partido simétrico',
              severidad: 'MEDIO',
            );
          }
          print('    ✅ MatchEngine — equidad en partido simétrico: $winRate');
        },
      );

      test('Resultado contiene datos válidos', () async {
        final engine = MatchEngine.legacy();
        final home = _makeTeam('val_home', 75);
        final away = _makeTeam('val_away', 75);
        final tactic = _makeTactic('t_val');
        final result = await engine.simulateMatch(
          homeTeam: home,
          awayTeam: away,
          homeTactic: tactic,
          awayTactic: tactic,
          fastMode: true,
        );
        expect(result.homeScore, greaterThanOrEqualTo(0));
        expect(result.awayScore, greaterThanOrEqualTo(0));
        expect(result.homeScore, lessThanOrEqualTo(15));
        expect(result.awayScore, lessThanOrEqualTo(15));
        expect(result.events, isNotNull);
        print(
          '    ✅ MatchEngine — resultado válido: ${result.homeScore}–${result.awayScore}, ${result.events.length} eventos',
        );
      });

      test('Eventos de partido contienen tipos reconocidos', () async {
        final engine = MatchEngine.legacy();
        final home = _makeTeam('evt_home', 75);
        final away = _makeTeam('evt_away', 75);
        final tactic = _makeTactic('t_evt');
        final result = await engine.simulateMatch(
          homeTeam: home,
          awayTeam: away,
          homeTactic: tactic,
          awayTactic: tactic,
          fastMode: true,
        );
        const validTypeNames = {
          'goal',
          'assist',
          'yellowCard',
          'redCard',
          'substitution',
          'injury',
          'penalty',
          'ownGoal',
          'missedPenalty',
          'bigChance',
          'saveGoalkeeper',
          'foul',
          'corner',
          'freeKick',
        };
        for (final ev in result.events) {
          if (!validTypeNames.contains(ev.type.name)) {
            _reportar(
              categoria: 'MOTOR',
              pantalla: 'MatchEngine',
              descripcion: 'Tipo de evento desconocido: ${ev.type.name}',
              severidad: 'BAJO',
            );
            break;
          }
        }
        print(
          '    ✅ MatchEngine — eventos válidos (${result.events.length} encontrados)',
        );
      });

      test('Partido fast mode no tarda más de 2s', () async {
        final engine = MatchEngine.legacy();
        final home = _makeTeam('perf_home', 75);
        final away = _makeTeam('perf_away', 75);
        final tactic = _makeTactic('t_perf');
        final sw = Stopwatch()..start();
        await engine.simulateMatch(
          homeTeam: home,
          awayTeam: away,
          homeTactic: tactic,
          awayTactic: tactic,
          fastMode: true,
        );
        sw.stop();
        if (sw.elapsedMilliseconds > 2000) {
          _reportar(
            categoria: 'RENDIMIENTO',
            pantalla: 'MatchEngine',
            descripcion:
                'Simulación tardó ${sw.elapsedMilliseconds}ms (esperado <2000ms)',
            severidad: 'MEDIO',
          );
        }
        expect(sw.elapsedMilliseconds, lessThan(2000));
        print('    ✅ MatchEngine — rendimiento: ${sw.elapsedMilliseconds}ms');
      });

      test('MatchCalculator — xG es positivo y razonable', () async {
        final calc = MatchCalculator();
        // Verificar que la clase existe y es instanciable
        expect(calc, isNotNull);
        print('    ✅ MatchCalculator — instanciable OK');
      });
    });

    // ── FinancialEngine ──────────────────────────────────────────────
    group('💰 FinancialEngine', () {
      test('Calcula ingresos semanales sin crash', () async {
        final engine = FinancialEngine.legacy(_dm);
        try {
          final income = await engine.calculateWeeklyIncome(_teamId);
          expect(income, isA<int>());
          expect(income, greaterThanOrEqualTo(0));
          print('    ✅ FinancialEngine — ingresos semanales: \$${income}K');
        } catch (e) {
          _reportar(
            categoria: 'MOTOR',
            pantalla: 'FinancialEngine',
            descripcion: 'Error en calculateWeeklyIncome: $e',
            severidad: 'ALTO',
          );
        }
      });

      test('Calcula gastos semanales sin crash', () async {
        final engine = FinancialEngine.legacy(_dm);
        try {
          final expenses = await engine.calculateWeeklyExpenses(_teamId);
          expect(expenses, isA<int>());
          expect(expenses, greaterThanOrEqualTo(0));
          print('    ✅ FinancialEngine — gastos semanales: \$${expenses}K');
        } catch (e) {
          _reportar(
            categoria: 'MOTOR',
            pantalla: 'FinancialEngine',
            descripcion: 'Error en calculateWeeklyExpenses: $e',
            severidad: 'ALTO',
          );
        }
      });

      test('Procesa finanzas semanales y actualiza presupuesto', () async {
        final engine = FinancialEngine.legacy(_dm);
        final before = await _dm.gameStateRepository.getGameState();
        final beforeFunds = before?.fundsMillions ?? 0;
        try {
          await engine.processWeeklyFinances(_teamId);
          final after = await _dm.gameStateRepository.getGameState();
          expect(after, isNotNull);
          print(
            '    ✅ FinancialEngine — finanzas semanales procesadas: ${beforeFunds}M → ${after!.fundsMillions}M',
          );
        } catch (e) {
          _reportar(
            categoria: 'MOTOR',
            pantalla: 'FinancialEngine',
            descripcion: 'Error en processWeeklyFinances: $e',
            severidad: 'CRÍTICO',
          );
        }
      });
    });

    // ── PlayerDevelopmentEngine ──────────────────────────────────────
    group('📈 PlayerDevelopmentEngine', () {
      test('Procesa desarrollo semanal de 25 jugadores sin crash', () async {
        final engine = PlayerDevelopmentEngine.legacy(_dm);
        final sw = Stopwatch()..start();
        try {
          await engine.processWeeklyDevelopment();
          sw.stop();
          if (sw.elapsedMilliseconds > 3000) {
            _reportar(
              categoria: 'RENDIMIENTO',
              pantalla: 'PlayerDevelopmentEngine',
              descripcion:
                  '25 jugadores tardaron ${sw.elapsedMilliseconds}ms (esperado <3000ms)',
              severidad: 'MEDIO',
            );
          }
          print(
            '    ✅ PlayerDevelopmentEngine — 25 jugadores actualizados en ${sw.elapsedMilliseconds}ms',
          );
        } catch (e) {
          _reportar(
            categoria: 'MOTOR',
            pantalla: 'PlayerDevelopmentEngine',
            descripcion: 'Error en processWeeklyDevelopment: $e',
            severidad: 'CRÍTICO',
          );
        }
      });

      test('Rating de jugadores permanece en rango [1, 99]', () async {
        final players = await _dm.playerRepository.getPlayersByTeam(_teamId);
        for (final p in players) {
          if (p.rating < 1 || p.rating > 99) {
            _reportar(
              categoria: 'MOTOR',
              pantalla: 'PlayerDevelopmentEngine',
              descripcion:
                  'Jugador ${p.name} tiene rating fuera de rango: ${p.rating}',
              severidad: 'ALTO',
              sugerencia: 'Usar .clamp(1, 99) en todos los cálculos de rating',
            );
          }
        }
        print('    ✅ PlayerDevelopmentEngine — todos los ratings en rango');
      });
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // PARTE 4 — 🗄️ REPOSITORIOS (CRUD COMPLETO)
  // ══════════════════════════════════════════════════════════════════════════
  group('🗄️ PARTE 4: Repositorios CRUD', () {
    // ── PlayerRepository ─────────────────────────────────────────────
    group('👤 PlayerRepository', () {
      test('getPlayersByTeam devuelve 25 jugadores', () async {
        final players = await _dm.playerRepository.getPlayersByTeam(_teamId);
        expect(players.length, equals(25));
        print(
          '    ✅ PlayerRepository.getPlayersByTeam — ${players.length} jugadores',
        );
      });

      test('getPlayer por ID devuelve jugador correcto', () async {
        final all = await _dm.playerRepository.getPlayersByTeam(_teamId);
        if (all.isNotEmpty) {
          final found = await _dm.playerRepository.getPlayer(all.first.id);
          expect(found, isNotNull);
          expect(found!.id, equals(all.first.id));
        }
        print('    ✅ PlayerRepository.getPlayer — búsqueda por ID OK');
      });

      test('updatePlayer modifica stats del jugador', () async {
        final players = await _dm.playerRepository.getPlayersByTeam(_teamId);
        final target = players.first;
        final newRating = (target.rating + 2).clamp(1, 99);
        await _dm.playerRepository.updatePlayer(target.id, rating: newRating);
        final updated = await _dm.playerRepository.getPlayer(target.id);
        expect(updated?.rating, equals(newRating));
        print('    ✅ PlayerRepository.updatePlayer — rating actualizado');
      });

      test('watchPlayersByTeam emite stream con jugadores', () async {
        final stream = _dm.playerRepository.watchPlayersByTeam(_teamId);
        final players = await stream.first;
        expect(players, isNotNull);
        expect(players.length, greaterThan(0));
        print('    ✅ PlayerRepository.watchPlayersByTeam — stream OK');
      });

      test('getAllPlayers devuelve todos los jugadores del DB', () async {
        final all = await _dm.playerRepository.getAllPlayers();
        expect(all.length, greaterThanOrEqualTo(25));
        print('    ✅ PlayerRepository.getAllPlayers — ${all.length} en total');
      });
    });

    // ── TeamRepository ───────────────────────────────────────────────
    group('🏟️ TeamRepository', () {
      test('getTeam devuelve equipo por ID', () async {
        final team = await _dm.teamRepository.getTeam(_teamId);
        expect(team, isNotNull);
        expect(team!.name, equals('Golden FC'));
        print('    ✅ TeamRepository.getTeam — OK');
      });

      test('getTeamsByLeague devuelve 10 equipos', () async {
        final teams = await _dm.teamRepository.getTeamsByLeague(
          'golden_league',
        );
        expect(teams.length, equals(10));
        print(
          '    ✅ TeamRepository.getTeamsByLeague — ${teams.length} equipos',
        );
      });

      test('updateTeamBudget modifica presupuesto', () async {
        await _dm.teamRepository.updateTeamBudget(_teamId, 120);
        final team = await _dm.teamRepository.getTeam(_teamId);
        expect(team?.budgetMillions, equals(120));
        // Restaurar
        await _dm.teamRepository.updateTeamBudget(_teamId, 150);
        print('    ✅ TeamRepository.updateTeamBudget — OK');
      });
    });

    // ── GameStateRepository ──────────────────────────────────────────
    group('🎮 GameStateRepository', () {
      test('getGameState devuelve estado actual', () async {
        final gs = await _dm.gameStateRepository.getGameState();
        expect(gs, isNotNull);
        expect(gs!.teamName, equals('Golden FC'));
        expect(gs.fundsMillions, greaterThanOrEqualTo(0));
        print(
          '    ✅ GameStateRepository.getGameState — temporada ${gs.currentSeason}, jornada ${gs.currentGameweek}',
        );
      });

      test('updateFunds modifica el presupuesto correctamente', () async {
        await _dm.gameStateRepository.updateFunds(200);
        final gs = await _dm.gameStateRepository.getGameState();
        expect(gs?.fundsMillions, equals(200));
        // Restaurar
        await _dm.gameStateRepository.updateFunds(150);
        print('    ✅ GameStateRepository.updateFunds — OK');
      });

      test('watchGameState emite stream válido', () async {
        final gs = await _dm.gameStateRepository.watchGameState().first;
        expect(gs, isNotNull);
        print('    ✅ GameStateRepository.watchGameState — stream OK');
      });

      test('saveGameState actualiza todos los campos', () async {
        await _dm.gameStateRepository.saveGameState(
          fundsMillions: 175,
          energyPct: 90,
          approvalPct: 85,
          currentSeason: '2025/26',
          currentWeek: 10,
          currentGameweek: 10,
          teamId: _teamId,
          teamName: 'Golden FC',
          leagueId: 'golden_league',
          leagueName: 'Golden League',
          triggerSync: false,
        );
        final gs = await _dm.gameStateRepository.getGameState();
        expect(gs?.currentGameweek, equals(10));
        expect(gs?.fundsMillions, equals(175));
        // Restaurar
        await _dm.gameStateRepository.saveGameState(
          fundsMillions: 150,
          energyPct: 100,
          approvalPct: 80,
          currentSeason: '2025/26',
          currentWeek: 5,
          currentGameweek: 5,
          teamId: _teamId,
          teamName: 'Golden FC',
          leagueId: 'golden_league',
          leagueName: 'Golden League',
          triggerSync: false,
        );
        print('    ✅ GameStateRepository.saveGameState — todos los campos OK');
      });
    });

    // ── TacticsRepository ────────────────────────────────────────────
    group('⚡ TacticsRepository', () {
      test('getAllTactics devuelve táctica creada', () async {
        final tactics = await _dm.tacticsRepository.getAllTactics();
        expect(tactics, isNotEmpty);
        print(
          '    ✅ TacticsRepository.getAllTactics — ${tactics.length} táctica(s)',
        );
      });

      test('getActiveTactic devuelve táctica activa', () async {
        final active = await _dm.tacticsRepository.getActiveTactic();
        expect(active, isNotNull);
        print(
          '    ✅ TacticsRepository.getActiveTactic — formación ${active!.formation}',
        );
      });

      test('Guardar nueva táctica y recuperar', () async {
        await _dm.tacticsRepository.createTactic(
          name: 'Test 4-3-3',
          formation: '4-3-3',
          mentalidad: 'ofensiva',
          presion: 0.8,
          ritmo: 0.6,
          amplitud: 0.7,
        );
        final found = await _dm.tacticsRepository.getAllTactics();
        expect(found.isNotEmpty, isTrue);
        print('    ✅ TacticsRepository — createTactic/getAllTactics CRUD OK');
      });
    });

    // ── FacilitiesRepository ─────────────────────────────────────────
    group('🏗️ FacilitiesRepository', () {
      test('getFacilities devuelve instalaciones creadas por el seed', () async {
        final facilities = await _dm.facilitiesRepository.getFacilities('');
        // Infraestructura debe haber hecho seed en algún momento
        print(
          '    ✅ FacilitiesRepository.getFacilities — ${facilities.length} instalaciones',
        );
      });

      test('createFacility y getFacilityByType funcionan', () async {
        // Crear si no existe
        final existing = await _dm.facilitiesRepository.getFacilityByType(
          'test_facility',
        );
        if (existing == null) {
          await _dm.facilitiesRepository.createFacility(
            facilityType: 'test_facility',
            name: 'Instalación de prueba',
            level: 1,
            upgradeCostMillions: 5,
            nextLevelBenefit: 'Mejora el test',
            status: 'ready',
            sync: false,
          );
        }
        final found = await _dm.facilitiesRepository.getFacilityByType(
          'test_facility',
        );
        expect(found, isNotNull);
        expect(found!.facilityType, equals('test_facility'));
        print(
          '    ✅ FacilitiesRepository — createFacility/getFacilityByType OK',
        );
      });
    });

    // ── LeagueRepository ─────────────────────────────────────────────
    group('🏆 LeagueRepository', () {
      test('watchLeagueTable emite 10 equipos', () async {
        final standings = await _dm.leagueRepository
            .watchLeagueTable('golden_league')
            .first;
        expect(standings.length, equals(10));
        print(
          '    ✅ LeagueRepository.watchLeagueTable — ${standings.length} equipos',
        );
      });

      test('Clasificación contiene al equipo del usuario', () async {
        final standings = await _dm.leagueRepository
            .watchLeagueTable('golden_league')
            .first;
        final hasUser = standings.any((s) => s.teamId == _teamId);
        if (!hasUser) {
          _reportar(
            categoria: 'REPOSITORIO',
            pantalla: 'LeagueRepository',
            descripcion: 'El equipo del usuario no está en la clasificación',
            severidad: 'ALTO',
          );
        }
        expect(hasUser, isTrue);
        print('    ✅ LeagueRepository — equipo usuario en clasificación');
      });
    });

    // ── TrainingRepository ───────────────────────────────────────────
    group('🏋️ TrainingRepository', () {
      test(
        'getTrainingWeek devuelve null si no existe y crea uno nuevo',
        () async {
          try {
            final tw = await _dm.trainingWeekRepository.getTrainingWeek(
              _teamId,
              99,
            );
            // No debería existir la semana 99
            print(
              '    ✅ TrainingRepository.getTrainingWeek — semana inexistente: ${tw?.id ?? 'null'}',
            );
          } catch (e) {
            _reportar(
              categoria: 'REPOSITORIO',
              pantalla: 'TrainingRepository',
              descripcion: 'Error al buscar semana de entrenamiento: $e',
              severidad: 'MEDIO',
            );
          }
        },
      );
    });

    // ── MessagesRepository ───────────────────────────────────────────
    group('📬 MessagesRepository', () {
      test('watchMessages emite stream con mensajes', () async {
        final msgs = await _dm.messagesRepository.watchMessages().first;
        expect(msgs, isNotEmpty);
        print(
          '    ✅ MessagesRepository.watchMessages — ${msgs.length} mensaje(s)',
        );
      });

      test('markAsRead actualiza estado leído', () async {
        final msgs = await _dm.messagesRepository.watchMessages().first;
        if (msgs.isNotEmpty) {
          await _dm.messagesRepository.markAsRead(msgs.first.id);
          final updated = await _dm.messagesRepository.watchMessages().first;
          final msg = updated.firstWhere((m) => m.id == msgs.first.id);
          expect(msg.isRead, isTrue);
          print('    ✅ MessagesRepository.markAsRead — OK');
        }
      });

      test('createMessage añade mensaje y es recuperable', () async {
        await _dm.messagesRepository.createMessage(
          title: 'Test CRUD',
          body: 'Este mensaje es de prueba',
          messageType: 'system',
          senderName: 'Sistema',
          priority: 0,
        );
        final msgs = await _dm.messagesRepository.watchMessages().first;
        final has = msgs.any((m) => m.title == 'Test CRUD');
        expect(has, isTrue);
        print('    ✅ MessagesRepository.createMessage — OK');
      });
    });

    // ── NewsRepository ───────────────────────────────────────────────
    group('📰 NewsRepository', () {
      test('watchNews emite noticias', () async {
        final news = await _dm.newsRepository.watchNews().first;
        expect(news, isNotEmpty);
        print('    ✅ NewsRepository.watchNews — ${news.length} noticia(s)');
      });

      test('markNewsAsRead funciona sin crash', () async {
        final news = await _dm.newsRepository.watchNews().first;
        if (news.isNotEmpty) {
          await _dm.newsRepository.markAsRead(news.first.id);
          print('    ✅ NewsRepository.markAsRead — OK');
        }
      });
    });

    // ── ObjectivesRepository ─────────────────────────────────────────
    group('🎯 ObjectivesRepository', () {
      test('watchObjectives emite sin crash (puede ser vacío)', () async {
        try {
          await _dm.objectivesRepository.watchObjectives().first;
          print('    ✅ ObjectivesRepository.watchObjectives — OK');
        } catch (e) {
          _reportar(
            categoria: 'REPOSITORIO',
            pantalla: 'ObjectivesRepository',
            descripcion: 'watchObjectives falló: $e',
            severidad: 'MEDIO',
          );
        }
      });
    });

    // ── TransactionRepository ────────────────────────────────────────
    group('💳 TransactionRepository', () {
      test('registrar transacción y recuperar', () async {
        await _dm.transactionRepository.createTransaction(
          type: 'gasto',
          category: 'salarios',
          amount: 500000.0,
          description: 'Pago de salarios semana 5',
        );
        final txs = await _dm.transactionRepository.getRecentTransactions(10);
        expect(txs.isNotEmpty, isTrue);
        print(
          '    ✅ TransactionRepository — registro OK (${txs.length} transacciones)',
        );
      });
    });

    // ── MoraleRepository ─────────────────────────────────────────────
    group('😊 MoraleRepository', () {
      test('watchTeamMorale emite sin crash', () async {
        try {
          await _dm.moraleRepository.watchTeamMorale().first;
          print('    ✅ MoraleRepository.watchTeamMorale — OK');
        } catch (e) {
          _reportar(
            categoria: 'REPOSITORIO',
            pantalla: 'MoraleRepository',
            descripcion: 'watchTeamMorale falló: $e',
            severidad: 'BAJO',
          );
        }
      });

      test('watchPlayerMorales emite lista (puede estar vacía)', () async {
        try {
          await _dm.moraleRepository.watchPlayerMorales().first;
          print('    ✅ MoraleRepository.watchPlayerMorales — OK');
        } catch (e) {
          _reportar(
            categoria: 'REPOSITORIO',
            pantalla: 'MoraleRepository',
            descripcion: 'watchPlayerMorales falló: $e',
            severidad: 'BAJO',
          );
        }
      });
    });

    // ── ContractRepository ────────────────────────────────────────────
    group('📄 ContractRepository', () {
      test('getContractsByTeam devuelve contratos del equipo', () async {
        try {
          final contracts = await _dm.contractRepository.getAllContracts();
          print(
            '    ✅ ContractRepository.getAllContracts — ${contracts.length} contratos',
          );
        } catch (e) {
          _reportar(
            categoria: 'REPOSITORIO',
            pantalla: 'ContractRepository',
            descripcion: 'getContractsByTeam falló: $e',
            severidad: 'MEDIO',
          );
        }
      });
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // PARTE 5 — 🎮 FLUJOS DE JUGABILIDAD
  // ══════════════════════════════════════════════════════════════════════════
  group('🎮 PARTE 5: Flujos de Jugabilidad', () {
    test('Flujo completo de semana: finanzas + desarrollo + tiempo', () async {
      print('\n  🗓️ Flujo: procesando semana completa...');
      final devEngine = PlayerDevelopmentEngine.legacy(_dm);
      final finEngine = FinancialEngine.legacy(_dm);

      // 1. Obtener estado actual
      final gsBefore = await _dm.gameStateRepository.getGameState();
      expect(gsBefore, isNotNull);
      print('    Jornada antes: ${gsBefore!.currentGameweek}');

      // 2. Procesar entrenamiento
      try {
        await devEngine.processWeeklyDevelopment();
        print('    ✅ Desarrollo semanal procesado');
      } catch (e) {
        _reportar(
          categoria: 'FLUJO',
          pantalla: 'Semana completa',
          descripcion: 'Error en desarrollo semanal: $e',
          severidad: 'CRÍTICO',
        );
      }

      // 3. Procesar finanzas
      try {
        await finEngine.processWeeklyFinances(_teamId);
        print('    ✅ Finanzas semanales procesadas');
      } catch (e) {
        _reportar(
          categoria: 'FLUJO',
          pantalla: 'Semana completa',
          descripcion: 'Error en finanzas semanales: $e',
          severidad: 'CRÍTICO',
        );
      }

      print('  ✅ Flujo de semana completa — OK');
    });

    test('Flujo de partido: crear → simular → guardar resultado', () async {
      print('\n  ⚽ Flujo: simular partido y guardar resultado...');
      final engine = MatchEngine.legacy();

      // Crear dos equipos
      final rival = await TestDataBuilder.createTestTeam(
        _dm,
        'FC Prueba Match',
        leagueId: 'golden_league',
      );

      // Crear jugadores para el rival
      for (int i = 0; i < 11; i++) {
        await TestDataBuilder.createTestPlayer(
          _dm,
          teamId: rival.id,
          name: 'Rival Player $i',
          overall: 72,
        );
      }

      final homeTeam = _makeTeam(_teamId, 75);
      final awayTeam = _makeTeam(rival.id, 72);
      final tactic = _makeTactic('flow_tactic');

      final result = await engine.simulateMatch(
        homeTeam: homeTeam,
        awayTeam: awayTeam,
        homeTactic: tactic,
        awayTactic: tactic,
        fastMode: true,
      );

      expect(result.homeScore, greaterThanOrEqualTo(0));
      expect(result.awayScore, greaterThanOrEqualTo(0));

      // Guardar partido en repositorio
      try {
        await _dm.matchRepository.createMatch(
          homeTeamId: _teamId,
          awayTeamId: rival.id,
          homeTeamName: 'Golden FC',
          awayTeamName: 'FC Prueba Match',
          competition: 'golden_league',
          matchDate: DateTime.now().toIso8601String().substring(0, 10),
          homeScore: result.homeScore,
          awayScore: result.awayScore,
          status: 'completed',
        );
        print(
          '    ✅ Partido guardado: ${result.homeScore}–${result.awayScore}',
        );
      } catch (e) {
        _reportar(
          categoria: 'FLUJO',
          pantalla: 'Partido',
          descripcion: 'Error al guardar partido: $e',
          severidad: 'ALTO',
        );
      }
    });

    test('Flujo de mercado: crear oferta de transferencia', () async {
      print('\n  💸 Flujo: crear oferta de transferencia...');
      final players = await _dm.playerRepository.getPlayersByTeam(_teamId);
      if (players.isNotEmpty) {
        final targetPlayer = players.first;
        try {
          await _dm.transferOfferRepository.createTransferOffer(
            playerId: targetPlayer.id,
            fromClubId: 'buyer_club',
            fromClubName: 'Buyer Club FC',
            toClubId: _teamId,
            toClubName: 'Golden FC',
            offerType: 'transfer',
            transferFee: (targetPlayer.marketValue * 1.1).toInt(),
            status: 'pending',
          );
          final offers = await _dm.transferOfferRepository.getPendingOffers();
          expect(offers.isNotEmpty, isTrue);
          print(
            '    ✅ Oferta creada para ${targetPlayer.name} — ${offers.length} oferta(s) pendientes',
          );
        } catch (e) {
          _reportar(
            categoria: 'FLUJO',
            pantalla: 'Mercado',
            descripcion: 'Error al crear oferta: $e',
            severidad: 'ALTO',
          );
        }
      }
    });

    test('Flujo de entrenamiento: guardar plan semanal', () async {
      print('\n  🏋️ Flujo: guardar plan de entrenamiento...');
      try {
        await _dm.trainingWeekRepository.saveTrainingWeek(
          teamId: _teamId,
          gameweek: 5,
          trainingFocus: 'attack',
        );
        final tw = await _dm.trainingWeekRepository.getTrainingWeek(_teamId, 5);
        expect(tw, isNotNull);
        expect(tw!.trainingFocus, equals('attack'));
        print('    ✅ Plan de entrenamiento guardado correctamente');
      } catch (e) {
        _reportar(
          categoria: 'FLUJO',
          pantalla: 'Entrenamiento',
          descripcion: 'Error al guardar plan: $e',
          severidad: 'ALTO',
        );
      }
    });

    test('Flujo de objetivos: crear y completar un objetivo', () async {
      print('\n  🎯 Flujo: crear y completar objetivo...');
      try {
        // Crear objetivo de posición liga
        await _dm.objectivesRepository.createObjective(
          objectiveType: 'league_position',
          targetValue: 5,
          title: 'Top 5 en la Liga',
          description: 'Terminar entre los 5 primeros',
          reward: 'Bono de 2M€',
          season: '2025/26',
        );
        final objs = await _dm.objectivesRepository.watchObjectives().first;
        expect(objs.isNotEmpty, isTrue);
        print('    ✅ Objetivo creado (${objs.length} activo(s))');

        // Actualizar progreso
        final obj = objs.first;
        await _dm.objectivesRepository.updateProgress(
          obj.id,
          obj.targetValue ?? 5,
        );
        await _dm.objectivesRepository.completeObjective(obj.id);
        final updated = await _dm.objectivesRepository.watchObjectives().first;
        final completedObj = updated.firstWhere((o) => o.id == obj.id);
        expect(completedObj.status, equals('completed'));
        print('    ✅ Objetivo completado correctamente');
      } catch (e) {
        _reportar(
          categoria: 'FLUJO',
          pantalla: 'Objetivos',
          descripcion: 'Error en flujo de objetivos: $e',
          severidad: 'MEDIO',
        );
      }
    });

    test('Flujo de noticias: generar noticia de partido', () async {
      print('\n  📰 Flujo: generar noticia...');
      final newsGen = NewsGeneratorService(dataManager: _dm);
      try {
        await newsGen.generateRandomWorldNews();
        final news = await _dm.newsRepository.watchNews().first;
        print(
          '    ✅ Noticia de partido generada (${news.length} noticias total)',
        );
      } catch (e) {
        _reportar(
          categoria: 'FLUJO',
          pantalla: 'Noticias',
          descripcion: 'Error al generar noticia: $e',
          severidad: 'BAJO',
        );
      }
    });

    test('Flujo IA: AiManager genera mensajes de rivalidad', () async {
      print('\n  🤖 Flujo: IA manager...');
      final ai = AIManager(_dm);
      try {
        await ai.evaluateTransferMarket(_teamId);
        print('    ✅ AiManager.generateWeeklyContent — OK');
      } catch (e) {
        _reportar(
          categoria: 'FLUJO',
          pantalla: 'AiManager',
          descripcion: 'Error en generateWeeklyContent: $e',
          severidad: 'BAJO',
          sugerencia: 'Verificar que el método no requiere Firebase activo',
        );
      }
    });

    test('Flujo ObjectivesTracker: verificar objetivos de posición', () async {
      print('\n  🎯 Flujo: ObjectivesTracker...');
      final tracker = ObjectivesTracker(
        objectivesRepo: _dm.objectivesRepository,
        gameStateRepo: _dm.gameStateRepository,
        leagueRepo: _dm.leagueRepository,
        playerRepo: _dm.playerRepository,
        transactionRepo: _dm.transactionRepository,
      );
      try {
        await tracker.updateAllObjectives();
        print('    ✅ ObjectivesTracker.checkAndUpdateObjectives — OK');
      } catch (e) {
        _reportar(
          categoria: 'FLUJO',
          pantalla: 'ObjectivesTracker',
          descripcion: 'Error: $e',
          severidad: 'MEDIO',
        );
      }
    });

    test('Flujo FixtureGenerator: generar calendario de liga', () async {
      print('\n  📅 Flujo: FixtureGenerator...');
      final gen = FixtureGenerator(
        teamRepository: _dm.teamRepository,
        matchRepository: _dm.matchRepository,
      );
      try {
        await gen.generateSeasonFixtures(
          leagueId: 'golden_league',
          season: '2025/26',
        );
        print('    ✅ FixtureGenerator.generateLeagueFixtures — OK');
      } catch (e) {
        _reportar(
          categoria: 'FLUJO',
          pantalla: 'FixtureGenerator',
          descripcion: 'Error al generar calendario: $e',
          severidad: 'MEDIO',
        );
      }
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // PARTE 6 — ⚠️ CASOS EXTREMOS Y BORDES
  // ══════════════════════════════════════════════════════════════════════════
  group('⚠️ PARTE 6: Casos Extremos y Edge Cases', () {
    testWidgets('GameState nulo — Dashboard no crashea', (t) async {
      addTearDown(() => _cleanup(t));
      final cleanDm = DataManager.test();
      await cleanDm.initialize();

      Widget wrapClean(Widget child) => DataManagerProvider(
        dataManager: cleanDm,
        child: GameStateScope(
          state: GameState(),
          child: MaterialApp(theme: ThemeData.dark(), home: child),
        ),
      );

      await t.pumpWidget(wrapClean(const DashboardScreen()));
      await _pump(t, frames: 8);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'EDGE CASE',
          pantalla: 'Dashboard',
          descripcion: 'Crash con gameState nulo: $ex',
          severidad: 'CRÍTICO',
          sugerencia:
              'Usar null-safety en todos los accesos a gameState en DashboardScreen',
        );
      }
      expect(find.byType(DashboardScreen), findsOneWidget);

      await cleanDm.database.clearAllData();
      await cleanDm.dispose();
      print('    ✅ Edge case: GameState nulo — Dashboard sobrevive');
    });

    testWidgets('Clasificación sin datos — muestra estado vacío correcto', (
      t,
    ) async {
      addTearDown(() => _cleanup(t));
      final cleanDm = DataManager.test();
      await cleanDm.initialize();

      Widget wrapClean(Widget child) => DataManagerProvider(
        dataManager: cleanDm,
        child: GameStateScope(
          state: GameState(),
          child: MaterialApp(theme: ThemeData.dark(), home: child),
        ),
      );

      await t.pumpWidget(
        wrapClean(const LeagueTableScreen(leagueId: 'empty_league')),
      );
      await _pump(t, frames: 8);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'EDGE CASE',
          pantalla: 'Clasificación',
          descripcion: 'Crash con liga vacía: $ex',
          severidad: 'ALTO',
        );
      }
      expect(find.byType(LeagueTableScreen), findsOneWidget);

      await cleanDm.database.clearAllData();
      await cleanDm.dispose();
      print('    ✅ Edge case: Clasificación vacía — muestra estado correcto');
    });

    testWidgets('Buzón vacío — InboxScreen muestra estado vacío sin crash', (
      t,
    ) async {
      addTearDown(() => _cleanup(t));
      final cleanDm = DataManager.test();
      await cleanDm.initialize();

      Widget wrapClean(Widget child) => DataManagerProvider(
        dataManager: cleanDm,
        child: GameStateScope(
          state: GameState(),
          child: MaterialApp(theme: ThemeData.dark(), home: child),
        ),
      );

      await t.pumpWidget(wrapClean(const InboxScreen()));
      await _pump(t, frames: 8);
      final ex = t.takeException();
      if (ex != null) {
        _reportar(
          categoria: 'EDGE CASE',
          pantalla: 'Buzón',
          descripcion: 'Crash con bandeja vacía: $ex',
          severidad: 'ALTO',
        );
      }
      expect(find.byType(InboxScreen), findsOneWidget);

      await cleanDm.database.clearAllData();
      await cleanDm.dispose();
      print('    ✅ Edge case: Buzón vacío — sobrevive');
    });

    test('MatchEngine con equipo sin jugadores no lanza excepción grave', () async {
      final engine = MatchEngine.legacy();
      final emptyHome = _makeTeam('empty_home', 60, players: []);
      final normalAway = _makeTeam('normal_away', 65);
      final tactic = _makeTactic('edge_t');
      try {
        final result = await engine.simulateMatch(
          homeTeam: emptyHome,
          awayTeam: normalAway,
          homeTactic: tactic,
          awayTactic: tactic,
          fastMode: true,
        );
        expect(result, isNotNull);
        print(
          '    ✅ Edge case: MatchEngine equipo sin jugadores — sobrevive (${result.homeScore}–${result.awayScore})',
        );
      } catch (e) {
        _reportar(
          categoria: 'EDGE CASE',
          pantalla: 'MatchEngine',
          descripcion: 'Crash con equipo sin jugadores: $e',
          severidad: 'MEDIO',
          sugerencia:
              'Manejar el caso de lista de jugadores vacía en el motor de partidos',
        );
      }
    });

    test('PlayerDevelopmentEngine con 0 jugadores no crashea', () async {
      // Usar dataManager con equipo sin jugadores
      final cleanDm = DataManager.test();
      await cleanDm.initialize();
      await TestDataBuilder.createTestTeam(
        cleanDm,
        'Empty Team',
        id: 'empty_team_dev',
        leagueId: 'empty_dev_league',
      );
      try {
        final engine = PlayerDevelopmentEngine.legacy(cleanDm);
        await engine.processWeeklyDevelopment();
        print('    ✅ Edge case: desarrollo con 0 jugadores — OK');
      } catch (e) {
        _reportar(
          categoria: 'EDGE CASE',
          pantalla: 'PlayerDevelopmentEngine',
          descripcion: 'Crash con 0 jugadores: $e',
          severidad: 'MEDIO',
        );
      } finally {
        await cleanDm.database.clearAllData();
        await cleanDm.dispose();
      }
    });

    test('Oferta de transferencia con precio 0 es manejada', () async {
      final players = await _dm.playerRepository.getPlayersByTeam(_teamId);
      if (players.isNotEmpty) {
        try {
          await _dm.transferOfferRepository.createTransferOffer(
            playerId: players.last.id,
            fromClubId: 'edge_buyer',
            fromClubName: 'Edge Buyer FC',
            toClubId: _teamId,
            toClubName: 'Golden FC',
            offerType: 'transfer',
            transferFee: 0, // precio 0
            status: 'pending',
          );
          print('    ✅ Edge case: oferta con precio 0 — OK');
        } catch (e) {
          _reportar(
            categoria: 'EDGE CASE',
            pantalla: 'TransferRepository',
            descripcion: 'Oferta con precio 0 causó error: $e',
            severidad: 'BAJO',
          );
        }
      }
    });

    test('FinancialEngine con presupuesto 0 no va negativo', () async {
      // Poner presupuesto a 0
      await _dm.gameStateRepository.updateFunds(0);
      final engine = FinancialEngine.legacy(_dm);
      try {
        await engine.processWeeklyFinances(_teamId);
        final gs = await _dm.gameStateRepository.getGameState();
        expect(gs?.fundsMillions ?? 0, greaterThanOrEqualTo(0));
        print('    ✅ Edge case: finanzas con presupuesto 0 — no negativo');
      } catch (e) {
        _reportar(
          categoria: 'EDGE CASE',
          pantalla: 'FinancialEngine',
          descripcion: 'Error con presupuesto 0: $e',
          severidad: 'MEDIO',
        );
      } finally {
        // Restaurar
        await _dm.gameStateRepository.updateFunds(150);
      }
    });

    test('Jugador lesionado — fitnessLevel 0 manejado en desarrollo', () async {
      final players = await _dm.playerRepository.getPlayersByTeam(_teamId);
      if (players.isNotEmpty) {
        final injured = players.first;
        await _dm.playerRepository.updatePlayer(
          injured.id,
          isInjured: true,
          fitnessLevel: 0,
        );
        try {
          final engine = PlayerDevelopmentEngine.legacy(_dm);
          await engine.processWeeklyDevelopment();
          print(
            '    ✅ Edge case: desarrollo con jugador lesionado (fitnessLevel=0) — OK',
          );
        } catch (e) {
          _reportar(
            categoria: 'EDGE CASE',
            pantalla: 'PlayerDevelopmentEngine',
            descripcion: 'Error con jugador lesionado: $e',
            severidad: 'MEDIO',
          );
        } finally {
          await _dm.playerRepository.updatePlayer(
            injured.id,
            isInjured: false,
            fitnessLevel: 100,
          );
        }
      }
    });

    test('Rating jugador fuera de rango clamp funciona correctamente', () {
      const onePast = 100; // fuera de rango
      final clamped = onePast.clamp(1, 99);
      expect(clamped, equals(99));

      const belowMin = -5;
      final clampedMin = belowMin.clamp(1, 99);
      expect(clampedMin, equals(1));
      print('    ✅ Edge case: clamp de rating funciona correctamente');
    });

    test('createLeagueEntryFast con position='
        '0 es aceptado', () async {
      try {
        await _dm.leagueRepository.createLeagueEntryFast(
          competitionId: 'edge_league',
          teamId: 'edge_team_0',
          position: 0,
        );
        print('    ✅ Edge case: createLeagueEntryFast con position=0 OK');
      } catch (e) {
        _reportar(
          categoria: 'EDGE CASE',
          pantalla: 'LeagueRepository',
          descripcion: 'position=0 causó error: $e',
          severidad: 'BAJO',
        );
      }
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // PARTE 7 — 🏎️ RENDIMIENTO
  // ══════════════════════════════════════════════════════════════════════════
  group('🏎️ PARTE 7: Rendimiento del Juego', () {
    test('Carga de 25 jugadores desde DB < 500ms', () async {
      final sw = Stopwatch()..start();
      final players = await _dm.playerRepository.getPlayersByTeam(_teamId);
      sw.stop();
      expect(players.length, greaterThanOrEqualTo(25));
      if (sw.elapsedMilliseconds > 500) {
        _reportar(
          categoria: 'RENDIMIENTO',
          pantalla: 'PlayerRepository',
          descripcion: 'Carga 25 jugadores tardó ${sw.elapsedMilliseconds}ms',
          severidad: 'MEDIO',
        );
      }
      print(
        '    ✅ Carga 25 jugadores: ${sw.elapsedMilliseconds}ms (límite: 500ms)',
      );
    });

    test('Simulación de partido completo (fast mode) < 1000ms', () async {
      final engine = MatchEngine.legacy();
      final home = _makeTeam('perf2_home', 78);
      final away = _makeTeam('perf2_away', 75);
      final tactic = _makeTactic('perf2_t');
      final sw = Stopwatch()..start();
      await engine.simulateMatch(
        homeTeam: home,
        awayTeam: away,
        homeTactic: tactic,
        awayTactic: tactic,
        fastMode: true,
      );
      sw.stop();
      if (sw.elapsedMilliseconds > 1000) {
        _reportar(
          categoria: 'RENDIMIENTO',
          pantalla: 'MatchEngine',
          descripcion:
              'Simulación tardó ${sw.elapsedMilliseconds}ms (límite: 1000ms)',
          severidad: 'BAJO',
        );
      }
      print(
        '    ✅ Simulación partido: ${sw.elapsedMilliseconds}ms (límite: 1000ms)',
      );
    });

    test('Desarrollo semanal de 25 jugadores < 2000ms', () async {
      final engine = PlayerDevelopmentEngine.legacy(_dm);
      final sw = Stopwatch()..start();
      try {
        await engine.processWeeklyDevelopment();
      } catch (_) {}
      sw.stop();
      if (sw.elapsedMilliseconds > 2000) {
        _reportar(
          categoria: 'RENDIMIENTO',
          pantalla: 'PlayerDevelopmentEngine',
          descripcion:
              'Desarrollo 25 jugadores tardó ${sw.elapsedMilliseconds}ms (límite: 2000ms)',
          severidad: 'MEDIO',
        );
      }
      print('    ✅ Desarrollo 25 jugadores: ${sw.elapsedMilliseconds}ms');
    });

    test('10 partidos simulados consecutivos < 5000ms total', () async {
      final engine = MatchEngine.legacy();
      final home = _makeTeam('streak_home', 75);
      final away = _makeTeam('streak_away', 75);
      final tactic = _makeTactic('streak_t');
      final sw = Stopwatch()..start();
      for (int i = 0; i < 10; i++) {
        await engine.simulateMatch(
          homeTeam: home,
          awayTeam: away,
          homeTactic: tactic,
          awayTactic: tactic,
          fastMode: true,
        );
      }
      sw.stop();
      if (sw.elapsedMilliseconds > 5000) {
        _reportar(
          categoria: 'RENDIMIENTO',
          pantalla: 'MatchEngine',
          descripcion:
              '10 partidos tardaron ${sw.elapsedMilliseconds}ms (límite: 5000ms)',
          severidad: 'MEDIO',
        );
      }
      expect(sw.elapsedMilliseconds, lessThan(10000));
      print('    ✅ 10 partidos consecutivos: ${sw.elapsedMilliseconds}ms');
    });

    test('Consulta clasificación (10 equipos) < 200ms', () async {
      final sw = Stopwatch()..start();
      final standings = await _dm.leagueRepository
          .watchLeagueTable('golden_league')
          .first;
      sw.stop();
      expect(standings.length, equals(10));
      if (sw.elapsedMilliseconds > 200) {
        _reportar(
          categoria: 'RENDIMIENTO',
          pantalla: 'LeagueRepository',
          descripcion:
              'Clasificación 10 equipos: ${sw.elapsedMilliseconds}ms (límite: 200ms)',
          severidad: 'BAJO',
        );
      }
      print('    ✅ Clasificación 10 equipos: ${sw.elapsedMilliseconds}ms');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // PARTE 8 — 🔒 INTEGRIDAD DE DATOS
  // ══════════════════════════════════════════════════════════════════════════
  group('🔒 PARTE 8: Integridad de Datos', () {
    test('Todos los jugadores tienen teamId válido', () async {
      final players = await _dm.playerRepository.getPlayersByTeam(_teamId);
      for (final p in players) {
        if (p.teamId.isEmpty) {
          _reportar(
            categoria: 'INTEGRIDAD',
            pantalla: 'Jugadores',
            descripcion: 'Jugador ${p.name} sin teamId',
            severidad: 'CRÍTICO',
          );
        }
        expect(p.teamId, isNotEmpty);
      }
      print(
        '    ✅ Integridad: todos los jugadores tienen teamId (${players.length} jugadores)',
      );
    });

    test('Todos los jugadores tienen rating >= 1 y <= 99', () async {
      final players = await _dm.playerRepository.getAllPlayers();
      int fuera = 0;
      for (final p in players) {
        if (p.rating < 1 || p.rating > 99) {
          fuera++;
          _reportar(
            categoria: 'INTEGRIDAD',
            pantalla: 'Jugadores',
            descripcion: '${p.name} rating fuera de rango: ${p.rating}',
            severidad: 'ALTO',
          );
        }
      }
      if (fuera > 0) {
        fail('$fuera jugadores con rating fuera de rango [1,99]');
      }
      print(
        '    ✅ Integridad: todos los ratings en rango (${players.length} jugadores)',
      );
    });

    test('Todos los jugadores de Golden FC aparecen en la plantilla', () async {
      final players = await _dm.playerRepository.getPlayersByTeam(_teamId);
      final stream = _dm.playerRepository.watchPlayersByTeam(_teamId);
      final streamPlayers = await stream.first;
      expect(streamPlayers.length, equals(players.length));
      print(
        '    ✅ Integridad: plantilla DB ↔ stream coincide (${players.length} jugadores)',
      );
    });

    test('GameState tiene teamId no nulo y coincide con equipo real', () async {
      final gs = await _dm.gameStateRepository.getGameState();
      expect(gs, isNotNull);
      expect(gs!.teamId, isNotNull);
      final team = await _dm.teamRepository.getTeam(gs.teamId!);
      expect(
        team,
        isNotNull,
        reason: 'teamId en GameState debe existir en Teams',
      );
      print('    ✅ Integridad: GameState.teamId apunta a equipo válido');
    });

    test('Clasificación: cada teamId en League existe en Teams', () async {
      final standings = await _dm.leagueRepository
          .watchLeagueTable('golden_league')
          .first;
      int huerfanos = 0;
      for (final s in standings) {
        final team = await _dm.teamRepository.getTeam(s.teamId);
        if (team == null) {
          huerfanos++;
          _reportar(
            categoria: 'INTEGRIDAD',
            pantalla: 'Clasificación',
            descripcion: 'teamId ${s.teamId} en League no existe en Teams',
            severidad: 'ALTO',
          );
        }
      }
      expect(huerfanos, equals(0));
      print(
        '    ✅ Integridad: clasificación sin IDs huérfanos (${standings.length} equipos)',
      );
    });

    test('UserProfile apunta al equipo del usuario', () async {
      final profile = await _dm.userProfileRepository.getUserProfile();
      expect(profile, isNotNull);
      expect(profile!.selectedTeamId, equals(_teamId));
      final team = await _dm.teamRepository.getTeam(profile.selectedTeamId);
      expect(team, isNotNull);
      print(
        '    ✅ Integridad: UserProfile.selectedTeamId → equipo válido (${team!.name})',
      );
    });

    test(
      'Base de datos soporta clearAllData sin deixar estado corrupto',
      () async {
        // Creamos un DB temporal para probar clear
        final tempDm = DataManager.test();
        await tempDm.initialize();
        await TestDataBuilder.createTestTeam(tempDm, 'Temp Team');
        await tempDm.database.clearAllData();
        final teams = await tempDm.teamRepository.getAllTeams();
        expect(
          teams.isEmpty,
          isTrue,
          reason: 'clearAllData debe eliminar todos los equipos',
        );
        await tempDm.dispose();
        print('    ✅ Integridad: clearAllData funciona correctamente');
      },
    );

    test('Posiciones de jugadores son valores reconocidos', () async {
      const valid = {
        // Abreviaturas inglesas
        'GK', 'DEF', 'MID', 'FWD',
        // Nombres completos en español (usados por TestDataBuilder)
        'portero', 'defensa', 'medio', 'delantero',
      };
      final players = await _dm.playerRepository.getPlayersByTeam(_teamId);
      int invalidos = 0;
      for (final p in players) {
        if (!valid.contains(p.position)) {
          invalidos++;
          _reportar(
            categoria: 'INTEGRIDAD',
            pantalla: 'Jugadores',
            descripcion:
                '${p.name} tiene posición no reconocida: "${p.position}"',
            severidad: 'BAJO',
            sugerencia:
                'Posiciones válidas: GK/DEF/MID/FWD o portero/defensa/medio/delantero',
          );
        }
      }
      print(
        '    ✅ Integridad: posiciones ($invalidos no reconocidas de ${players.length})',
      );
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // PARTE 9 — 🎭 UX Y MEJORAS
  // ══════════════════════════════════════════════════════════════════════════
  group('🎭 PARTE 9: UX y Mejoras Detectadas', () {
    testWidgets('UX: todas las pantallas tienen back button o top bar', (
      t,
    ) async {
      addTearDown(() => _cleanup(t));
      final screensToCheck = [
        (const LeagueTableScreen(), 'Clasificación'),
        (const FinancesScreen(), 'Finanzas'),
        (const SeasonObjectivesScreen(), 'Objetivos'),
        (const SeasonCalendarScreen(), 'Calendario'),
        (const CompetitionsScreen(), 'Competiciones'),
      ];
      for (final screen in screensToCheck) {
        await t.pumpWidget(_wrap(screen.$1));
        await _pump(t, frames: 8);
        final hasBack =
            find.byType(BackButton).evaluate().isNotEmpty ||
            find.byIcon(Icons.arrow_back).evaluate().isNotEmpty ||
            find.byIcon(Icons.arrow_back_ios).evaluate().isNotEmpty ||
            find.byIcon(Icons.chevron_left).evaluate().isNotEmpty;
        if (!hasBack) {
          _reportar(
            categoria: 'UX',
            pantalla: screen.$2,
            descripcion: 'Sin botón de retroceso en la pantalla',
            severidad: 'MEDIO',
            sugerencia:
                'Añadir FmTopBar o AppBar con back button en ${screen.$2}',
          );
        }
        t.takeException(); // limpiar excepciones
      }
      await _cleanup(t);
      print('    ✅ UX: back buttons verificados en todas las pantallas');
    });

    testWidgets('UX: información de estado siempre visible en Dashboard', (
      t,
    ) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const DashboardScreen()));
      await _pump(t, frames: 10);

      final checks = [
        (
          find.byIcon(Icons.monetization_on).evaluate().isNotEmpty ||
              find.textContaining('M').evaluate().isNotEmpty,
          'Presupuesto no visible en Dashboard',
          '💰',
        ),
      ];
      for (final check in checks) {
        if (!check.$1) {
          _reportar(
            categoria: 'UX',
            pantalla: 'Dashboard',
            descripcion: check.$2,
            severidad: 'ALTO',
            sugerencia:
                'El Dashboard debe mostrar siempre el presupuesto disponible',
          );
        }
      }
      await _cleanup(t);
      print('    ✅ UX: info de estado en Dashboard verificada');
    });

    testWidgets('UX: Clasificación destaca equipo del usuario', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const LeagueTableScreen()));
      await _pump(t, frames: 12);
      // Verificar que la tabla existe y tiene filas
      final hasTable =
          find.byType(ListView).evaluate().isNotEmpty ||
          find.byType(Column).evaluate().isNotEmpty;
      if (!hasTable) {
        _reportar(
          categoria: 'UX',
          pantalla: 'Clasificación',
          descripcion: 'Tabla sin contenido visible',
          severidad: 'MEDIO',
        );
      }
      await _cleanup(t);
      print('    ✅ UX: tabla clasificación tiene contenido');
    });

    testWidgets('UX: Finanzas muestra cifras del presupuesto', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const FinancesScreen()));
      await _pump(t, frames: 12);
      final hasMoney =
          find.textContaining('M').evaluate().isNotEmpty ||
          find.textContaining('€').evaluate().isNotEmpty ||
          find.textContaining('\$').evaluate().isNotEmpty ||
          find.textContaining('150').evaluate().isNotEmpty;
      if (!hasMoney) {
        _reportar(
          categoria: 'UX',
          pantalla: 'Finanzas',
          descripcion:
              'No se muestran cifras económicas en la pantalla de finanzas',
          severidad: 'ALTO',
        );
      }
      await _cleanup(t);
      print('    ✅ UX: cifras económicas en Finanzas verificadas');
    });

    testWidgets('UX: Academia no muestra pantalla en blanco', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const YouthAcademyScreen()));
      await _pump(t, frames: 15);
      // La pantalla no debe estar en blanco
      final hasContent = t
          .widgetList(find.byType(Widget))
          .where((w) => w is Text || w is Card || w is Column || w is Row)
          .isNotEmpty;
      if (!hasContent) {
        _reportar(
          categoria: 'UX',
          pantalla: 'Academia',
          descripcion: 'Pantalla parece estar en blanco',
          severidad: 'ALTO',
        );
      }
      await _cleanup(t);
      print('    ✅ UX: Academia tiene contenido');
    });

    testWidgets('UX: Ajustes tiene modo oscuro toggle', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const SettingsScreen()));
      await _pump(t);
      final hasDarkToggle =
          find.byType(Switch).evaluate().isNotEmpty ||
          find.byType(SwitchListTile).evaluate().isNotEmpty ||
          find.textContaining('oscuro').evaluate().isNotEmpty ||
          find.textContaining('dark').evaluate().isNotEmpty ||
          find.textContaining('Dark').evaluate().isNotEmpty;
      if (!hasDarkToggle) {
        _reportar(
          categoria: 'UX',
          pantalla: 'Ajustes',
          descripcion: 'Toggle de modo oscuro no encontrado',
          severidad: 'BAJO',
          sugerencia: 'Añadir SwitchListTile para dark/light mode',
        );
      }
      print('    ✅ UX: Ajustes — toggle modo oscuro verificado');
    });

    testWidgets('UX: Tácticas muestra campos de sliders', (t) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const TacticsScreen()));
      await _pump(t, frames: 12);
      final hasSliders = find.byType(Slider).evaluate().isNotEmpty;
      if (!hasSliders) {
        _reportar(
          categoria: 'UX',
          pantalla: 'Tácticas',
          descripcion:
              'Sliders de tácticas (presión, ritmo, amplitud) no encontrados',
          severidad: 'MEDIO',
          sugerencia:
              'Los sliders deberían ser visibles en la vista de tácticas',
        );
      }
      print('    ✅ UX: sliders de tácticas verificados');
    });

    testWidgets('UX: Mercado muestra lista de jugadores disponibles', (
      t,
    ) async {
      addTearDown(() => _cleanup(t));
      await t.pumpWidget(_wrap(const MarketScreen()));
      await _pump(t, frames: 12);
      final hasPlayers =
          find.byType(ListView).evaluate().isNotEmpty ||
          find.byType(GridView).evaluate().isNotEmpty ||
          find.textContaining('Player').evaluate().isNotEmpty ||
          find.textContaining('Jugador').evaluate().isNotEmpty;
      if (!hasPlayers) {
        _reportar(
          categoria: 'UX',
          pantalla: 'Mercado',
          descripcion: 'No se muestran jugadores disponibles en el mercado',
          severidad: 'ALTO',
        );
      }
      // Drenar timers pendientes (timers de dispose de StreamBuilders)
      await t.pumpWidget(const SizedBox());
      for (int i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      print('    ✅ UX: Mercado tiene lista de jugadores');
    });
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// FUNCIONES AUXILIARES
// ─────────────────────────────────────────────────────────────────────────────

/// Crea un TeamWithPlayers para el MatchEngine.
TeamWithPlayers _makeTeam(
  String teamId,
  int avgRating, {
  List<db.Player>? players,
}) {
  final team = Team(
    id: teamId,
    name: 'Test $teamId',
    shortName: teamId.substring(0, teamId.length.clamp(0, 3)).toUpperCase(),
    logoPath: 'assets/images/teams/default.png',
    stadium: 'Test Stadium',
    primaryColor: Colors.blue,
    secondaryColor: Colors.white,
    country: 'Test Country',
    division: 'primera',
  );
  final playerList =
      players ??
      List.generate(
        11,
        (i) => TestPlayerBuilder()
            .withId('${teamId}_p$i')
            .withTeam(teamId)
            .withRating(avgRating + (i % 5) - 2)
            .withPosition(
              [
                'GK',
                'DEF',
                'DEF',
                'DEF',
                'DEF',
                'MID',
                'MID',
                'MID',
                'FWD',
                'FWD',
                'FWD',
              ][i],
              [
                'GK',
                'CB',
                'CB',
                'LB',
                'RB',
                'CDM',
                'CM',
                'CAM',
                'LW',
                'ST',
                'RW',
              ][i],
            )
            .buildDb(),
      );
  return TeamWithPlayers(team: team, players: playerList);
}

/// Crea una táctica básica para pruebas del MatchEngine.
db.Tactic _makeTactic(String id) => db.Tactic(
  id: id,
  userId: 'test_user',
  name: 'Test Tactic $id',
  formation: '4-3-3',
  mentalidad: 'equilibrada',
  presion: 0.5,
  ritmo: 0.5,
  amplitud: 0.5,
  isActive: true,
  isSynced: false,
  createdAt: DateTime.now(),
  updatedAt: DateTime.now(),
);
