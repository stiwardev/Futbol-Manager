import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/logging/app_logger.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../core/utils/position_helper.dart';
import '../../core/utils/responsive.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import 'package:drift/drift.dart' as drift;

// ─────────────────────── DATA MODELS ───────────────────────

class _PlayerMarker {
  final int number;
  final String name;
  final double x;
  final double y;
  final bool isGoalkeeper;
  final int? playerIndex; // Index in _startingLineup
  final String position; // General: portero/defensa/medio/delantero
  final String positionDetail; // Specific: GK, CB, LB, CM, CAM, ST, LW, etc.
  final int rating;

  const _PlayerMarker({
    required this.number,
    required this.name,
    required this.x,
    required this.y,
    this.isGoalkeeper = false,
    this.playerIndex,
    this.position = '',
    this.positionDetail = '',
    this.rating = 0,
  });

  _PlayerMarker copyWith({
    double? x,
    double? y,
    String? name,
    bool? isGoalkeeper,
    int? playerIndex,
    String? position,
    String? positionDetail,
    int? rating,
  }) {
    return _PlayerMarker(
      number: number,
      name: name ?? this.name,
      x: x ?? this.x,
      y: y ?? this.y,
      isGoalkeeper: isGoalkeeper ?? this.isGoalkeeper,
      playerIndex: playerIndex ?? this.playerIndex,
      position: position ?? this.position,
      positionDetail: positionDetail ?? this.positionDetail,
      rating: rating ?? this.rating,
    );
  }
}

class _SliderConfig {
  final String label;
  final int field;
  final Color activeColor;
  final List<String> valueLabels;

  const _SliderConfig({
    required this.label,
    required this.field,
    required this.activeColor,
    required this.valueLabels,
  });
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 1;

    const step = 40.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PitchLinesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final w = size.width;
    final h = size.height;
    const margin = 12.0;

    // ── Outer border ──
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(margin, margin, w - margin * 2, h - margin * 2),
        const Radius.circular(2),
      ),
      p,
    );

    // ── Halfway line (vertical, left-right pitch) ──
    canvas.drawLine(Offset(w / 2, margin), Offset(w / 2, h - margin), p);

    // ── Center circle ──
    canvas.drawCircle(Offset(w / 2, h / 2), h * 0.18, p);

    // ── Center spot ──
    final spotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(w / 2, h / 2), 3, spotPaint);

    // ── Left penalty box (GK side) ──
    final penBoxW = w * 0.14;
    final penBoxTop = h * 0.20;
    final penBoxH = h * 0.60;
    canvas.drawRect(Rect.fromLTWH(margin, penBoxTop, penBoxW, penBoxH), p);

    // ── Left goal area (small box) ──
    final goalBoxW = w * 0.055;
    final goalBoxTop = h * 0.33;
    final goalBoxH = h * 0.34;
    canvas.drawRect(Rect.fromLTWH(margin, goalBoxTop, goalBoxW, goalBoxH), p);

    // ── Left goal ──
    final goalH = h * 0.18;
    final goalTop = (h - goalH) / 2;
    final goalPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    canvas.drawRect(Rect.fromLTWH(margin - 8, goalTop, 8, goalH), goalPaint);

    // ── Right penalty box (opponent side) ──
    canvas.drawRect(
      Rect.fromLTWH(w - margin - penBoxW, penBoxTop, penBoxW, penBoxH),
      p,
    );

    // ── Right goal area (small box) ──
    canvas.drawRect(
      Rect.fromLTWH(w - margin - goalBoxW, goalBoxTop, goalBoxW, goalBoxH),
      p,
    );

    // ── Right goal ──
    canvas.drawRect(Rect.fromLTWH(w - margin, goalTop, 8, goalH), goalPaint);

    // ── Left penalty arc ──
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(margin + penBoxW, h / 2),
        width: h * 0.28,
        height: h * 0.28,
      ),
      -1.0,
      2.0,
      false,
      p,
    );

    // ── Right penalty arc ──
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(w - margin - penBoxW, h / 2),
        width: h * 0.28,
        height: h * 0.28,
      ),
      2.14,
      2.0,
      false,
      p,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class TacticsScreen extends StatefulWidget {
  const TacticsScreen({super.key});

  @override
  State<TacticsScreen> createState() => _TacticsScreenState();
}

class _TacticsScreenState extends State<TacticsScreen> {
  // ── State ──────────────────────────────────────────────────────
  int _mentalidad = 1; // 0=Defensiva, 1=Equilibrada, 2=Ofensiva
  double _presion = 0.75;
  double _amplitud = 0.85;
  double _ritmo = 0.50;
  db.Tactic? _activeTactic;
  String _captainId = '';
  String _captainName = '';
  List<String> _setPieceTakers = []; // IDs de jugadores que tiran balón parado
  String _formation = '4-3-3';
  List<db.Player> _startingLineup = [];
  List<db.Player> _substitutes = [];
  int? _selectedPlayerIndex; // Index in _startingLineup for swapping
  int? _selectedSubstituteIndex; // Index in _substitutes for swapping
  bool _isLoading = true;
  bool _didLoad = false;
  Timer? _autoSaveTimer; // Timer cancelable para auto-guardado
  // AUTOSAVE-FLUSH-FIX: referencia cacheada al DataManager y flag de cambios
  // sin persistir. El debounce de 500ms se cancela en dispose(), así que
  // ajustar sliders y salir inmediatamente (back) PERDÍA los cambios sin
  // aviso. Ahora dispose lanza el guardado pendiente (fire-and-forget) usando
  // la referencia cacheada: no puede usar context porque el widget ya está
  // desmontado.
  DataManager? _cachedDataManager;
  bool _pendingAutosave = false;

