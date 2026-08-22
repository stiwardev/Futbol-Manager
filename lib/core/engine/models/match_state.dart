import '../../../data/local/database.dart' as db;
import 'match_event.dart';
import 'player_match_state.dart';
import 'team_with_players.dart';

/// Estado completo de un partido durante la simulación
class MatchState {
  /// Máximo número de eventos que se mantienen en memoria durante simulación
  /// Los eventos más antiguos se persisten automáticamente a la base de datos
  static const int maxEventsInMemory = 100;

  final String matchId;
  final TeamWithPlayers homeTeam;
  final TeamWithPlayers awayTeam;
  final db.Tactic homeTactic;
  final db.Tactic awayTactic;

  // Tácticas para el segundo tiempo (pueden cambiarse)
  db.Tactic? homeTacticSecondHalf;
  db.Tactic? awayTacticSecondHalf;

  int currentMinute;
  int currentHalf; // 1 o 2
  bool isHalfTime; // true durante el descanso entre tiempos
  int extraTimeFirstHalf; // minutos extra del primer tiempo
  int extraTimeSecondHalf; // minutos extra del segundo tiempo

  int homeScore;
  int awayScore;

  // Estadísticas acumuladas
  int homePossession;
  int awayPossession;
  int homeShots;
  int awayShots;
  int homeShotsOnTarget;
  int awayShotsOnTarget;
  int homePasses;
  int awayPasses;
  int homeCorners;
  int awayCorners;
  int homeFouls;
  int awayFouls;
  int homeYellowCards;
  int awayYellowCards;
  int homeRedCards;
  int awayRedCards;

  // Momentum del partido (-100 a 100, negativo = away domina)
  double momentum;

  // ═══ NEW: Morale modifiers (1.0 = normal, >1.0 = boost, <1.0 = penalty) ═══
  double homeMoraleModifier;
  double awayMoraleModifier;

  // LINEUP-FIX: ids (db.Player.id) del once inicial efectivo de cada equipo.
  // Si es null el equipo juega con toda la plantilla disponible (compatibilidad).
  Set<String>? homeStartingXIIds;
  Set<String>? awayStartingXIIds;

  // Eventos del partido
  List<MatchEvent> events;

  // FIX-EVENTOS-PODADOS: eventos ya expulsados de memoria por la poda de
  // [maxEventsInMemory] (persistidos a BD vía onEventsBatch). La unión
  // [allEvents] es el historial COMPLETO del partido: sin esto, goles,
  // asistencias y lesiones tempranos desaparecían de las stats de carrera y
  // del cálculo del descuento cuando el partido generaba >100 eventos.
  final List<MatchEvent> archivedEvents;

  /// Historial completo: archivados (poda) + en memoria.
  List<MatchEvent> get allEvents => [...archivedEvents, ...events];

  // Estado de jugadores
  Map<String, PlayerMatchState> playerStates;

  // Callback para persistir eventos cuando la lista crece demasiado
  // Esto previene acumulación de memoria en sesiones largas
  // Recibe matchId y la lista de eventos antiguos a persistir
  final Future<void> Function(String matchId, List<MatchEvent>)? onEventsBatch;

  MatchState({
    required this.matchId,
    required this.homeTeam,
    required this.awayTeam,
    required this.homeTactic,
    required this.awayTactic,
    this.homeTacticSecondHalf,
    this.awayTacticSecondHalf,
    this.currentMinute = 0,
    this.currentHalf = 1,
    this.isHalfTime = false,
    this.extraTimeFirstHalf = 0,
    this.extraTimeSecondHalf = 0,
    this.homeScore = 0,
    this.awayScore = 0,
    this.homePossession = 50,
    this.awayPossession = 50,
    this.homeShots = 0,
    this.awayShots = 0,
    this.homeShotsOnTarget = 0,
    this.awayShotsOnTarget = 0,
    this.homePasses = 0,
    this.awayPasses = 0,
    this.homeCorners = 0,
    this.awayCorners = 0,
    this.homeFouls = 0,
    this.awayFouls = 0,
    this.homeYellowCards = 0,
    this.awayYellowCards = 0,
    this.homeRedCards = 0,
    this.awayRedCards = 0,
    this.momentum = 0,
    this.homeMoraleModifier = 1.0,
    this.awayMoraleModifier = 1.0,
    List<MatchEvent>? events,
    List<MatchEvent>? archivedEvents,
    Map<String, PlayerMatchState>? playerStates,
    this.onEventsBatch,
  }) : events = events ?? [],
       archivedEvents = archivedEvents ?? [],
       playerStates = playerStates ?? {};

