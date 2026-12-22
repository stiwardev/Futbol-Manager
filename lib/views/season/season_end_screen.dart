import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../../core/services/fixture_generator.dart';
import '../../core/services/objectives_generator.dart';
import '../../core/engine/player_lifecycle_engine.dart';
import '../../core/services/news_generator_service.dart';

/// Pantalla de resumen de fin de temporada
/// Muestra estadísticas finales, objetivos cumplidos, y permite avanzar a la siguiente temporada
class SeasonEndScreen extends StatelessWidget {
  /// FIX-AUDIT-C6: guard anti doble-ejecución del rollover de temporada.
  /// Antes un doble-tap en cualquiera de los dos botones apilaba DOS diálogos
  /// de confirmación; confirmar ambos ejecutaba el ciclo completo DOS veces
  /// (premio duplicado, retiros/regeneraciones dobles, calendario duplicado,
  /// objetivos regenerados dos veces). Estático como `TimeManager._isAdvancing`
  /// porque la pantalla puede re-instanciarse y el rollover es global.
  static bool _rolloverInProgress = false;

  final db.GameState gameState;
  final int finalPosition;
  final int points;
  final int wins;
  final int draws;
  final int losses;
  final List<db.Objective> objectives;

  const SeasonEndScreen({
    super.key,
    required this.gameState,
    required this.finalPosition,
    required this.points,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.objectives,
  });

