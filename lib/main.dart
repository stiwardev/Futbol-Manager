import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'dart:async' show unawaited;
import 'core/theme/theme.dart';
import 'core/state/game_state.dart';
import 'core/state/auth_session.dart';
import 'core/state/auth_state_manager.dart';
import 'core/engine/financial_engine.dart';
import 'core/services/time_manager.dart';
import 'views/main_navigation_screen.dart';
import 'views/auth/auth_start_screen.dart';
import 'views/team_selection/country_team_selection_screen.dart';
import 'views/error_app.dart';
import 'data/data_manager.dart';
import 'data/local/database.dart' as db;
import 'models/models.dart' as models;
import 'core/logging/app_logger.dart';
import 'core/validation/data_coherence_validator.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // FIX-AUDIT-RELEASE: en release, silenciar TODOS los debugPrint (había
  // +300 repartidos por lib/ con datos de partido y estado). Los logs de
  // producción pasan por AppLogger, no por debugPrint.
  if (kReleaseMode) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }

  // Configure system UI (only for mobile/desktop)
  if (!kIsWeb) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );
  }

  // 🔥 HANDLER GLOBAL DE ERRORES - Captura excepciones inesperadas
  FlutterError.onError = (details) {
    AppLogger.error(
      'Uncaught Flutter Error',
      exception: details.exception,
      stackTrace: details.stack,
      code: 'FLUTTER_ERROR_GLOBAL',
    );
  };

  runApp(const FutbolManagerAppLoader());
}

class FutbolManagerAppLoader extends StatelessWidget {
  const FutbolManagerAppLoader({super.key});

