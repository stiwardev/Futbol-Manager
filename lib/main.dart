import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'dart:async' show unawaited;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'core/theme/theme.dart';
import 'core/state/game_state.dart';
import 'core/state/auth_session.dart';
import 'core/state/auth_state_manager.dart';
import 'views/main_navigation_screen.dart';
import 'views/auth/auth_start_screen.dart';
import 'views/team_selection/country_team_selection_screen.dart';
import 'views/error_app.dart';
import 'data/data_manager.dart';
import 'data/firebase/firebase_config.dart';
import 'models/models.dart' as models;
import 'core/logging/app_logger.dart';

// Estado de la nube resuelto una vez en main() y usado por el loader.
// FIX-OFFLINE-FALLBACK: si Firebase no está configurado (placeholders), la
// plataforma no está soportada o initializeApp lanza, la app ARRANCA IGUAL
// en modo offline/invitado con un aviso; antes se bloqueaba todo tras
// ErrorApp aunque el juego es 100% local. ErrorApp ahora solo aparece si
// falla el DataManager (SQLite), que sí impide jugar.
bool _cloudAvailable = false;
String? _cloudIssue;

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

  await _initFirebase();

  // 🔥 HANDLER GLOBAL DE ERRORES - Captura excepciones inesperadas
  FlutterError.onError = (details) {
    AppLogger.error(
      'Uncaught Flutter Error',
      exception: details.exception,
      stackTrace: details.stack,
      code: 'FLUTTER_ERROR_GLOBAL',
    );
  };

  runApp(
    FutbolManagerAppLoader(
      cloudAvailable: _cloudAvailable,
      cloudIssue: _cloudIssue,
    ),
  );
}

Future<void> _initFirebase() async {
  // F3-FIX: si main() se re-ejecuta (botón Reintentar de ErrorApp), Firebase
  // ya puede estar inicializado; llamar initializeApp de nuevo lanzaría
  // 'duplicate-app'.
  if (!FirebaseConfig.isCloudAvailable) return; // motivo ya logueado
  if (Firebase.apps.isNotEmpty) {
    debugPrint('✅ Firebase ya inicializado, omitiendo init');
    _cloudAvailable = true;
    return;
  }
  try {
    await Firebase.initializeApp(options: FirebaseConfig.platformOptions);
    _cloudAvailable = true;
    debugPrint('✅ Firebase initialized successfully');
  } catch (e, stackTrace) {
    debugPrint('❌ Firebase initialization failed: $e');
    debugPrint('Stack trace: $stackTrace');
    _cloudIssue = e.toString();
    // No relanzamos: la app continúa en modo offline.
  }
}

class FutbolManagerAppLoader extends StatelessWidget {
  final bool cloudAvailable;
  final String? cloudIssue;

  const FutbolManagerAppLoader({
    super.key,
    required this.cloudAvailable,
    this.cloudIssue,
  });

