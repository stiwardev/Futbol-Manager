/// ═══════════════════════════════════════════════════════════════════════════
/// GOLDEN TESTS - Futbol Manager
/// ═══════════════════════════════════════════════════════════════════════════
///
/// Cómo correr:
///   - Generar goldens: flutter test --update-goldens test/golden/gameplay_golden_test.dart
///   - Verificar goldens: flutter test test/golden/gameplay_golden_test.dart
///
/// ¿Qué hace?
///   Compara pixel a pixel la UI actual contra las capturas guardadas.
///   Si algo cambió visualmente sin querer, el test FALLA y te muestra la diferencia.
///
/// Goldens se guardan en: test/golden/goldens/
/// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/engine/match_engine.dart';
import 'package:futbol_manager/core/engine/models/team_with_players.dart';
import 'package:futbol_manager/data/local/database.dart' as db;
import 'package:futbol_manager/models/team_model.dart';

import '../helpers/test_data_builder.dart';

// ─── Helpers ─────────────────────────────────────────────────────────────────

TeamWithPlayers _makeTeam({
  required String teamId,
  required String name,
  required List<db.Player> players,
}) {
  final model = Team(
    id: teamId,
    name: name,
    shortName: name.substring(0, 3).toUpperCase(),
    logoPath: '',
    stadium: 'Test Stadium',
    primaryColor: const Color(0xFF1E40AF),
    secondaryColor: const Color(0xFFFFFFFF),
    country: 'Test',
    division: 'primera',
  );
  return TeamWithPlayers(team: model, players: players);
}

db.Tactic _makeTactic(String id) {
  final now = DateTime.now();
  return db.Tactic(
    id: id,
    userId: 'test_user',
    name: 'Test Tactic',
    formation: '4-3-3',
    mentalidad: 'equilibrada',
    presion: 0.5,
    ritmo: 0.5,
    amplitud: 0.5,
    isActive: true,
    isSynced: false,
    createdAt: now,
    updatedAt: now,
  );
}

// ─── Widget de resultado de partido para golden test ─────────────────────────

class MatchResultWidget extends StatelessWidget {
  final int homeScore;
  final int awayScore;
  final String homeTeam;
  final String awayTeam;
  final int homeShots;
  final int awayShots;
  final int homePossession;
  final int awayPossession;
  final List<String> events;