  @override
  Widget build(BuildContext context) {
    final completedObjectives = objectives
        .where((o) => o.status == 'completed')
        .length;
    final totalObjectives = objectives.length;
    final completionRate = totalObjectives > 0
        ? (completedObjectives / totalObjectives * 100).round()
        : 0;

    // Determinar resultado de la temporada
    String seasonResult;
    Color resultColor;
    IconData resultIcon;

    if (finalPosition <= 4) {
      seasonResult = 'CLASIFICACIÓN CHAMPIONS LEAGUE';
      resultColor = Colors.green;
      resultIcon = Icons.emoji_events;
    } else if (finalPosition <= 6) {
      seasonResult = 'CLASIFICACIÓN EUROPA LEAGUE';
      resultColor = Colors.blue;
      resultIcon = Icons.military_tech;
    } else if (finalPosition <= 10) {
      seasonResult = 'TEMPORADA SÓLIDA';
      resultColor = Colors.orange;
      resultIcon = Icons.thumb_up;
    } else {
      seasonResult = 'TEMPORADA DIFÍCIL';
      resultColor = Colors.red;
      resultIcon = Icons.trending_down;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Fin de Temporada ${gameState.currentSeason}'),
        backgroundColor: AppColors.primary,
        automaticallyImplyLeading: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Resultado final
            Card(
              color: resultColor.withValues(alpha: 0.2),
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  children: [
                    Icon(resultIcon, size: 64, color: resultColor),
                    const SizedBox(height: 16),
                    Text(
                      seasonResult,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: resultColor,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${_getOrdinal(finalPosition)} Posición',
                      style: const TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '$points puntos',
                      style: const TextStyle(fontSize: 20, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Estadísticas
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Estadísticas de Liga',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Divider(),
                    _StatRow(
                      label: 'Partidos jugados',
                      value: '${wins + draws + losses}',
                    ),
                    _StatRow(
                      label: 'Victorias',
                      value: '$wins',
                      color: Colors.green,
                    ),
                    _StatRow(
                      label: 'Empates',
                      value: '$draws',
                      color: Colors.orange,
                    ),
                    _StatRow(
                      label: 'Derrotas',
                      value: '$losses',
                      color: Colors.red,
                    ),
                    _StatRow(
                      label: 'Efectividad',
                      value: '${_calculateEfficiency(wins, draws, losses)}%',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Objetivos
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Objetivos de Temporada',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Divider(),
                    Row(
                      children: [
                        Expanded(
                          child: LinearProgressIndicator(
                            value: completionRate / 100,
                            backgroundColor: Colors.grey[300],
                            valueColor: AlwaysStoppedAnimation<Color>(
                              completionRate >= 80
                                  ? Colors.green
                                  : completionRate >= 50
                                  ? Colors.orange
                                  : Colors.red,
                            ),
                            minHeight: 10,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '$completionRate%',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '$completedObjectives de $totalObjectives objetivos completados',
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 16),
                    ...objectives.take(5).map((objective) {
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          objective.status == 'completed'
                              ? Icons.check_circle
                              : Icons.cancel,
                          color: objective.status == 'completed'
                              ? Colors.green
                              : Colors.red,
                        ),
                        title: Text(objective.title),
                        subtitle: Text(objective.description ?? ''),
                        trailing: Text(
                          objective.status == 'completed'
                              ? 'Completado'
                              : 'Fallido',
                          style: TextStyle(
                            color: objective.status == 'completed'
                                ? Colors.green
                                : Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Finanzas
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Situación Financiera',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Divider(),
                    _StatRow(
                      label: 'Balance actual',
                      value:
                          '€${gameState.fundsMillions.toDouble().toStringAsFixed(1)}M',
                      color: gameState.fundsMillions >= 0
                          ? Colors.green
                          : Colors.red,
                    ),
                    _StatRow(
                      label: 'Premio por posición (${_getOrdinal(finalPosition)})',
                      value: '+€${_calculatePrizeMoney(finalPosition)}M',
                      color: Colors.green,
                    ),
                    _StatRow(
                      label: 'Presupuesto nueva temporada',
                      value:
                          '€${(gameState.fundsMillions + _calculatePrizeMoney(finalPosition)).toDouble().toStringAsFixed(1)}M',
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Estado del club
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Estado del Club',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Divider(),
                    _StatRow(
                      label: 'Reputación del club',
                      value: '${gameState.clubReputation}/100',
                    ),
                    _StatRow(
                      label: 'Tu reputación',
                      value: '${gameState.managerReputation}/100',
                    ),
                    _StatRow(
                      label: 'Satisfacción de fans',
                      value: '${gameState.fanSatisfaction}/100',
                    ),
                    _StatRow(
                      label: 'Aprobación directiva',
                      value: '${gameState.approvalPct}%',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Botón continuar
            ElevatedButton(
              onPressed: () => _continueToNextSeason(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: const Text(
                'Continuar a la Siguiente Temporada',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              // C3-FIX: antes este botón dejaba la partida atascada para
              // siempre en GW38 (sin partidos 'scheduled' no había forma de
              // reabrir el resumen ni de ejecutar el rollover). Ahora también
              // avanza a la siguiente temporada (con su diálogo de confirmación).
              //
              // LABEL-FIX: el texto anterior ("Volver al Menú Principal")
              // ocultaba que se ejecuta el ROLLOVER COMPLETO (premio,
              // regeneración de calendario, retiros...). Ambos botones hacen
              // lo mismo y ambos terminan en el menú; la etiqueta ahora lo
              // dice explícitamente.
              onPressed: () => _continueToNextSeason(context),
              child: const Text('Avanzar Temporada y Volver al Menú'),
            ),
          ],
        ),
      ),
    );
  }

  String _getOrdinal(int position) {
    if (position == 1) return '1ª';
    if (position == 2) return '2ª';
    if (position == 3) return '3ª';
    return '$positionª';
  }

  int _calculateEfficiency(int wins, int draws, int losses) {
    final total = wins + draws + losses;
    if (total == 0) return 0;
    final points = (wins * 3) + draws;
    final maxPoints = total * 3;
    return ((points / maxPoints) * 100).round();
  }

  Future<void> _continueToNextSeason(BuildContext context) async {
    // FIX-AUDIT-C6: el flag se marca SINCRÓNICAMENTE antes del primer await
    // (el hueco entre tap y showDialog es la ventana de carrera).
    if (_rolloverInProgress) return;
    _rolloverInProgress = true;
    try {
      await _runSeasonRollover(context);
    } finally {
      _rolloverInProgress = false;
    }
  }

  Future<void> _runSeasonRollover(BuildContext context) async {
    // Mostrar diálogo de confirmación
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Avanzar a la siguiente temporada'),
        content: const Text(
          'Se iniciará una nueva temporada. El calendario se regenerará '
          'y comenzarás en la jornada 1.\n\n¿Continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );

    if (confirm != true || !context.mounted) return;

    // Mostrar progreso
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Preparando nueva temporada...'),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final dataManager = DataManagerProvider.of(context);

      // Avanzar temporada
      final currentState = await dataManager.gameStateRepository.getGameState();
      // FIX-AUDIT-M14: si no hay estado (BD corrupta/borrada) antes se mostraba
      // "¡Nueva temporada iniciada!" sin haber hecho NADA. Lanzamos para caer
      // en el catch, que cierra el diálogo de progreso y muestra el error.
      if (currentState == null) {
        throw Exception('No se pudo leer el estado de la partida');
      }
      // ROLLOVER-TX-FIX: TODA la secuencia crítica del rollover corre dentro
      // de UNA transacción de Drift. Antes eran ~10 operaciones autocommit
      // encadenadas: un fallo intermedio dejaba la partida a medio rodar
      // (p. ej. GameState en temporada nueva con tabla/calendario viejos).
      // Con la transacción, o se rueda la temporada completa o no se toca
      // nada y el catch muestra el error con la partida intacta.
      await dataManager.database.transaction(() async {
        final oldSeason = currentState.currentSeason ?? '';
        final nextSeason = _incrementSeason(currentState.currentSeason ?? '');

        // LOAN-ORDER-FIX: devolver los cedidos ANTES del ciclo de vida.
        // Antes processSeasonEnd (retiros + contratos expirados) corría
        // primero: un jugador retirado durante su cesión era "resucitado" en
        // plantilla por returnLoansEndingInSeason. Devueltos primero, los
        // retiros/expiraciones ya ven a todos en su club real (y las guardas
        // de préstamos activos cubren cesiones multitemporada).
        if (oldSeason.isNotEmpty) {
          await dataManager.playerLoanRepository.returnLoansEndingInSeason(
            oldSeason,
          );
        }

        // ═══════════════════════════════════════════════════════════════════
        // 🔄 NUEVO: PROCESAMIENTO DE CICLO DE VIDA DE JUGADORES
        // ═══════════════════════════════════════════════════════════════════

        // Importar motor de ciclo de vida
        final lifecycleEngine = PlayerLifecycleEngine(
          dataManager: dataManager,
          newsGenerator: NewsGeneratorService(dataManager: dataManager),
        );

        // Procesar retiros, contratos expirados y regeneración de jóvenes
        await lifecycleEngine.processSeasonEnd(
          currentSeason: oldSeason,
          leagueId: currentState.leagueId ?? '',
        );

        // ═══════════════════════════════════════════════════════════════════

        // Otorgar premio económico por posición en la tabla
        final prizeM = _calculatePrizeMoney(finalPosition);
        final newFunds = currentState.fundsMillions + prizeM;

        // FIX-AUDIT-M14: primero persistir los nuevos fondos y DESPUÉS crear
        // el asiento contable. Antes la transacción se creaba ANTES de
        // saveGameState: si el save fallaba, Finanzas registraba el premio
        // pero el saldo no subía (divergencia libro/saldo).
        await dataManager.gameStateRepository.saveGameState(
          fundsMillions: newFunds,
          energyPct: 100, // Reset energy
          approvalPct: currentState.approvalPct,
          currentWeek: 1,
          currentGameweek: 1,
          currentSeason: nextSeason,
          teamId: currentState.teamId,
          teamName: currentState.teamName,
          leagueId: currentState.leagueId,
          leagueName: currentState.leagueName,
          // Reset league stats for the new season
          leaguePosition: 0,
          leaguePoints: 0,
          leagueWins: 0,
          leagueDraws: 0,
          leagueLosses: 0,
        );

        await dataManager.transactionRepository.createTransaction(
          type: 'income',
          category: 'prize',
          amount: prizeM.toDouble(),
          description:
              'Premio de fin de temporada (${_getOrdinal(finalPosition)} puesto en liga)',
        );

        // SEASON-STATS-FIX: resetear goles/asistencias DE TEMPORADA de todo
        // el mundo. Son acumuladores por temporada (migración v11); sin este
        // reset el pichichi histórico volvería a contarse sobre acumulados.
        await dataManager.database.customStatement(
          'UPDATE players SET season_goals = 0, season_assists = 0',
        );

        // Resetear tabla de liga para evitar arrastre de estadísticas.
        final leagueId = currentState.leagueId ?? '';
        if (leagueId.isNotEmpty) {
          await dataManager.leagueRepository.resetLeague(leagueId);
        }

        // COMP-SEASON-FIX: sincronizar la temporada de la tabla `competitions`
        // (pantalla Competiciones). Antes CompetitionRepository.advanceSeason
        // no tenía NINGÚN llamador → la competición mostraba '2024/2025'
        // eterno aunque gameState avanzase de temporada.
        if (leagueId.isNotEmpty &&
            await dataManager.competitionRepository.getCompetition(leagueId) !=
                null) {
          await dataManager.competitionRepository.updateCompetition(
            leagueId,
            currentSeason: nextSeason,
          );
        }

        // Limpiar planes de entrenamiento: TrainingWeek no está ligado a temporada.
        final teamId = currentState.teamId ?? '';
        if (teamId.isNotEmpty) {
          await dataManager.trainingWeekRepository.clearAllTrainingWeeks(
            teamId,
          );
        }

        // 2) Regenerar calendario
        final fixtureGenerator = FixtureGenerator(
          teamRepository: dataManager.teamRepository,
          matchRepository: dataManager.matchRepository,
        );

        await fixtureGenerator.generateSeasonFixtures(
          leagueId: currentState.leagueId ?? '',
          season: nextSeason,
        );

        // 3) Reset y regenerar objetivos de temporada
        await dataManager.objectivesRepository.deleteObjectivesBySeason(
          oldSeason,
        );

        // Generar nuevos objetivos para la nueva temporada
        final objectivesGenerator = ObjectivesGenerator(
          objectivesRepo: dataManager.objectivesRepository,
          gameStateRepo: dataManager.gameStateRepository,
        );

        await objectivesGenerator.generateSeasonObjectives(
          currentState.teamName ?? '',
          nextSeason,
        );
      });

      if (context.mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('¡Nueva temporada iniciada!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context); // Cerrar diálogo de progreso
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al iniciar nueva temporada: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  int _calculatePrizeMoney(int position) {
    // FIX-AUDIT-B11: era `<= 1` — con leaguePosition 0/negativo (estado
    // inicial o datos viejos) se cobraba el premio de CAMPEÓN sin serlo.
    if (position == 1) return 25; // 25M Campeón
    if (position <= 4) return 15; // 15M Champions
    if (position <= 6) return 10; // 10M Europa League
    if (position <= 10) return 6; // 6M Mitad alta
    if (position <= 17) return 3; // 3M Permanencia
    return 2; // 2M Fondo de solidaridad
  }

  String _incrementSeason(String current) {
    // current format: "2024/2025"
    final split = current.split('/');
    if (split.length != 2) return current;
    final year1 = int.tryParse(split[0]);
    final year2 = int.tryParse(split[1]);
    if (year1 == null || year2 == null) return current;
    return '${year1 + 1}/${year2 + 1}';
  }
}

class _StatRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _StatRow({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 16)),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