  // Formations with positions (rotated 90° for horizontal pitch)
  // Solo formaciones base - la mentalidad ajusta las posiciones dinámicamente
  final Map<String, List<List<double>>> _formations = {
    '4-3-3': [
      [0.09, 0.50], // GK
      [0.21, 0.17], // LB
      [0.21, 0.37], // CB
      [0.21, 0.63], // CB
      [0.21, 0.83], // RB
      [0.43, 0.27], // LCM
      [0.38, 0.50], // CM
      [0.43, 0.73], // RCM
      [0.73, 0.17], // LW
      [0.81, 0.50], // ST
      [0.73, 0.83], // RW
    ],
    '4-2-3-1': [
      [0.09, 0.50], // GK
      [0.21, 0.17], // LB
      [0.21, 0.37], // CB
      [0.21, 0.63], // CB
      [0.21, 0.83], // RB
      [0.38, 0.37], // CDM
      [0.38, 0.63], // CDM
      [0.55, 0.50], // CAM
      [0.73, 0.17], // LW
      [0.81, 0.50], // ST
      [0.73, 0.83], // RW
    ],
    '4-4-2': [
      [0.09, 0.50], // GK
      [0.21, 0.17], // LB
      [0.21, 0.37], // CB
      [0.21, 0.63], // CB
      [0.21, 0.83], // RB
      [0.43, 0.17], // LM
      [0.43, 0.37], // CM
      [0.43, 0.63], // CM
      [0.43, 0.83], // RM
      [0.81, 0.37], // ST
      [0.81, 0.63], // ST
    ],
    '3-5-2': [
      [0.09, 0.50], // GK
      [0.21, 0.30], // CB
      [0.21, 0.50], // CB
      [0.21, 0.70], // CB
      [0.43, 0.17], // LWB
      [0.43, 0.37], // CM
      [0.38, 0.50], // CM
      [0.43, 0.63], // CM
      [0.43, 0.83], // RWB
      [0.81, 0.37], // ST
      [0.81, 0.63], // ST
    ],
    '3-4-3': [
      [0.09, 0.50], // GK
      [0.21, 0.30], // CB
      [0.21, 0.50], // CB
      [0.21, 0.70], // CB
      [0.43, 0.17], // LWB
      [0.43, 0.37], // CM
      [0.43, 0.63], // CM
      [0.43, 0.83], // RWB
      [0.73, 0.17], // LW
      [0.81, 0.50], // ST
      [0.73, 0.83], // RW
    ],
    '5-4-1': [
      [0.09, 0.50], // GK
      [0.21, 0.10], // LWB
      [0.21, 0.30], // CB
      [0.21, 0.50], // CB
      [0.21, 0.70], // CB
      [0.21, 0.90], // RWB
      [0.43, 0.27], // LDM
      [0.38, 0.50], // CDM
      [0.43, 0.73], // RDM
      [0.55, 0.50], // CAM
      [0.81, 0.50], // ST
    ],
    '3-2-4-1': [
      [0.09, 0.50], // GK
      [0.21, 0.30], // CB
      [0.21, 0.50], // CB
      [0.21, 0.70], // CB
      [0.38, 0.37], // CDM
      [0.38, 0.63], // CDM
      [0.43, 0.27], // LCM
      [0.55, 0.50], // CM
      [0.43, 0.73], // RCM
      [0.65, 0.50], // CAM
      [0.81, 0.50], // ST
    ],
    '4-1-4-1': [
      [0.09, 0.50], // GK
      [0.21, 0.17], // LB
      [0.21, 0.37], // CB
      [0.21, 0.63], // CB
      [0.21, 0.83], // RB
      [0.38, 0.50], // CDM
      [0.43, 0.27], // LCM
      [0.55, 0.50], // CM
      [0.43, 0.73], // RCM
      [0.65, 0.50], // CAM
      [0.81, 0.50], // ST
    ],
  };

  // Ajusta las posiciones según la mentalidad (tipo FIFA)
  List<List<double>> _getAdjustedPositions(String formation) {
    final basePositions = _formations[formation] ?? _formations['4-3-3']!;

    // Si es Equilibrada (1), devolver posiciones base
    if (_mentalidad == 1) {
      return basePositions;
    }

    // Calcular el factor de ajuste
    // Defensiva (0): retroceder ~20% en el eje X
    // Ofensiva (2): avanzar ~15% en el eje X
    final double factor = _mentalidad == 0 ? 0.80 : 1.15;

    return basePositions.asMap().entries.map((entry) {
      final index = entry.key;
      final pos = entry.value;

      // El portero (índice 0) no se mueve
      if (index == 0) {
        return pos;
      }

      // Ajustar posición X, manteniendo límites del campo
      double newX = pos[0] * factor;
      newX = newX.clamp(0.09, 0.91); // No salir del campo

      return [newX, pos[1]];
    }).toList();
  }

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    // AUTOSAVE-FLUSH-FIX: si hay un auto-guardado pendiente (debounce aún
    // vivo o fallido), persistirlo antes de morir. `unawaited` porque dispose
    // es síncrono; _saveTacticChanges usa _cachedDataManager y todos sus
    // toques de UI están protegidos con `mounted` (false aquí).
    _autoSaveTimer?.cancel();
    if (_pendingAutosave && _cachedDataManager != null) {
      unawaited(_saveTacticChanges());
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // AUTOSAVE-FLUSH-FIX: cachear el DataManager mientras el widget está
    // montado para poder guardar desde dispose() sin context.
    _cachedDataManager ??= DataManagerProvider.of(context);
    if (_didLoad) return;
    _didLoad = true;
    _initData();
  }