  @override
  Widget build(BuildContext context) {
    // FIX-OFFLINE-FALLBACK: un fallo de Firebase ya NO bloquea la app; se
    // degrada a modo offline (ver _initFirebase). ErrorApp queda reservado
    // para fallos del DataManager, que sí impiden jugar.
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
              isFirebaseError: false,
              // C2-FIX: "Reintentar" reinicia la inicialización completa
              onRetry: _restartApp,
            );
          }

          if (snapshot.connectionState == ConnectionState.done &&
              snapshot.hasData) {
            return FutbolManagerApp(
              dataManager: snapshot.data!,
              cloudAvailable: cloudAvailable,
              cloudIssue: cloudIssue,
            );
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
    try {
      final dataManager = DataManager();
      await dataManager.initialize();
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
  /// verdad. FIX-OFFLINE-FALLBACK: también re-evalúa la disponibilidad de la
  /// nube (FirebaseConfig cachea su decisión, hay que invalidarla).
  static void _restartApp() {
    _cloudAvailable = false;
    _cloudIssue = null;
    FirebaseConfig.resetCache();
    main();
  }
}

class FutbolManagerApp extends StatefulWidget {
  final DataManager dataManager;

  /// FIX-OFFLINE-FALLBACK: false cuando la nube no está disponible
  /// (sin configurar, plataforma sin soporte o error de inicialización).
  /// Default true para que los tests que montan este widget directamente
  /// no vean banners/avisos offline.
  final bool cloudAvailable;

  final String? cloudIssue;

  const FutbolManagerApp({
    super.key,
    required this.dataManager,
    this.cloudAvailable = true,
    this.cloudIssue,
  });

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
  models.Team? _selectedTeam;
  bool _hasTeamSelected = false;

  @override
  void initState() {
    super.initState();
    _restoreFirebaseSession();
    _checkUserProfile();
  }

  // AUTH-FIX: Firebase restaura el usuario persistido automáticamente al
  // arrancar; sin esto la UI mostraba "No autenticado" aunque hubiera sesión.
  void _restoreFirebaseSession() {
    final user = widget.dataManager.firebaseService.currentUser;
    if (user != null && !user.isAnonymous && user.email?.isNotEmpty == true) {
      _authStateManager.signInWithEmail(user.email!);
    }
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
      // GAMESTATE-FIX: hidratar el GameState en memoria con los valores reales
      // de la BD. Antes se quedaba en €618M/92%/88% fijos → pantallas como
      // Infraestructura (que usan GameStateScope) mostraban dinero incorrecto.
      if (gameState != null) {
        _gameState.setFundsMillions(gameState.fundsMillions);
        _gameState.setEnergyPct(gameState.energyPct);
        _gameState.setApprovalPct(gameState.approvalPct);
      }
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
  bool get cloudAvailable => widget.cloudAvailable;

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
    });
  }

  /// AUTH-FIX: autenticación real contra Firebase Auth. Devuelve null en caso
  /// de éxito o un mensaje de error listo para mostrar al usuario.
  Future<String?> signInWithEmail(String email, String password) {
    return _authenticateWithEmail(
      () => widget.dataManager.firebaseService.signInWithEmailAndPassword(
        email,
        password,
      ),
      email,
    );
  }

  Future<String?> registerWithEmail(String email, String password) {
    return _authenticateWithEmail(
      () => widget.dataManager.firebaseService.createUserWithEmailAndPassword(
        email,
        password,
      ),
      email,
    );
  }

  Future<String?> _authenticateWithEmail(
    Future<UserCredential?> Function() action,
    String email,
  ) async {
    // FIX-OFFLINE-FALLBACK: sin nube no tiene sentido intentar el login
    // (fallaría con un error de red confuso). Mensaje claro + invitado.
    if (!widget.cloudAvailable) {
      return 'La nube no está disponible en esta instalación '
          '(sin configurar o sin conexión). Puedes jugar como invitado: '
          'tu progreso se guarda en este dispositivo.';
    }
    try {
      final credential = await action();
      final user = credential?.user;
      if (user == null) {
        return 'No se pudo iniciar sesión. Intenta de nuevo.';
      }

      // La partida local del invitado se reasigna al uid real para no perderla.
      await widget.dataManager.migrateGuestDataToUser(user.uid);
      unawaited(widget.dataManager.syncService.syncAll());

      _authStateManager.signInWithEmail(email);

      await _checkUserProfile();
      if (!hasTeamSelected && mounted) {
        await _showTeamSelectionScreen();
        await _checkUserProfile();
      }
      return null;
    } on FirebaseAuthException catch (e) {
      // FIX-LOG: visible también en release.
      AppLogger.warning(
        'Auth: error de autenticación (${e.code}): ${e.message}',
      );
      return _authErrorMessage(e);
    } catch (e) {
      AppLogger.error(
        'Auth: error autenticando usuario',
        exception: e,
        code: 'AUTH_SIGNIN_FAIL',
      );
      return 'No hay conexión con el servidor. Intenta más tarde.';
    }
  }

  String _authErrorMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'El formato del email no es válido.';
      case 'user-not-found':
        return 'No existe una cuenta con ese email. Crea una cuenta primero.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email o contraseña incorrectos.';
      case 'user-disabled':
        return 'Esta cuenta fue deshabilitada.';
      case 'email-already-in-use':
        return 'Ya existe una cuenta con ese email. Inicia sesión.';
      case 'weak-password':
        return 'La contraseña debe tener al menos 6 caracteres.';
      case 'too-many-requests':
        return 'Demasiados intentos. Espera un momento e intenta de nuevo.';
      case 'network-request-failed':
        return 'Sin conexión a internet. Revisa tu red.';
      case 'operation-not-allowed':
      case 'configuration-not-found':
        return 'El login con email aún no está habilitado en Firebase Console '
            '(Authentication → Sign-in method → Email/Password → Enable). '
            'Mientras tanto puedes jugar como invitado.';
      default:
        return 'Error de autenticación: ${e.message ?? e.code}';
    }
  }

  Future<void> _showTeamSelectionScreen() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => const CountryTeamSelectionScreen(),
      ),
    );
  }

  Future<void> signOut() async {
    await widget.dataManager.firebaseService.signOut();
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