  /// Actualiza la posesión (siempre debe sumar 100%)
  void updatePossession(int home, int away) {
    homePossession = home;
    awayPossession = away;
    if (home + away != 100) {
      // Ajustar para que sume exactamente 100: con floor + resto nunca
      // se genera 101% con diferencias impares.
      final diff = 100 - (home + away);
      final homeAdjust = (diff / 2).floor();
      homePossession += homeAdjust;
      awayPossession += diff - homeAdjust;
    }
  }

  /// Obtiene la táctica actual del equipo local (considera cambios entre tiempos)
  db.Tactic get currentHomeTactic {
    if (currentHalf == 2 && homeTacticSecondHalf != null) {
      return homeTacticSecondHalf!;
    }
    return homeTactic;
  }

  /// Obtiene la táctica actual del equipo visitante (considera cambios entre tiempos)
  db.Tactic get currentAwayTactic {
    if (currentHalf == 2 && awayTacticSecondHalf != null) {
      return awayTacticSecondHalf!;
    }
    return awayTactic;
  }

  /// Establece la táctica para el segundo tiempo
  void setSecondHalfTactic(String team, db.Tactic tactic) {
    if (team == 'home') {
      homeTacticSecondHalf = tactic;
    } else if (team == 'away') {
      awayTacticSecondHalf = tactic;
    }
  }

  /// Obtiene la duración total del tiempo actual (45 + extras)
  int get currentHalfDuration {
    if (currentHalf == 1) {
      return 45 + extraTimeFirstHalf;
    } else {
      return 45 + extraTimeSecondHalf;
    }
  }

  /// Verifica si el partido ha terminado
  bool get isMatchFinished {
    return currentHalf == 2 && currentMinute >= 90 + extraTimeSecondHalf;
  }

  /// Agrega un evento al partido y actualiza estadísticas
  ///
  /// Si el número de eventos excede maxEventsInMemory,
  /// persiste automáticamente los eventos más antiguos a la base de datos
  /// para liberar memoria.
  void addEvent(MatchEvent event) {
    events.add(event);

    // Si excedemos el límite, persistir eventos antiguos
    if (events.length >= maxEventsInMemory && onEventsBatch != null) {
      _persistOldEvents();
    }

    // Actualizar estadísticas según el tipo de evento
    final isHome = event.teamSide == 'home';

    if (isHome) {
      switch (event.type) {
        case EventType.goal:
          homeScore++;
          break;
        case EventType.yellowCard:
          homeYellowCards++;
          break;
        case EventType.redCard:
          homeRedCards++;
          break;
        default:
          break;
      }
    } else {
      switch (event.type) {
        case EventType.goal:
          awayScore++;
          break;
        case EventType.yellowCard:
          awayYellowCards++;
          break;
        case EventType.redCard:
          awayRedCards++;
          break;
        default:
          break;
      }
    }
  }