  Future<void> _initData() async {
    try {
      await _loadActiveTactic();
      await _loadPlayersForTactics();
    } catch (e) {
      // FIX-LOG: antes se tragaba el error y solo quedaba el estado de carga.
      AppLogger.error(
        'tactics: carga inicial de tácticas falló',
        exception: e,
        code: 'TACTICS_INIT_FAIL',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadActiveTactic() async {
    final dataManager = DataManagerProvider.of(context);
    final tactic = await dataManager.tacticsRepository.getActiveTactic();

    if (mounted) {
      setState(() {
        _activeTactic = tactic;
        if (tactic != null) {
          // Normalizar formación (eliminar sufijos Ofensivo/Defensivo)
          _formation = _normalizeFormation(tactic.formation);
          _mentalidad = _mentalidadFromString(tactic.mentalidad);
          _presion = tactic.presion;
          _amplitud = tactic.amplitud;
          _ritmo = tactic.ritmo;
        }
      });
    }
  }

  // Normaliza la formación eliminando sufijos Ofensivo/Defensivo
  String _normalizeFormation(String formation) {
    return formation
        .replaceAll(' Ofensivo', '')
        .replaceAll(' Defensivo', '')
        .trim();
  }

  int _mentalidadFromString(String m) {
    if (m == 'Defensiva') return 0;
    if (m == 'Equilibrada') return 1;
    return 2;
  }

  String _mentalidadToString(int m) {
    if (m == 0) return 'Defensiva';
    if (m == 1) return 'Equilibrada';
    return 'Ofensiva';
  }

  /// Valida que la alineación tenga exactamente 1 portero
  bool _hasValidGoalkeeper() {
    int gkCount = 0;
    for (final player in _startingLineup) {
      if (player.position == 'portero') {
        gkCount++;
      }
    }
    return gkCount == 1;
  }

  /// Valida que haya exactamente 11 jugadores en el once inicial
  bool _hasCompleteLineup() {
    return _startingLineup.length == 11;
  }

  /// FIX-AUDIT-A3: ahora retorna `true` solo si el guardado COMPLETÓ. Antes
  /// devolvía void y tragaba los fallos de validación, así que "Aplicar y
  /// Salir" cerraba la pantalla aunque no se hubiera guardado nada.
  Future<bool> _saveTacticChanges() async {
    // AUTOSAVE-FLUSH-FIX: usar la referencia cacheada; si aún no existe
    // (pantalla sin didChangeDependencies), resolverla desde el context.
    final dataManager = _cachedDataManager ??= DataManagerProvider.of(context);

    // Validar portero y once completo
    if (!_hasValidGoalkeeper()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('⚠️ Debes tener exactamente 1 portero en el campo'),
            backgroundColor: AppColors.red,
            duration: Duration(seconds: 3),
          ),
        );
      }
      return false; // No guardar si no hay portero válido
    }

    if (!_hasCompleteLineup()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('⚠️ Debes tener 11 jugadores en el once inicial'),
            backgroundColor: AppColors.red,
            duration: Duration(seconds: 3),
          ),
        );
      }
      return false; // No guardar si no hay 11 jugadores
    }

    try {
      String tacticId;
      if (_activeTactic != null) {
        tacticId = _activeTactic!.id;
        await dataManager.tacticsRepository.updateTactic(
          tacticId,
          formation: _formation,
          mentalidad: _mentalidadToString(_mentalidad),
          presion: _presion,
          amplitud: _amplitud,
          ritmo: _ritmo,
          // TACTICS-FIX: persistir capitán y lanzadores de balón parado.
          captainId: _captainId,
          setPieceTakers: _setPieceTakers.join(','),
        );
      } else {
        // Create new tactic
        tacticId = await dataManager.tacticsRepository.createTactic(
          name: 'Táctica Principal',
          formation: _formation,
          mentalidad: _mentalidadToString(_mentalidad),
          presion: _presion,
          amplitud: _amplitud,
          ritmo: _ritmo,
          isActive: true,
        );
        // Update local reference
        _activeTactic = await dataManager.tacticsRepository.getTactic(tacticId);
      }

      // Save player positions and lineup
      final List<db.PlayerPositionsCompanion> positions = [];
      for (int i = 0; i < _players.length; i++) {
        final marker = _players[i];
        if (marker.playerIndex != null &&
            marker.playerIndex! < _startingLineup.length) {
          final player = _startingLineup[marker.playerIndex!];
          positions.add(
            db.PlayerPositionsCompanion(
              playerId: drift.Value(player.id),
              positionX: drift.Value(marker.x),
              positionY: drift.Value(marker.y),
              playerNumber: drift.Value(marker.number),
            ),
          );
        }
      }

      await dataManager.tacticsRepository.savePlayerPositions(
        tacticId,
        positions,
      );
      // AUTOSAVE-FLUSH-FIX: guardado completado → no queda nada pendiente.
      _pendingAutosave = false;
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error saving tactic: $e')));
      }
      return false;
    }
  }

  // ── Load players from DB for tactics pitch ─────────────────────────────

  Future<void> _loadPlayersForTactics() async {
    final dataManager = DataManagerProvider.of(context);
    final gameState = await dataManager.gameStateRepository.getGameState();
    if (gameState == null) {
      return;
    }

    final allPlayers = await dataManager.playerRepository.getPlayersByTeam(
      gameState.teamId ?? '',
    );

    if (allPlayers.isEmpty) {
      return;
    }

    final tactic = await dataManager.tacticsRepository.getActiveTactic();
    List<db.PlayerPosition> savedPositions = [];
    if (tactic != null) {
      savedPositions = await dataManager.tacticsRepository.getPlayerPositions(
        tactic.id,
      );
      // TACTICS-FIX: restaurar capitán y lanzadores de balón parado guardados.
      _captainId = tactic.captainId ?? '';
      _setPieceTakers = (tactic.setPieceTakers ?? '')
          .split(',')
          .where((id) => id.isNotEmpty)
          .toList();
    }

    List<db.Player> starting = [];
    List<db.Player> subs = [];
    final markers = <_PlayerMarker>[];

    if (savedPositions.isNotEmpty) {
      // Restore from saved lineup
      for (int i = 0; i < savedPositions.length; i++) {
        final sp = savedPositions[i];
        final player = allPlayers.where((p) => p.id == sp.playerId).firstOrNull;
        if (player != null) {
          starting.add(player);
          final lastName = player.name.contains(' ')
              ? player.name.split(' ').last
              : player.name;
          markers.add(
            _PlayerMarker(
              number: sp.playerNumber ?? 0,
              name: lastName,
              x: sp.positionX,
              y: sp.positionY,
              isGoalkeeper: player.position == 'portero',
              playerIndex: starting.length - 1,
              position: player.position,
              positionDetail: player.positionDetail ?? '',
              rating: player.rating,
            ),
          );
        }
      }

      // If for some reason we have less than 11 (e.g. players were sold), fill up
      if (starting.length < 11) {
        final remaining = allPlayers
            .where((p) => !starting.contains(p))
            .toList();
        remaining.sort((a, b) => b.rating.compareTo(a.rating));

        final coords = _getAdjustedPositions(_formation);
        while (starting.length < 11 && remaining.isNotEmpty) {
          final p = remaining.removeAt(0);
          starting.add(p);
          final idx = starting.length - 1;
          final lastName = p.name.contains(' ')
              ? p.name.split(' ').last
              : p.name;
          markers.add(
            _PlayerMarker(
              number: idx + 1,
              name: lastName,
              x: coords[idx][0],
              y: coords[idx][1],
              isGoalkeeper: p.position == 'portero',
              playerIndex: idx,
              position: p.position,
              positionDetail: p.positionDetail ?? '',
              rating: p.rating,
            ),
          );
        }
      }

      // All other players are substitutes
      subs = allPlayers.where((p) => !starting.contains(p)).toList();
      subs.sort((a, b) => b.rating.compareTo(a.rating));
    } else {
      // Default: Select best 11 players by rating, organized by position
      final gks = allPlayers.where((p) => p.position == 'portero').toList()
        ..sort((a, b) => b.rating.compareTo(a.rating));
      final defs = allPlayers.where((p) => p.position == 'defensa').toList()
        ..sort((a, b) => b.rating.compareTo(a.rating));
      final mids = allPlayers.where((p) => p.position == 'medio').toList()
        ..sort((a, b) => b.rating.compareTo(a.rating));
      final fwds = allPlayers.where((p) => p.position == 'delantero').toList()
        ..sort((a, b) => b.rating.compareTo(a.rating));

      // Select based on formation numbers (first segment = DEF, last = FWD, middle = MID)
      final formParts = _formation
          .split('-')
          .map(int.tryParse)
          .whereType<int>()
          .toList();
      final defCount = formParts.isNotEmpty ? formParts.first : 4;
      final fwdCount = formParts.length > 1 ? formParts.last : 3;
      final midCount = formParts.length > 2
          ? formParts.sublist(1, formParts.length - 1).fold(0, (a, b) => a + b)
          : 3;
      starting = [
        if (gks.isNotEmpty) gks.first,
        ...defs.take(defCount),
        ...mids.take(midCount),
        ...fwds.take(fwdCount),
      ];

      // Fill to 11 if needed with remaining best players
      if (starting.length < 11) {
        final remaining =
            allPlayers.where((p) => !starting.contains(p)).toList()
              ..sort((a, b) => b.rating.compareTo(a.rating));
        starting.addAll(remaining.take(11 - starting.length));
      }

      // All others are subs, sorted by rating
      subs = allPlayers.where((p) => !starting.contains(p)).toList()
        ..sort((a, b) => b.rating.compareTo(a.rating));

      // Assign positions on field
      final coords = _getAdjustedPositions(_formation);
      for (int i = 0; i < 11 && i < starting.length; i++) {
        final p = starting[i];
        final lastName = p.name.contains(' ') ? p.name.split(' ').last : p.name;
        markers.add(
          _PlayerMarker(
            number: i + 1,
            name: lastName,
            x: coords[i][0],
            y: coords[i][1],
            isGoalkeeper: p.position == 'portero',
            playerIndex: i,
            position: p.position,
            positionDetail: p.positionDetail ?? '',
            rating: p.rating,
          ),
        );
      }
    }

    if (mounted) {
      final outfield = starting.where((p) => p.position != 'portero').toList();
      final captainFull = outfield.isNotEmpty ? outfield.first.name : '';
      final captainLast = captainFull.contains(' ')
          ? captainFull.split(' ').last
          : captainFull;

      setState(() {
        _startingLineup = starting;
        _substitutes = subs;
        _players = markers;
        // FIX-AUDIT-M12: fallback coherente nombre+ID SOLO si no hay capitán
        // guardado. Antes este bloque pisaba siempre _captainName con
        // outfield.first y nunca fijaba _captainId: la UI mostraba "(C)" en
        // un jugador que el diálogo de selección no reconocía (comparaba
        // contra _captainId=='') y guardar sin tocar persistía captainId
        // vacío. Con capitán guardado, el nombre ahora se deriva del ID.
        if (_captainId.isNotEmpty) {
          final cap = starting.where((p) => p.id == _captainId).firstOrNull;
          final capFull = cap?.name ?? '';
          _captainName = capFull.contains(' ')
              ? capFull.split(' ').last
              : capFull;
        } else if (outfield.isNotEmpty) {
          _captainId = outfield.first.id;
          _captainName = captainLast;
        }
      });
    }
  }

  // Player fractional positions (x, y) — center, relative to pitch size
  // x: 0.0 = left, 1.0 = right | y: 0.0 = top, 1.0 = bottom
  List<_PlayerMarker> _players = [];

  static const List<String> _mentalidades = [
    'Defensiva',
    'Equilibrada',
    'Ofensiva',
  ];

  static final List<_SliderConfig> _sliders = [
    _SliderConfig(
      label: 'Intensidad de Presión',
      field: 0,
      activeColor: AppColors.green,
      valueLabels: ['Baja', 'Media', 'Alta', 'Muy Alta'],
    ),
    _SliderConfig(
      label: 'Amplitud de Juego',
      field: 1,
      activeColor: AppColors.blue,
      valueLabels: ['Estrecho', 'Normal', 'Ancho', 'Muy Ancho'],
    ),
    _SliderConfig(
      label: 'Ritmo de Juego',
      field: 2,
      activeColor: AppColors.accent,
      valueLabels: ['Lento', 'Normal', 'Rápido', 'Muy Rápido'],
    ),
  ];

  double _sliderValue(int field) {
    if (field == 0) return _presion;
    if (field == 1) return _amplitud;
    return _ritmo;
  }

  void _setSlider(int field, double v) {
    setState(() {
      if (field == 0) _presion = v;
      if (field == 1) _amplitud = v;
      if (field == 2) _ritmo = v;
    });
    // Auto-save after a short delay (debounce, cancelable)
    _autoSaveTimer?.cancel();
    _pendingAutosave = true;
    _autoSaveTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) _saveTacticChanges();
    });
  }

  String _sliderLabel(_SliderConfig cfg) {
    final v = _sliderValue(cfg.field);
    if (v < 0.30) return cfg.valueLabels[0];
    if (v < 0.55) return cfg.valueLabels[1];
    if (v < 0.80) return cfg.valueLabels[2];
    return cfg.valueLabels[3];
  }

  Widget _buildExtraCard({
    required bool isDark,
    required Color surface,
    required Color divColor,
    required Color textPri,
    required Color textSec,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
  }) {
    final r = Responsive.of(context);
    return Container(
      padding: EdgeInsets.all(r.s(12)),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(r.cardRadius),
        border: Border.all(color: divColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: r.s(34),
            height: r.s(34),
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, color: iconColor, size: r.icon(18)),
          ),
          SizedBox(width: r.s(10)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: r.sp(11),
                    fontWeight: FontWeight.bold,
                    color: textPri,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: r.sp(9), color: textSec),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────── BOTTOM SECTION ───────────────────────

  Widget _buildBottomSection(
    BuildContext context,
    bool isDark,
    Color surface,
    Color divColor,
    Color textPri,
    Color textSec,
  ) {
    final r = Responsive.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(r.s(16), r.s(8), r.s(16), 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildMentalidad(isDark, surface, textPri, textSec),
          const SizedBox(height: 12),
          ..._sliders.map(
            (cfg) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildSlider(
                context,
                cfg,
                isDark,
                surface,
                textPri,
                textSec,
              ),
            ),
          ),
          const SizedBox(height: 2),
          _buildExtraCards(isDark, surface, divColor, textPri, textSec),
        ],
      ),
    );
  }

  Widget _buildMentalidad(
    bool isDark,
    Color surface,
    Color textPri,
    Color textSec,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Mentalidad',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: textPri,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _mentalidades[_mentalidad],
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: AppColors.div(context),
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.all(4),
          child: Row(
            children: List.generate(_mentalidades.length, (i) {
              final selected = _mentalidad == i;
              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _mentalidad = i;
                      _updatePlayerPositions(); // Actualizar posiciones al cambiar mentalidad
                      // Actualizar sliders con valores predefinidos por mentalidad
                      switch (i) {
                        case 0: // Defensiva
                          _presion = 0.75;
                          _amplitud = 0.35;
                          _ritmo = 0.30;
                          break;
                        case 1: // Equilibrada
                          _presion = 0.50;
                          _amplitud = 0.50;
                          _ritmo = 0.50;
                          break;
                        case 2: // Ofensiva
                          _presion = 0.35;
                          _amplitud = 0.75;
                          _ritmo = 0.70;
                          break;
                      }
                    });
                    _saveTacticChanges();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.3),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      _mentalidades[i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? Colors.white
                            : isDark
                            ? const Color(0xFF9CA3AF)
                            : const Color(0xFF6B7280),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildSlider(
    BuildContext context,
    _SliderConfig cfg,
    bool isDark,
    Color surface,
    Color textPri,
    Color textSec,
  ) {
    final value = _sliderValue(cfg.field);
    final label = _sliderLabel(cfg);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              cfg.label.toUpperCase(),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: textSec,
                letterSpacing: 0.6,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: textPri,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 5,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            activeTrackColor: cfg.activeColor,
            inactiveTrackColor: isDark
                ? const Color(0xFF374151)
                : const Color(0xFFE5E7EB),
            thumbColor: Colors.white,
            overlayColor: cfg.activeColor.withValues(alpha: 0.15),
          ),
          child: Slider(
            value: value,
            onChanged: (v) => _setSlider(cfg.field, v),
          ),
        ),
      ],
    );
  }

  Widget _buildExtraCards(
    bool isDark,
    Color surface,
    Color divColor,
    Color textPri,
    Color textSec,
  ) {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => _showSetPieceTakersDialog(
              context,
              isDark,
              surface,
              divColor,
              textPri,
              textSec,
            ),
            child: _buildExtraCard(
              isDark: isDark,
              surface: surface,
              divColor: divColor,
              textPri: textPri,
              textSec: textSec,
              icon: Icons.sports_soccer_rounded,
              iconBg: const Color(0xFF7C3AED).withValues(alpha: 0.18),
              iconColor: const Color(0xFF7C3AED),
              title: 'Balón Parado',
              subtitle: _setPieceTakers.isEmpty
                  ? 'Toca para asignar'
                  : '${_setPieceTakers.length} asignados',
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: () => _showCaptainDialog(
              context,
              isDark,
              surface,
              divColor,
              textPri,
              textSec,
            ),
            child: _buildExtraCard(
              isDark: isDark,
              surface: surface,
              divColor: divColor,
              textPri: textPri,
              textSec: textSec,
              icon: Icons.person_rounded,
              iconBg: AppColors.primary.withValues(alpha: 0.15),
              iconColor: AppColors.primary,
              title: 'Capitán',
              subtitle: _captainName.isEmpty
                  ? 'Toca para asignar'
                  : '$_captainName (C)',
            ),
          ),
        ),
      ],
    );
  }

  void _resetPositions() {
    final coords = _getAdjustedPositions(_formation);
    setState(() {
      for (int i = 0; i < _players.length && i < coords.length; i++) {
        _players[i] = _players[i].copyWith(x: coords[i][0], y: coords[i][1]);
      }
      _presion = 0.50;
      _amplitud = 0.50;
      _ritmo = 0.50;
      _mentalidad = 1;
      _selectedPlayerIndex = null; // Limpiar selección
    });
  }

  // ─────────────────────── FOOTER ───────────────────────

  Widget _buildFooter(
    BuildContext context,
    bool isDark,
    Color surface,
    Color divColor,
  ) {
    final bg = isDark ? AppColors.backgroundDark : AppColors.backgroundLight;
    final r = Responsive.of(context);
    return Container(
      color: bg,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(r.s(16), r.s(12), r.s(16), r.s(14)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _resetPositions,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textP(context),
                        side: BorderSide(color: divColor, width: 1.5),
                        padding: EdgeInsets.symmetric(vertical: r.s(14)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(r.cardRadius),
                        ),
                        backgroundColor: surface,
                      ),
                      icon: Icon(Icons.refresh_rounded, size: r.icon(20)),
                      label: Text(
                        'Restablecer',
                        style: TextStyle(
                          fontSize: r.sp(14),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: r.s(12)),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      // FIX-AUDIT-A3: esperar el guardado y salir SOLO si
                      // tuvo éxito. Antes se disparaba sin await y se hacía
                      // pop inmediato: si la validación fallaba (p. ej. XI
                      // sin portero) la pantalla se cerraba igual, el
                      // SnackBar aparecía sobre la pantalla anterior (fácil
                      // de perder) y el usuario creía que había aplicado los
                      // cambios.
                      onPressed: () async {
                        final saved = await _saveTacticChanges();
                        if (saved && context.mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: r.s(14)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(r.cardRadius),
                        ),
                        elevation: 4,
                        shadowColor: AppColors.primary.withValues(alpha: 0.4),
                      ),
                      icon: Icon(Icons.check_circle_rounded, size: r.icon(22)),
                      label: Text(
                        'Aplicar y Salir',
                        style: TextStyle(
                          fontSize: r.sp(14),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 100,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF4B5563)
                        : const Color(0xFFD1D5DB),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.backgroundDark : AppColors.backgroundLight;
    final surface = isDark ? AppColors.cardDark : AppColors.cardLight;
    final divColor = AppColors.div(context);
    final textPri = AppColors.textP(context);
    final textSec = AppColors.textS(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: _isLoading
            ? Center(child: CircularProgressIndicator(color: AppColors.primary))
            : Column(
                children: [
                  FmTopBar(
                    title: 'TÁCTICAS',
                    onBack: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          _buildFormationCard(
                            context,
                            isDark,
                            surface,
                            divColor,
                            textSec,
                          ),
                          _buildPitch(context),
                          _buildSubstitutes(
                            context,
                            isDark,
                            surface,
                            divColor,
                            textPri,
                            textSec,
                          ),
                          _buildBottomSection(
                            context,
                            isDark,
                            surface,
                            divColor,
                            textPri,
                            textSec,
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                  _buildFooter(context, isDark, surface, divColor),
                ],
              ),
      ),
      // ✅ Bottom Nav Bar ahora es global en MainNavigationScreen
      // Ya no se incluye aquí para evitar duplicados
    );
  }

  // ─────────────────────── FORMATION CARD ───────────────────────

  Widget _buildFormationCard(
    BuildContext context,
    bool isDark,
    Color surface,
    Color divColor,
    Color textSec,
  ) {
    final r = Responsive.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(r.s(16), r.s(8), r.s(16), r.s(4)),
      child: GestureDetector(
        onTap: _showFormationDialog,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: r.s(14), vertical: r.s(12)),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(r.cardRadius),
            border: Border.all(color: divColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Formación Actual',
                      style: TextStyle(fontSize: r.sp(11), color: textSec),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formation,
                      style: TextStyle(
                        fontSize: r.sp(18),
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: EdgeInsets.all(r.s(8)),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF374151)
                      : const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.expand_more_rounded,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFormationDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Seleccionar Formación'),
        content: RadioGroup<String>(
          groupValue: _formation,
          onChanged: (value) {
            if (value != null) {
              setState(() {
                _formation = value;
                _updatePlayerPositions();
              });
              _saveTacticChanges();
              Navigator.pop(ctx);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: _formations.keys.map((formation) {
              return ListTile(
                title: Text(formation),
                leading: Radio<String>(value: formation),
                onTap: () {
                  setState(() {
                    _formation = formation;
                    _updatePlayerPositions();
                  });
                  _saveTacticChanges();
                  Navigator.pop(ctx);
                },
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  void _updatePlayerPositions() {
    final coords = _getAdjustedPositions(_formation);
    debugPrint('✅ Updating player positions for formation: $_formation');

    setState(() {
      for (int i = 0; i < _players.length && i < coords.length; i++) {
        _players[i] = _players[i].copyWith(x: coords[i][0], y: coords[i][1]);
      }
    });

    // Auto-save the changes
    _autoSaveTimer?.cancel();
    _pendingAutosave = true;
    _autoSaveTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _saveTacticChanges();
    });
  }

  // ─────────────────────── PITCH ───────────────────────

  Widget _buildPitch(BuildContext context) {
    final r = Responsive.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(r.s(16), r.s(8), r.s(16), r.s(4)),
      child: AspectRatio(
        // FIX-AUDIT-M13: los ratios reservan ~30px extra de alto para los
        // nombres de la última línea. Antes el AspectRatio (4/3) fijaba el
        // alto exacto y el SizedBox interno (h+30) quedaba recortado: las
        // etiquetas de abajo se pintaban FUERA del campo (Clip.none) sobre
        // la tarjeta de suplentes.
        aspectRatio: r.isPhone ? 4 / 3.32 : 16 / 9.3,
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            const markerRadius = 22.0;

            return SizedBox(
              width: w,
              height: h,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // ── Pitch background + lines (clipped to rounded rect) ──
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: w,
                      height: h,
                      child: Stack(
                        children: [
                          _buildPitchBackground(w, h),
                          CustomPaint(
                            size: Size(w, h),
                            painter: _PitchLinesPainter(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // ── Drag hint ──
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(
                            Icons.touch_app_rounded,
                            color: Colors.white70,
                            size: 14,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Arrastrar',
                            style: TextStyle(color: Colors.white, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // ── Player markers (outside clip so labels never get cut off) ──
                  for (int i = 0; i < _players.length; i++)
                    _buildDraggableMarker(i, _players[i], w, h, markerRadius),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildPitchBackground(double w, double h) {
    return Container(
      width: w,
      height: h,
      color: const Color(0xFF263842),
      child: CustomPaint(size: Size(w, h), painter: _GridPainter()),
    );
  }

  Widget _buildDraggableMarker(
    int index,
    _PlayerMarker player,
    double pitchW,
    double pitchH,
    double radius,
  ) {
    final cx = player.x * pitchW;
    final cy = player.y * pitchH;
    final isSelected = _selectedPlayerIndex == player.playerIndex;
    // Simplified label: POR / DEF / CEN / DEL
    final positionLabel = PositionHelper.getGeneralPositionLabel(
      player.position,
    );
    final badgeColor = PositionHelper.getGeneralPositionColor(player.position);

    return Positioned(
      left: cx - (radius * 1.75),
      top: cy - radius,
      child: GestureDetector(
        onTap: () {
          setState(() {
            if (_selectedSubstituteIndex != null) {
              // Si hay un suplente seleccionado, hacer swap
              _swapPlayers(player.playerIndex!, _selectedSubstituteIndex!);
            } else {
              // Si no, seleccionar este titular
              _selectedPlayerIndex = player.playerIndex;
            }
          });
        },
        onPanUpdate: (details) {
          setState(() {
            final newX = ((player.x * pitchW + details.delta.dx) / pitchW)
                .clamp(0.05, 0.95);
            final newY = ((player.y * pitchH + details.delta.dy) / pitchH)
                .clamp(0.05, 0.95);
            _players[index] = _players[index].copyWith(x: newX, y: newY);
          });
        },
        child: SizedBox(
          width: radius * 3.5,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // ── Bubble with floating position badge ──
              SizedBox(
                width: radius * 2,
                height: radius * 2 + 7, // extra top space for badge overlap
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    // Circle
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        width: radius * 2,
                        height: radius * 2,
                        decoration: BoxDecoration(
                          color: player.isGoalkeeper
                              ? const Color(0xFFF59E0B)
                              : AppColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected
                                ? const Color(0xFF00FFFF)
                                : Colors.white,
                            width: isSelected ? 3 : 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 6,
                              offset: const Offset(0, 3),
                            ),
                            if (isSelected)
                              BoxShadow(
                                color: const Color(
                                  0xFF00FFFF,
                                ).withValues(alpha: 0.6),
                                blurRadius: 12,
                                spreadRadius: 2,
                              ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            '${player.number}',
                            style: TextStyle(
                              color: player.isGoalkeeper
                                  ? Colors.black
                                  : Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: player.number >= 10 ? 12 : 13,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Position badge floating on top edge
                    if (positionLabel.isNotEmpty)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: badgeColor,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.5),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: Text(
                              positionLabel,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 7.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.3,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // ── Name-only label (wider box → fewer truncations) ──
              const SizedBox(height: 2),
              Container(
                width: radius * 3.5,
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.3),
                    width: 0.5,
                  ),
                ),
                child: Text(
                  player.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _swapPlayers(int startingIndex, int subIndex) {
    if (startingIndex < 0 ||
        startingIndex >= _startingLineup.length ||
        subIndex < 0 ||
        subIndex >= _substitutes.length) {
      return;
    }

    // FIX-AUDIT-A4: impedir cualquier swap que deje el XI con != 1 portero.
    // Antes se permitía intercambiar libremente y luego TODOS los guardados
    // fallaban (_hasValidGoalkeeper bloquea sliders/formación/capitán/balón
    // parado también) → soft-lock hasta adivinar que había que rehacer el
    // cambio. Cubre ambas direcciones: sacar al GK sin meter otro, o meter un
    // 2º GK cuando ya hay uno. Si el XI ya estuviera roto (0 GK), sí se
    // permite meter un portero suplente para repararlo (gksAfter==1).
    final outgoing = _startingLineup[startingIndex];
    final incoming = _substitutes[subIndex];
    final gksBefore =
        _startingLineup.where((p) => p.position == 'portero').length;
    final gksAfter =
        gksBefore -
        (outgoing.position == 'portero' ? 1 : 0) +
        (incoming.position == 'portero' ? 1 : 0);
    if (gksAfter != 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            gksAfter < 1
                ? '⚠️ No puedes sacar al portero: intercámbialo por el portero suplente'
                : '⚠️ El once no puede tener más de un portero',
          ),
          backgroundColor: AppColors.red,
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }

    setState(() {
      // Swap players
      final temp = _startingLineup[startingIndex];
      _startingLineup[startingIndex] = _substitutes[subIndex];
      _substitutes[subIndex] = temp;

      // Update marker name, position and rating
      final newPlayer = _startingLineup[startingIndex];
      final lastName = newPlayer.name.contains(' ')
          ? newPlayer.name.split(' ').last
          : newPlayer.name;
      _players[startingIndex] = _players[startingIndex].copyWith(
        name: lastName,
        isGoalkeeper: newPlayer.position == 'portero',
        position: newPlayer.position,
        positionDetail: newPlayer.positionDetail ?? '',
        rating: newPlayer.rating,
      );

      _selectedPlayerIndex = null;
      _selectedSubstituteIndex = null;
    });
  }

  // ─────────────────────── SUBSTITUTES ───────────────────────

  Widget _buildSubstitutes(
    BuildContext context,
    bool isDark,
    Color surface,
    Color divColor,
    Color textPri,
    Color textSec,
  ) {
    final r = Responsive.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(r.s(16), r.s(4), r.s(16), 0),
      child: Container(
        padding: EdgeInsets.all(r.s(16)),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(r.cardRadius),
          border: Border.all(color: divColor, width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Suplentes',
              style: TextStyle(
                fontSize: r.sp(14),
                fontWeight: FontWeight.bold,
                color: textPri,
              ),
            ),
            SizedBox(height: r.s(4)),
            if (_selectedPlayerIndex != null ||
                _selectedSubstituteIndex != null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.swap_horiz_rounded,
                      color: AppColors.primary,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _selectedPlayerIndex != null
                            ? 'Toca un suplente para intercambiar'
                            : 'Toca un titular para intercambiar',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedPlayerIndex = null;
                          _selectedSubstituteIndex = null;
                        });
                      },
                      child: Icon(
                        Icons.close,
                        color: AppColors.primary,
                        size: 16,
                      ),
                    ),
                  ],
                ),
              ),
            SizedBox(height: r.s(12)),
            Wrap(
              spacing: r.s(8),
              runSpacing: r.s(8),
              children: _substitutes.asMap().entries.map((entry) {
                final index = entry.key;
                final player = entry.value;
                final lastName = player.name.contains(' ')
                    ? player.name.split(' ').last
                    : player.name;
                final posLabel = PositionHelper.getBestLabel(
                  player.position,
                  player.positionDetail,
                );
                final posColor = PositionHelper.getBestColor(
                  player.position,
                  player.positionDetail,
                );
                final isSelected = _selectedSubstituteIndex == index;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      if (_selectedPlayerIndex != null) {
                        _swapPlayers(_selectedPlayerIndex!, index);
                      } else if (isSelected) {
                        _selectedSubstituteIndex = null;
                      } else {
                        _selectedSubstituteIndex = index;
                      }
                    });
                  },
                  child: Container(
                    constraints: BoxConstraints(
                      maxWidth: r.isPhone
                          ? MediaQuery.of(context).size.width * 0.28
                          : r.s(140),
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: r.s(10),
                      vertical: r.s(8),
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          posColor.withValues(alpha: 0.10),
                          posColor.withValues(alpha: 0.05),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFF00FFFF)
                            : (_selectedPlayerIndex != null
                                  ? AppColors.primary
                                  : posColor.withValues(alpha: 0.3)),
                        width: (isSelected || _selectedPlayerIndex != null)
                            ? 2
                            : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: posColor,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            posLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: posColor,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: posColor.withValues(alpha: 0.3),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Text(
                                  player.rating.toString(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                lastName,
                                style: TextStyle(
                                  color: textPri,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────── CAPTAIN SELECTION ───────────────────────

  void _showCaptainDialog(
    BuildContext context,
    bool isDark,
    Color surface,
    Color divColor,
    Color textPri,
    Color textSec,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Seleccionar Capitán',
          style: TextStyle(color: textPri, fontWeight: FontWeight.bold),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: _startingLineup.length,
            itemBuilder: (context, index) {
              final player = _startingLineup[index];
              final isSelected = player.id == _captainId;

              return ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primary
                        : AppColors.primary.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      player.rating.toString(),
                      style: TextStyle(
                        color: isSelected ? Colors.white : textPri,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                title: Text(
                  player.name,
                  style: TextStyle(
                    color: textPri,
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
                subtitle: Text(
                  player.position.toUpperCase(),
                  style: TextStyle(color: textSec, fontSize: 12),
                ),
                trailing: isSelected
                    ? Icon(Icons.check_circle, color: AppColors.primary)
                    : null,
                onTap: () {
                  setState(() {
                    _captainId = player.id;
                    _captainName = player.name.contains(' ')
                        ? player.name.split(' ').last
                        : player.name;
                  });
                  _saveTacticChanges();
                  Navigator.pop(ctx);
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancelar', style: TextStyle(color: textSec)),
          ),
        ],
      ),
    );
  }

  // ─────────────────────── SET PIECE TAKERS ───────────────────────

  void _showSetPieceTakersDialog(
    BuildContext context,
    bool isDark,
    Color surface,
    Color divColor,
    Color textPri,
    Color textSec,
  ) {
    final tempSelection = List<String>.from(_setPieceTakers);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Lanzadores de Balón Parado',
            style: TextStyle(color: textPri, fontWeight: FontWeight.bold),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Selecciona hasta 4 jugadores',
                  style: TextStyle(color: textSec, fontSize: 13),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _startingLineup.length,
                    itemBuilder: (context, index) {
                      final player = _startingLineup[index];
                      final isSelected = tempSelection.contains(player.id);

                      return CheckboxListTile(
                        value: isSelected,
                        onChanged: (val) {
                          setDialogState(() {
                            if (val == true && tempSelection.length < 4) {
                              tempSelection.add(player.id);
                            } else if (val == false) {
                              tempSelection.remove(player.id);
                            }
                          });
                        },
                        title: Text(
                          player.name,
                          style: TextStyle(
                            color: textPri,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                        subtitle: Text(
                          '${player.position.toUpperCase()} - ${player.rating} OVR',
                          style: TextStyle(color: textSec, fontSize: 12),
                        ),
                        activeColor: AppColors.primary,
                        secondary: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.primary.withValues(alpha: 0.2)
                                : Colors.grey.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              player.rating.toString(),
                              style: TextStyle(
                                color: textPri,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancelar', style: TextStyle(color: textSec)),
            ),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _setPieceTakers = tempSelection;
                });
                _saveTacticChanges();
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}
