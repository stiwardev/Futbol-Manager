import 'package:flutter/material.dart';

import '../../views/main_navigation_screen.dart';
import '../../views/match/live_match_screen.dart';
import '../../views/season/season_end_screen.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../services/time_manager.dart';

class FmMainNav {
  static const int home = 0;
  static const int inbox = 1;
  static const int world = 3;
  static const int settings = 4;

  // Guard para evitar navegación doble si el FAB es presionado varias veces
  static bool _isNavigating = false;

  // NAV-FIX: notificador global de pestaña. MainNavigationScreen lo escucha
  // para cambiar de pestaña cuando se vuelve a ella desde una sub-pantalla
  // (Finanzas, Cantera, Infraestructura, Dinámica), sin destruir el stack.
  static final ValueNotifier<int> tabIndex = ValueNotifier<int>(0);

  static void onTabSelected(BuildContext context, int index) {
    final navigator = Navigator.of(context);

    // 1. Pedir a MainNavigationScreen que cambie de pestaña (si está montada).
    FmMainNav.tabIndex.value = index;

    // 2. Volver a la MainNavigationScreen conservando el stack. Antes se hacía
    // _replaceRoot (pushAndRemoveUntil) que destruía TODO el stack y perdía el
    // nombre de ruta → en el siguiente toque popUntil('/mainNav') nunca
    // matcheaba y el navigator se vaciaba (botón atrás salía de la app).
    // NAV-DOUBLE-FIX: tras crear carrera, MainNavigationScreen vive como
    // home (route.isFirst, sin name '/mainNav'); reconocerla también por
    // posición evita que found=false apile un SEGUNDO MainNavigationScreen
    // encima del home.
    bool found = false;
    navigator.popUntil((route) {
      if (route.settings.name == '/mainNav' || route.isFirst) {
        found = true;
        return true;
      }
      return false;
    });

    // 3. Si no hay MainNavigationScreen en el stack, crearla de nuevo.
    if (!found) {
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(
          settings: const RouteSettings(name: '/mainNav'),
          builder: (_) => MainNavigationScreen(initialTab: index),
        ),
        (route) => false,
      );
    }
  }

  static Future<void> onCenterTap(BuildContext context) async {
    if (_isNavigating) return;
    // DOBLE-TAP-FIX: el guard ahora cubre TODA la operación, incluida la
    // navegación final. Antes se liberaba en el finally de la preparación
    // (tras cerrar el loading) pero el push de LiveMatchScreen/SeasonEndScreen
    // ocurría después, separado por varios await: un segundo toque en esa
    // ventana pasaba el guard, repetía todo el flujo y apilaba una SEGUNDA
    // copia de la pantalla.
    _isNavigating = true;
    try {
      await _onCenterTapInner(context);
    } finally {
      _isNavigating = false;
    }
  }

  static Future<void> _onCenterTapInner(BuildContext context) async {
    final rootNavigator = Navigator.of(context, rootNavigator: true);
    final dataManager = DataManagerProvider.of(context);

    var isLoadingDialogOpen = true;

    Future<void> closeLoadingDialog() async {
      if (!isLoadingDialogOpen) return;
      isLoadingDialogOpen = false;

      if (!rootNavigator.mounted) return;

      // Importante: no hacer pop a ciegas. Solo cerrar si el diálogo
      // sigue abierto (lo trackeamos con isLoadingDialogOpen).
      if (rootNavigator.canPop()) {
        rootNavigator.pop();
      }
    }

    // Mostrar loading
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    ).whenComplete(() {
      isLoadingDialogOpen = false;
    });

    String? errorMessage;
    bool shouldNavigate = false;
    bool seasonEnd = false;
    dynamic matchToPlay;

    try {
      // Obtener equipo del usuario
      final gameState = await dataManager.gameStateRepository.getGameState();

      final teamId = gameState?.teamId;
      final leagueId = gameState?.leagueId;

      if (gameState == null || teamId == null || teamId.isEmpty) {
        // No hay equipo seleccionado
        errorMessage = 'Primero debes seleccionar un equipo';
        return;
      }

      /// TEM-09-RECOVERY: true si el partido del usuario de la jornada actual
      /// ya está 'finished' pero quedan partidos sin jugar en la semana → la
      /// app murió entre saveMatchResult y "Continuar" y advanceGameweek
      /// nunca corrió. Es el estado que el guard TEM-09 convertía en
      /// soft-lock permanente.
      Future<bool> weekStuckAfterUserMatch() async {
        if (leagueId == null || leagueId.isEmpty) return false;
        final gwMatches =
            await dataManager.matchRepository.getMatchesByGameweek(
          leagueId,
          gameState.currentGameweek,
        );
        if (gwMatches.isEmpty) return false;
        final own = gwMatches
            .where((m) => m.homeTeamId == teamId || m.awayTeamId == teamId)
            .toList();
        final userPlayed =
            own.isNotEmpty && own.every((m) => m.status == 'finished');
        final pendingLeft = gwMatches.any((m) => m.status != 'finished');
        return userPlayed && pendingLeft;
      }

      /// TEM-09-RECOVERY: completa el avance de jornada pendiente con el
      /// mismo pipeline oficial (TimeManager.advanceGameweek). Idempotente
      /// para partidos CPU (solo simula los 'scheduled') y para standings
      /// (TEM-03-FIX reaplica solo los no aplicados).
      Future<bool> completeStuckAdvance() async {
        try {
          await TimeManager.fromDataManager(dataManager).advanceGameweek();
          return true;
        } catch (e) {
          errorMessage =
              'La jornada anterior quedó a medio procesar y no se pudo '
              'completar automáticamente.\n\nDetalles: $e';
          return false;
        }
      }

      // Obtener próximo partido
      final nextMatch = await dataManager.matchRepository.getNextMatchForTeam(
        teamId,
        leagueId: leagueId,
      );

      if (nextMatch == null) {
        // TEM-01-FIX: si la temporada terminó (jornada 38+ y ningún partido
        // 'scheduled'), llevar al resumen de fin de temporada en lugar de
        // bloquear con "No hay partidos programados". Antes, cerrar la app
        // entre el resultado de la GW38 y "Continuar" dejaba la partida
        // atascada para siempre (soft-lock).
        final currentGameweek = gameState.currentGameweek;
        if (currentGameweek >= 38) {
          if (await weekStuckAfterUserMatch()) {
            // TEM-09-RECOVERY: murió tras jugar la GW38 pero antes de
            // Continuar: simular el resto de la jornada ANTES de abrir el
            // resumen (si no, el rollover borra los partidos sin jugar y la
            // tabla final queda incompleta).
            if (!await completeStuckAdvance()) return;
          }
          seasonEnd = true;
        } else {
          errorMessage = 'No hay partidos programados';
        }
        return;
      }

      // TEM-09-FIX: no permitir jugar una jornada ADELANTADA (p. ej. tras
      // relanzar la app con la GW N jugada y sin avanzar: el FAB abría la
      // GW N+1 → contador rezagado y cierres semanales en la semana
      // equivocada).
      final nextGw = nextMatch.gameweek;
      final currentGw = gameState.currentGameweek;
      if (nextGw != null && nextGw != currentGw) {
        if (await weekStuckAfterUserMatch()) {
          // TEM-09-RECOVERY: en vez del bloqueo permanente, completar el
          // avance pendiente y continuar con el flujo normal (la jornada ya
          // habrá pasado a N+1).
          if (!await completeStuckAdvance()) return;

          final retryMatch = await dataManager.matchRepository
              .getNextMatchForTeam(teamId, leagueId: leagueId);
          if (retryMatch == null) {
            final newGw =
                (await dataManager.gameStateRepository.getGameState())
                    ?.currentGameweek ??
                currentGw;
            if (newGw >= 38) {
              seasonEnd = true;
            } else {
              errorMessage = 'No hay partidos programados';
            }
            return;
          }
          shouldNavigate = true;
          matchToPlay = retryMatch;
          return;
        }

        errorMessage =
            'Primero avanza la jornada actual desde el partido en vivo';
        return;
      }

      // Preparar navegación
      shouldNavigate = true;
      matchToPlay = nextMatch;
    } catch (e) {
      errorMessage = 'Error: $e';
    } finally {
      // Cerrar loading dialog una sola vez
      await closeLoadingDialog();
    }

    // Verificar mounted antes de cualquier operación con context
    if (!context.mounted) return;

    // TEM-01-FIX: abrir el resumen de fin de temporada (misma construcción
    // que live_match_screen) cuando la temporada ya terminó.
    if (seasonEnd) {
      final gameState = await dataManager.gameStateRepository.getGameState();
      if (gameState == null || !context.mounted) return;
      final teamId = gameState.teamId ?? '';
      final leagueId = gameState.leagueId ?? '';
      final entry = leagueId.isNotEmpty && teamId.isNotEmpty
          ? await dataManager.leagueRepository.getTeamLeagueEntry(
              leagueId,
              teamId,
            )
          : null;
      final currentSeason = gameState.currentSeason ?? '';
      final objectives = currentSeason.isNotEmpty
          ? await dataManager.objectivesRepository.getObjectivesBySeason(
              currentSeason,
            )
          : <db.Objective>[];
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SeasonEndScreen(
            gameState: gameState,
            finalPosition: entry?.position ?? (gameState.leaguePosition ?? 0),
            points: entry?.points ?? (gameState.leaguePoints ?? 0),
            wins: entry?.wins ?? (gameState.leagueWins ?? 0),
            draws: entry?.draws ?? (gameState.leagueDraws ?? 0),
            losses: entry?.losses ?? (gameState.leagueLosses ?? 0),
            objectives: objectives,
          ),
        ),
      );
      return;
    }

    // Mostrar mensaje de error si existe
    final err = errorMessage;
    if (err != null) {
      _showMessage(context, err);
      return;
    }

    // Navegar a LiveMatchScreen si es necesario
    if (shouldNavigate && matchToPlay != null) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => LiveMatchScreen(match: matchToPlay)),
      );
    }
  }

  static void _showMessage(BuildContext context, String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Información'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}