  /// Persiste eventos antiguos a la base de datos y los remueve de memoria
  void _persistOldEvents() {
    if (onEventsBatch == null || events.isEmpty) return;

    // Mantener solo los últimos maxEventsInMemory / 2 eventos en memoria
    final keepCount = maxEventsInMemory ~/ 2;
    final eventsToRemove = events.length - keepCount;

    if (eventsToRemove > 0) {
      // Copiar eventos antiguos para persistir
      final oldEvents = events.sublist(0, eventsToRemove);

      // FIX-EVENTOS-PODADOS: archivar ANTES de expulsar para que las stats
      // de carrera (goles/asistencias) y las lesiones del partido conserven
      // el historial completo.
      archivedEvents.addAll(oldEvents);

      // Guardar de forma asíncrona (fire and forget durante simulación)
      onEventsBatch!(matchId, oldEvents);

      // Remover de memoria
      events.removeRange(0, eventsToRemove);
    }
  }

  /// Limpia todos los eventos de memoria
  /// Útil después de persistir el resultado completo del partido
  void clearEvents() {
    events.clear();
  }

  /// Obtiene el estado de un jugador (crea uno nuevo si no existe)
  PlayerMatchState getPlayerState(String playerId) {
    if (!playerStates.containsKey(playerId)) {
      playerStates[playerId] = PlayerMatchState(playerId: playerId);
    }
    return playerStates[playerId]!;
  }

  /// Actualiza el estado de un jugador
  void updatePlayerState(String playerId, PlayerMatchState newState) {
    playerStates[playerId] = newState;
  }

  MatchState copyWith({
    int? currentMinute,
    int? currentHalf,
    bool? isHalfTime,
    int? extraTimeFirstHalf,
    int? extraTimeSecondHalf,
    int? homeScore,
    int? awayScore,
    int? homePossession,
    int? awayPossession,
    double? momentum,
  }) {
    return MatchState(
      matchId: matchId,
      homeTeam: homeTeam,
      awayTeam: awayTeam,
      homeTactic: homeTactic,
      awayTactic: awayTactic,
      homeTacticSecondHalf: homeTacticSecondHalf,
      awayTacticSecondHalf: awayTacticSecondHalf,
      currentMinute: currentMinute ?? this.currentMinute,
      currentHalf: currentHalf ?? this.currentHalf,
      isHalfTime: isHalfTime ?? this.isHalfTime,
      extraTimeFirstHalf: extraTimeFirstHalf ?? this.extraTimeFirstHalf,
      extraTimeSecondHalf: extraTimeSecondHalf ?? this.extraTimeSecondHalf,
      homeScore: homeScore ?? this.homeScore,
      awayScore: awayScore ?? this.awayScore,
      homePossession: homePossession ?? this.homePossession,
      awayPossession: awayPossession ?? this.awayPossession,
      homeShots: homeShots,
      awayShots: awayShots,
      homeShotsOnTarget: homeShotsOnTarget,
      awayShotsOnTarget: awayShotsOnTarget,
      homePasses: homePasses,
      awayPasses: awayPasses,
      homeCorners: homeCorners,
      awayCorners: awayCorners,
      homeFouls: homeFouls,
      awayFouls: awayFouls,
      homeYellowCards: homeYellowCards,
      awayYellowCards: awayYellowCards,
      homeRedCards: homeRedCards,
      awayRedCards: awayRedCards,
      momentum: momentum ?? this.momentum,
      // MEC-P4-16-FIX: copyWith perdía el callback de persistencia y los
      // modifiers de moral (volvían a 1.0/callback null en la copia).
      homeMoraleModifier: homeMoraleModifier,
      awayMoraleModifier: awayMoraleModifier,
      onEventsBatch: onEventsBatch,
      events: List.from(events),
      archivedEvents: List.from(archivedEvents),
      playerStates: Map.from(playerStates),
    );
  }

  @override
  String toString() {
    final halfText = currentHalf == 1 ? '1st Half' : '2nd Half';
    final statusText = isHalfTime ? ' (Half Time)' : '';
    return 'MatchState(${homeTeam.name} $homeScore - $awayScore ${awayTeam.name}, $halfText minute: $currentMinute$statusText)';
  }
}