  const MatchResultWidget({
    super.key,
    required this.homeScore,
    required this.awayScore,
    required this.homeTeam,
    required this.awayTeam,
    required this.homeShots,
    required this.awayShots,
    required this.homePossession,
    required this.awayPossession,
    required this.events,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF1a1a2e),
        appBar: AppBar(
          backgroundColor: const Color(0xFF16213e),
          title: const Text(
            'RESULTADO',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
          centerTitle: true,
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // ── Marcador ──────────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF16213e),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Expanded(
                      child: Text(
                        homeTeam,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0f3460),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$homeScore - $awayScore',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        awayTeam,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // ── Estadísticas ───────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF16213e),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    _StatRow(
                      label: 'Tiros',
                      home: homeShots,
                      away: awayShots,
                      homeColor: const Color(0xFF4ade80),
                    ),
                    const SizedBox(height: 8),
                    _StatRow(
                      label: 'Posesión %',
                      home: homePossession,
                      away: awayPossession,
                      homeColor: const Color(0xFF60a5fa),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // ── Eventos del partido ────────────────────────────────────────
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16213e),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'EVENTOS',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          letterSpacing: 2,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView.builder(
                          itemCount: events.length,
                          itemBuilder: (context, index) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              events[index],
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  final String label;
  final int home;
  final int away;
  final Color homeColor;

  const _StatRow({
    required this.label,
    required this.home,
    required this.away,
    required this.homeColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 40,
          child: Text(
            '$home',
            style: TextStyle(color: homeColor, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
        ),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
            textAlign: TextAlign.center,
          ),
        ),
        SizedBox(
          width: 40,
          child: Text(
            '$away',
            style: const TextStyle(
              color: Color(0xFFf87171),
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

// ─── Widget de tarjeta de jugador ─────────────────────────────────────────────

class PlayerCardWidget extends StatelessWidget {
  final db.Player player;

  const PlayerCardWidget({super.key, required this.player});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF1a1a2e),
        body: Center(
          child: Container(
            width: 200,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF16213e),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF0f3460), width: 2),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Rating badge
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: _ratingColor(player.rating),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      '${player.rating}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  player.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  player.position.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 12),
                // Stats
                _StatBar(
                  label: 'VEL',
                  value: player.speed ?? 0,
                  color: Colors.cyan,
                ),
                _StatBar(
                  label: 'TÉC',
                  value: player.technique ?? 0,
                  color: Colors.green,
                ),
                _StatBar(
                  label: 'FÍS',
                  value: player.physical ?? 0,
                  color: Colors.orange,
                ),
                if (player.isInjured)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.local_hospital, color: Colors.red, size: 14),
                        SizedBox(width: 4),
                        Text(
                          'LESIONADO',
                          style: TextStyle(
                            color: Colors.red,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _ratingColor(int rating) {
    if (rating >= 85) return Colors.amber;
    if (rating >= 75) return Colors.green;
    if (rating >= 65) return Colors.blue;
    return Colors.grey;
  }
}

class _StatBar extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _StatBar({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              label,
              style: const TextStyle(color: Colors.white54, fontSize: 10),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: value / 99,
                backgroundColor: Colors.white12,
                valueColor: AlwaysStoppedAnimation<Color>(color),
                minHeight: 6,
              ),
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 24,
            child: Text(
              '$value',
              style: const TextStyle(color: Colors.white70, fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// GOLDEN TESTS
// ═══════════════════════════════════════════════════════════════════════════
// OFFLINE-ONLY / MIGRACIÓN: migrados de golden_toolkit (paquete descontinuado)
// a la API nativa de flutter_test (setSurfaceSize + matchesGoldenFile).

/// Bomba [child] en una superficie fija para captura determinista.
Future<void> _pumpForGolden(
  WidgetTester tester,
  Widget child,
  Size size, {
  bool settle = false,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(body: child),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

/// Compara el widget contra su golden en test/golden/goldens/<name>.png.
void _expectGolden(WidgetTester tester, Type widgetType, String name) {
  expectLater(
    find.byType(widgetType),
    matchesGoldenFile('goldens/$name.png'),
  );
}

void main() {
  // ── Golden: Resultado de partido ──────────────────────────────────────────

  group('🖼️ Golden - Pantalla de Resultado de Partido', () {
    testWidgets('Resultado: victoria local 3-1', (tester) async {
      await _pumpForGolden(
        tester,
        MatchResultWidget(
          homeScore: 3,
          awayScore: 1,
          homeTeam: 'Manchester United',
          awayTeam: 'Chelsea FC',
          homeShots: 12,
          awayShots: 5,
          homePossession: 58,
          awayPossession: 42,
          events: const [
            "⚽ Min 15' - Gol de Rashford",
            "⚽ Min 33' - Gol de Fernandes",
            "🟨 Min 44' - Tarjeta amarilla Gallagher",
            "⚽ Min 67' - Gol de Mount (Chelsea)",
            "⚽ Min 78' - Gol de Martial",
          ],
        ),
        const Size(400, 700),
      );

      _expectGolden(tester, MatchResultWidget, 'match_result_home_win');
    });

    testWidgets('Resultado: empate 0-0', (tester) async {
      await _pumpForGolden(
        tester,
        MatchResultWidget(
          homeScore: 0,
          awayScore: 0,
          homeTeam: 'Arsenal FC',
          awayTeam: 'Liverpool FC',
          homeShots: 8,
          awayShots: 9,
          homePossession: 49,
          awayPossession: 51,
          events: const [
            "🟥 Min 55' - Expulsión Saliba",
            "🎯 Min 72' - Gran ocasión fallada Salah",
            "🧤 Min 85' - Gran parada Raya",
          ],
        ),
        const Size(400, 700),
      );

      _expectGolden(tester, MatchResultWidget, 'match_result_draw');
    });

    testWidgets('Resultado: goleada 5-0', (tester) async {
      await _pumpForGolden(
        tester,
        MatchResultWidget(
          homeScore: 5,
          awayScore: 0,
          homeTeam: 'Man City',
          awayTeam: 'Luton Town',
          homeShots: 22,
          awayShots: 2,
          homePossession: 75,
          awayPossession: 25,
          events: const [
            "⚽ Min 8' - Gol de Haaland",
            "⚽ Min 21' - Gol de De Bruyne",
            "⚽ Min 34' - Gol de Foden",
            "⚽ Min 61' - Gol de Haaland",
            "⚽ Min 88' - Gol de Bernardo",
          ],
        ),
        const Size(400, 700),
      );

      _expectGolden(tester, MatchResultWidget, 'match_result_landslide');
    });
  });

  // ── Golden: Tarjeta de jugador ────────────────────────────────────────────

  group('🖼️ Golden - Tarjeta de Jugador', () {
    testWidgets('Tarjeta: jugador élite (rating 90)', (tester) async {
      final elitePlayer = TestPlayerBuilder()
          .withId('elite_1')
          .withName('Lionel Messi')
          .withTeam('test_team')
          .withPosition('delantero', 'RW')
          .withRating(90)
          .withAge(36)
          .withStats(speed: 85, technique: 95, physical: 72)
          .buildDb();

      await _pumpForGolden(
        tester,
        PlayerCardWidget(player: elitePlayer),
        const Size(250, 350),
      );

      _expectGolden(tester, PlayerCardWidget, 'player_card_elite');
    });

    testWidgets('Tarjeta: jugador promedio (rating 75)', (tester) async {
      final avgPlayer = TestPlayerBuilder()
          .withId('avg_1')
          .withName('John Doe')
          .withTeam('test_team')
          .withPosition('medio', 'CM')
          .withRating(75)
          .withAge(25)
          .buildDb();

      await _pumpForGolden(
        tester,
        PlayerCardWidget(player: avgPlayer),
        const Size(250, 350),
      );

      _expectGolden(tester, PlayerCardWidget, 'player_card_average');
    });

    testWidgets('Tarjeta: jugador lesionado', (tester) async {
      final injuredPlayer = TestPlayerBuilder()
          .withId('injured_1')
          .withName('Injured Player')
          .withTeam('test_team')
          .withPosition('defensa', 'CB')
          .withRating(78)
          .withAge(28)
          .injured()
          .buildDb();

      await _pumpForGolden(
        tester,
        PlayerCardWidget(player: injuredPlayer),
        const Size(250, 350),
      );

      _expectGolden(tester, PlayerCardWidget, 'player_card_injured');
    });

    testWidgets('Tarjeta: joven promesa (rating 65, edad 18)', (tester) async {
      final youngPlayer = TestPlayerBuilder()
          .withId('young_1')
          .withName('Young Talent')
          .withTeam('test_team')
          .withPosition('delantero', 'ST')
          .withRating(65)
          .withAge(18)
          .buildDb();

      await _pumpForGolden(
        tester,
        PlayerCardWidget(player: youngPlayer),
        const Size(250, 350),
      );

      _expectGolden(tester, PlayerCardWidget, 'player_card_young_talent');
    });
  });

  // ── Golden: Resultado en múltiples dispositivos ───────────────────────────

  group('🖼️ Golden - Multi-dispositivo', () {
    testWidgets('Resultado de partido en iPhone SE (375x667)', (tester) async {
      await _pumpForGolden(
        tester,
        MatchResultWidget(
          homeScore: 2,
          awayScore: 1,
          homeTeam: 'Home FC',
          awayTeam: 'Away FC',
          homeShots: 10,
          awayShots: 7,
          homePossession: 55,
          awayPossession: 45,
          events: const ["⚽ Min 23' - Gol", "⚽ Min 67' - Gol"],
        ),
        const Size(375, 667),
      );

      _expectGolden(tester, MatchResultWidget, 'match_result_iphone_se');
    });

    testWidgets('Resultado de partido en iPhone Pro Max (430x932)', (
      tester,
    ) async {
      await _pumpForGolden(
        tester,
        MatchResultWidget(
          homeScore: 2,
          awayScore: 1,
          homeTeam: 'Home FC',
          awayTeam: 'Away FC',
          homeShots: 10,
          awayShots: 7,
          homePossession: 55,
          awayPossession: 45,
          events: const ["⚽ Min 23' - Gol", "⚽ Min 67' - Gol"],
        ),
        const Size(430, 932),
      );

      _expectGolden(tester, MatchResultWidget, 'match_result_iphone_pro_max');
    });
  });

  // ── Golden: Simulación visual del MatchEngine ─────────────────────────────

  group('🖼️ Golden - Simulación del Motor de Partido', () {
    testWidgets('El motor genera un resultado visual correcto', (tester) async {
      final engine = MatchEngine.legacy(seed: 42);

      final home = _makeTeam(
        teamId: 'home_golden',
        name: 'Golden Home',
        players: TestTeamFactory.createAverageTeam('home_golden'),
      );
      final away = _makeTeam(
        teamId: 'away_golden',
        name: 'Golden Away',
        players: TestTeamFactory.createAverageTeam('away_golden'),
      );

      final result = await engine.simulateMatch(
        homeTeam: home,
        awayTeam: away,
        homeTactic: _makeTactic('golden_t1'),
        awayTactic: _makeTactic('golden_t2'),
        fastMode: true,
      );

      final eventDescriptions = result.events
          .take(5)
          .map((e) => e.description)
          .toList();

      await _pumpForGolden(
        tester,
        MatchResultWidget(
          homeScore: result.homeScore,
          awayScore: result.awayScore,
          homeTeam: home.name,
          awayTeam: away.name,
          homeShots: result.homeShots,
          awayShots: result.awayShots,
          homePossession: result.homePossession,
          awayPossession: result.awayPossession,
          events: eventDescriptions,
        ),
        const Size(400, 700),
        settle: true,
      );

      // Este golden se genera con el resultado real del motor.
      // Si el motor cambia y produce resultados diferentes visualmente,
      // fallará.
      _expectGolden(
        tester,
        MatchResultWidget,
        'match_engine_visual_result',
      );
    });
  });
}