  @override
  Widget build(BuildContext context) {
    // OFFLINE-ONLY: ErrorApp queda reservado para fallos del DataManager
    // (SQLite), que sí impiden jugar.
    return MaterialApp(
      title: 'Futbol Manager',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      home: FutureBuilder<DataManager>(
        future: _initializeApp(),
        builder: (context, snapshot) {
          // Si DataManager falla, mostrar ErrorApp
          if (snapshot.hasError) {
            return ErrorApp(
              error: snapshot.error.toString(),
              // C2-FIX: "Reintentar" reinicia la inicialización completa
              onRetry: _restartApp,
            );
          }

          if (snapshot.connectionState == ConnectionState.done &&
              snapshot.hasData) {
            return FutbolManagerApp(dataManager: snapshot.data!);
          }

          // Loading screen
          return Scaffold(
            backgroundColor: const Color(0xFF0A0E1A),
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.sports_soccer,
                        size: 64,
                        color: Colors.blue[300],
                      ),
                      const SizedBox(height: 24),
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(
                        'Cargando Futbol Manager...',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: Colors.white70),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<DataManager> _initializeApp() async {
    debugPrint('🔄 Iniciando DataManager...');
    // RESTART-FIX: un reintento desde ErrorApp re-ejecuta main() dentro del
    // mismo isolate, conservando los estáticos de los motores. Se limpian
    // aquí para que el arranque sea determinista.
    FinancialEngine.resetPersistentState();
    TimeManager.resetAiDedupeState();
    try {
      final dataManager = DataManager();
      await dataManager.initialize();

      // COHERENCE-ACTIVATE-FIX: ejecutar la validación de coherencia de datos
      // al arrancar. Antes DataCoherenceValidator no tenía NINGÚN llamador en
      // toda la app (código muerto). No bloquea el arranque: solo diagnostica
      // y loguea.
      unawaited(
        DataCoherenceValidator.runDatabaseValidation(dataManager.database)
            .then((errors) {
          if (errors.isNotEmpty) {
            AppLogger.warning(
              'Coherencia de datos: ${errors.length} problema(s) detectados',
            );
          }
        }),
      );

      debugPrint('✅ DataManager inicializado correctamente');
      return dataManager;
    } catch (e, stackTrace) {
      // FIX-LOG: visible también en release antes del rethrow a ErrorApp.
      AppLogger.error(
        'Error inicializando DataManager',
        exception: e,
        stackTrace: stackTrace,
        code: 'DATA_MANAGER_INIT_FAIL',
      );
      rethrow; // Propagar el error para que se muestre en ErrorApp
    }
  }

  /// C2-FIX: reinicia la app completa (usado por el botón Reintentar de ErrorApp).
  /// Limpia los errores anteriores para que el reintento pueda recuperarse de
  /// verdad.
  static void _restartApp() {
    main();
  }
}

class FutbolManagerApp extends StatefulWidget {
  final DataManager dataManager;

  const FutbolManagerApp({super.key, required this.dataManager});

  // ignore: library_private_types_in_public_api
  static _FutbolManagerAppState of(BuildContext context) =>
      context.findAncestorStateOfType<_FutbolManagerAppState>()!;

  // ignore: library_private_types_in_public_api
  static _FutbolManagerAppState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<_FutbolManagerAppState>();

  @override
  State<FutbolManagerApp> createState() => _FutbolManagerAppState();
}

class _FutbolManagerAppState extends State<FutbolManagerApp> {
  // FIX-AUDIT-BETA1: tema oscuro único en beta → el modo ya no cambia.
  final ThemeMode _themeMode = ThemeMode.dark;
  final GameState _gameState = GameState();
  final AuthStateManager _authStateManager = AuthStateManager();

  // NAV-CONTEXT-FIX: FutbolManagerAppLoader ya monta un MaterialApp propio, y
  // este widget monta OTRO dentro. Con Navigator.of(context) desde el estado
  // raíz (que vive POR ENCIMA del MaterialApp interno) se resolvía el
  // Navigator EXTERNO: startNewCareer apilaba CountryTeamSelectionScreen fuera
  // de DataManagerProvider → al confirmar equipo, DataManagerProvider.of()
  // lanzaba "not found" antes del try/catch (excepción tragada por el
  // framework) y la carrera nunca se creaba ("se selecciona pero no pasa
  // nada"). Con navigatorKey navegamos SIEMPRE por el Navigator interno.
  final GlobalKey<NavigatorState> _appNavigatorKey =
      GlobalKey<NavigatorState>();

  models.Team? _selectedTeam;
  bool _hasTeamSelected = false;

  @override
  void initState() {
    super.initState();
    _checkUserProfile();
  }

  @override
  void dispose() {
    // F3-13-FIX: cerrar la BD, parar el auto-sync y marcar no-inicializado al
    // desmontar el árbol (reinicio vía ErrorApp → _restartApp, cierre de la
    // app o teardown de tests). DataManager.dispose() nunca se llamaba antes:
    // la conexión SQLite y el temporizador de sync quedaban abiertos.
    // `unawaited` porque State.dispose es síncrono; dispose() ya marca
    // _initialized=false al inicio, así que un nuevo initialize() (tras
    // reiniciar) puede re-crear la conexión sin esperar al cierre.
    unawaited(widget.dataManager.dispose());
    super.dispose();
  }

  Future<void> _checkUserProfile() async {
    // Simplified check: just verify if there's a valid game state with a team
    try {
      final gameState = await widget.dataManager.gameStateRepository
          .getGameState();
      await _hydrateGameState(gameState);
      if (gameState != null && (gameState.teamId?.isNotEmpty ?? false)) {
        // Try to get the team to verify it exists
        final dbTeam = await widget.dataManager.teamRepository.getTeam(
          gameState.teamId!,
        );
        if (dbTeam != null) {
          // Create a basic Team model (we'll enhance this later if needed)
          final team = models.Team(
            id: dbTeam.id,
            name: dbTeam.name,
            shortName: dbTeam.name.length > 3
                ? dbTeam.name.substring(0, 3).toUpperCase()
                : dbTeam.name.toUpperCase(),
            // GEN-19-FIX: 'assets/images/default_crest.png' no existe; el campo
            // logoPath no se renderiza en ninguna vista, así que se deja vacío.
            logoPath: '', // Default logo for now
            stadium: 'Unknown Stadium', // We'll add this to database later
            primaryColor: Colors.blue,
            secondaryColor: Colors.white,
            country: dbTeam.country ?? 'Unknown',
            division: 'primera', // Default to primera division
          );

          setState(() {
            _hasTeamSelected = true;
            _selectedTeam = team;
          });

          debugPrint(
            '🔍 TEAM CHECK: SUCCESS - hasTeam=true, team=${team.name}',
          );
          return;
        }
      }
    } catch (e) {
      // FIX-LOG: visible también en release (antes solo debugPrint).
      AppLogger.error(
        'Hidratación de perfil: fallo al comprobar equipo del usuario',
        exception: e,
        code: 'TEAM_CHECK_FAIL',
      );
    }

    // No valid team found
    setState(() {
      _hasTeamSelected = false;
      _selectedTeam = null;
    });

    debugPrint('🔍 TEAM CHECK: NO TEAM - hasTeam=false');
  }

  void toggleTheme() {
    // FIX-AUDIT-BETA1: desactivado durante la beta (tema oscuro único).
    // Muchas vistas usan colores hardcodeados pensados para oscuro; el tema
    // claro quedaba roto. El switch de Ajustes ya no invoca este método.
  }

  bool get isDark => _themeMode == ThemeMode.dark;

  AuthSession? get session => _authStateManager.session;
  bool get hasSession => _authStateManager.hasSession;
  models.Team? get selectedTeam => _selectedTeam;
  bool get hasTeamSelected => _hasTeamSelected;

  Future<void> continueAsGuest() async {
    _authStateManager.continueAsGuest();
    // C1-FIX: comprobar si ya existe una partida para reanudarla. Antes la
    // sesión de invitado se creaba en memoria sin verificar el perfil, así que
    // cada reinicio caía en la selección de equipo y la confirmación
    // reseteaba la partida en silencio.
    await _checkUserProfile();
    // Nota: AuthStartScreen ya navega a CountryTeamSelectionScreen si el
    // invitado no tiene equipo (no duplicar aquí la navegación).
  }

  void setSelectedTeam(models.Team team) {
    setState(() {
      _selectedTeam = team;
      // BUGFIX: antes no se marcaba el flag y hasTeamSelected quedaba false
      // hasta el próximo _checkUserProfile; cualquier re-evaluación de las
      // rutas mandaba de vuelta a la pantalla de bienvenida con partida activa.
      _hasTeamSelected = true;
    });
    // BUGFIX-HIDRATACION: al crear una carrera a mitad de sesión (primera
    // partida o "Empezar nueva partida") el GameState en memoria seguía con
    // los defaults 618M/92%/88% o con los valores de la carrera anterior →
    // Infraestructura mostraba dinero/energía/aprobación falsos hasta
    // reiniciar. Se hidrata desde la BD recién escrita.
    unawaited(
      widget.dataManager.gameStateRepository
          .getGameState()
          .then(_hydrateGameState),
    );
  }

  /// GAMESTATE-FIX: hidrata el GameState en memoria con los valores reales de
  /// la BD. Antes se quedaba en €618M/92%/88% fijos → pantallas como
  /// Infraestructura (que usan GameStateScope) mostraban dinero incorrecto.
  Future<void> _hydrateGameState([db.GameState? gameState]) async {
    gameState ??= await widget.dataManager.gameStateRepository.getGameState();
    if (gameState == null || !mounted) return;
    _gameState.setFundsMillions(gameState.fundsMillions);
    _gameState.setEnergyPct(gameState.energyPct);
    _gameState.setApprovalPct(gameState.approvalPct);
  }

  /// OFFLINE-ONLY: borra TODOS los datos locales de partida (SQLite) y
  /// reinicia el estado en memoria para empezar una carrera desde cero.
  /// El mundo (equipos/jugadores) se re-semea desde assets al crearla.
  Future<void> startNewCareer() async {
    await widget.dataManager.database.clearAllData();
    // CAREER-RESET-FIX: los motores guardan estado estático que sobrevive al
    // borrado de la BD. Sin este reset, la carrera nueva heredaba recortes
    // salariales/restos financieros del club anterior (FinancialEngine) y el
    // dedupe de IA saltaba jornadas completas porque todas las carreras
    // nacen con la misma temporada hardcodeada ('2024/2025').
    FinancialEngine.resetPersistentState();
    TimeManager.resetAiDedupeState();
    if (!mounted) return;
    setState(() {
      _hasTeamSelected = false;
      _selectedTeam = null;
    });
    // NAV-BASE-FIX: antes se usaba pushAndRemoveUntil(..., (r) => false), lo
    // que DESTRUYÍA la ruta raíz (home) y convertía la pantalla de selección
    // en la nueva base del navegador. Al confirmar el nuevo equipo,
    // popUntil(isFirst) dejaba el navigator VACÍO: la carrera se creaba en BD
    // pero ninguna pantalla aparecía ("no pasa nada"). Con popUntil(isFirst)
    // + push normal, la selección vive ENCIMA del home; el home (que ya
    // muestra la bienvenida porque _hasTeamSelected=false) se intercambia solo
    // a MainNavigationScreen cuando el confirm llama a setSelectedTeam.
    final nav = _appNavigatorKey.currentState!;
    nav.popUntil((route) => route.isFirst);
    await nav.push<void>(
      MaterialPageRoute(
        builder: (context) => const CountryTeamSelectionScreen(),
      ),
    );
  }

  /// OFFLINE-ONLY: "cerrar sesión" = reiniciar al estado inicial local
  /// (sin sesión y sin equipo) para volver a la pantalla de bienvenida.
  Future<void> signOut() async {
    _authStateManager.signOut();
    if (!mounted) return;
    setState(() {
      _hasTeamSelected = false;
      _selectedTeam = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return DataManagerProvider(
      dataManager: widget.dataManager,
      child: GameStateScope(
        state: _gameState,
        child: AuthStateScope(
          state: _authStateManager,
          child: MaterialApp(
            navigatorKey: _appNavigatorKey,
            title: 'Futbol Manager',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            // FIX-AUDIT-BETA1: tema oscuro único durante la beta.
            themeMode: ThemeMode.dark,
            home: hasSession && hasTeamSelected
                ? const MainNavigationScreen()
                : const AuthStartScreen(),
            routes: {
              '/home': (context) => hasSession && hasTeamSelected
                  ? const MainNavigationScreen()
                  : const AuthStartScreen(),
            },
          ),
        ),
      ),
    );
  }
}
