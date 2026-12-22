import 'package:flutter/material.dart';
import 'local/database.dart' as db;
import 'firebase/firebase_service.dart';
import 'repositories/player_repository.dart';
import 'repositories/game_state_repository.dart';
import 'repositories/user_profile_repository.dart';
import 'repositories/match_repository.dart';
import 'repositories/tactics_repository.dart';
import 'repositories/team_repository.dart';
import 'repositories/transaction_repository.dart';
import 'repositories/facilities_repository.dart';
import 'repositories/objectives_repository.dart';
import 'repositories/contract_repository.dart';
import 'repositories/transfer_offer_repository.dart';
import 'repositories/messages_repository.dart';
import 'repositories/news_repository.dart';
import 'repositories/youth_prospects_repository.dart';
import 'repositories/league_repository.dart';
import 'repositories/morale_repository.dart';
import 'repositories/competition_repository.dart';
import 'repositories/player_skills_repository.dart';
import 'repositories/player_relationships_repository.dart';
import 'repositories/player_loan_repository.dart';
import 'repositories/training_week_repository.dart';
import 'repositories/sponsorship_repository.dart';
import 'repositories/ticket_revenue_repository.dart';

class DataManager {
  static final DataManager _instance = DataManager._internal();
  factory DataManager() => _instance;
  DataManager._internal();

  // Constructor for testing (non-singleton)
  factory DataManager.test() => DataManager._test();
  DataManager._test() : _testMode = true;

  bool _testMode = false;

  late db.AppDatabase _database;
  late FirebaseService _firebaseService;
  late PlayerRepository _playerRepository;
  late GameStateRepository _gameStateRepository;
  late UserProfileRepository _userProfileRepository;
  late MatchRepository _matchRepository;
  late TacticsRepository _tacticsRepository;
  late TeamRepository _teamRepository;
  late TransactionRepository _transactionRepository;
  late FacilitiesRepository _facilitiesRepository;
  late ObjectivesRepository _objectivesRepository;
  late ContractRepository _contractRepository;
  late TransferOfferRepository _transferOfferRepository;
  late MessagesRepository _messagesRepository;
  late NewsRepository _newsRepository;
  late YouthProspectsRepository _youthProspectsRepository;
  late LeagueRepository _leagueRepository;
  late MoraleRepository _moraleRepository;
  late CompetitionRepository _competitionRepository;
  late PlayerSkillsRepository _playerSkillsRepository;
  late PlayerRelationshipsRepository _playerRelationshipsRepository;
  late PlayerLoanRepository _playerLoanRepository;
  late TrainingWeekRepository _trainingWeekRepository;
  late SponsorshipRepository _sponsorshipRepository;
  late TicketRevenueRepository _ticketRevenueRepository;

  bool _initialized = false;

  /// INIT-TOCTOU-FIX: promesa de inicialización memorizada. Antes el guard
  /// `if (_initialized) return` era síncrono: dos llamadas concurrentes
  /// pasaban ambas el check antes del primer await y la SEGUNDA recreaba la
  /// BD, filtrando la conexión de la primera. Con el Future cacheado, las
  /// llamadas concurrentes comparten la MISMA inicialización.
  Future<void>? _initFuture;

  // ── Initialize ────────────────────────────────────────────────────────────────

  Future<void> initialize() {
    if (_initialized) return Future.value();
    return _initFuture ??= () async {
      try {
        await _doInitialize();
      } catch (e) {
        // INIT-TOCTOU-FIX: no cachear FALLOS. El botón Reintentar de
        // ErrorApp re-ejecuta main() y debe poder lanzar una inicialización
        // nueva en lugar de recibir el mismo error cacheado para siempre.
        _initFuture = null;
        rethrow;
      }
    }();
  }

  Future<void> _doInitialize() async {

    // Initialize database
    // In test mode each DataManager.test() gets its own isolated connection
    // so tests cannot interfere with each other via a shared singleton.
    _database = _testMode ? db.AppDatabase.freshMemory() : db.AppDatabase();

    if (!_testMode) {
      // Initialize local identity service (id de usuario persistente)
      _firebaseService = FirebaseService();

      // Ensure there is always a local user id available
      await _firebaseService.ensureGuestUserId();

    } else {
      // Test mode: ids deterministas para tests
      _firebaseService = FirebaseService(testMode: true);
      await _firebaseService.ensureGuestUserId();
    }

    // Initialize repositories
    _playerRepository = PlayerRepository(
      database: _database,
      firebaseService: _testMode ? null : _firebaseService,
    );

    _gameStateRepository = GameStateRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _userProfileRepository = UserProfileRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _matchRepository = MatchRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _tacticsRepository = TacticsRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _teamRepository = TeamRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _transactionRepository = TransactionRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _facilitiesRepository = FacilitiesRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _objectivesRepository = ObjectivesRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _contractRepository = ContractRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _transferOfferRepository = TransferOfferRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _messagesRepository = MessagesRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _newsRepository = NewsRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _youthProspectsRepository = YouthProspectsRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _leagueRepository = LeagueRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _moraleRepository = MoraleRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _competitionRepository = CompetitionRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _playerSkillsRepository = PlayerSkillsRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _playerRelationshipsRepository = PlayerRelationshipsRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _playerLoanRepository = PlayerLoanRepository(
      database: _database,
      firebaseService: _firebaseService,
      playerRepo: _playerRepository,
    );

    _trainingWeekRepository = TrainingWeekRepository(
      database: _database,
      firebaseService: _firebaseService,
    );

    _sponsorshipRepository = SponsorshipRepository(
      database: _database,
    );

    _ticketRevenueRepository = TicketRevenueRepository(
      database: _database,
    );

    // POS-FIX: normaliza posiciones mezcladas (FIFA vs español) heredadas de
    // saves previos. Idempotente y barato; ver [normalizePlayerPositionsOn].
    await normalizePlayerPositionsOn(_database);

    _initialized = true;
  }

  // ── Data normalization ────────────────────────────────────────────────────

  /// POS-FIX: convierte players.position a las 4 posiciones generales en
  /// español ('portero','defensa','medio','delantero'). La cantera y el motor
  /// de ciclo de vida insertaban códigos FIFA ('GK','CB'...) que el desarrollo
  /// posicional y los filtros de tácticas no reconocían.
  /// Estático y con BD explícita para poder testearlo sin Firebase; corre en
  /// cada arranque porque los UPDATE son idempotentes.
  static Future<void> normalizePlayerPositionsOn(
    db.AppDatabase database,
  ) async {
    const updates = <String, List<String>>{
      'portero': ['GK', 'POR', 'GOALKEEPER'],
      'defensa': ['CB', 'LB', 'RB', 'LWB', 'RWB', 'DFC', 'DEF', 'DEFENDER'],
      'medio': [
        'CDM', 'CM', 'CAM', 'LM', 'RM', 'MC', 'MCD', 'MCO', 'MED', 'MIDFIELDER',
      ],
      'delantero': [
        'LW', 'RW', 'ST', 'CF', 'LF', 'RF', 'SS', 'DC', 'EI', 'ED', 'SD',
        'FW', 'FORWARD', 'STRIKER',
      ],
    };

    try {
      for (final entry in updates.entries) {
        final placeholders = List.filled(entry.value.length, '?').join(', ');
        await database.customStatement(
          'UPDATE players SET position = ? '
          'WHERE UPPER(TRIM(position)) IN ($placeholders) '
          'AND position != ?',
          [entry.key, ...entry.value, entry.key],
        );
      }
    } catch (e) {
      debugPrint('⚠️ Error normalizando posiciones: $e');
    }
  }

  // ── Getters ───────────────────────────────────────────────────────────────

  db.AppDatabase get database {
    _checkInitialized();
    return _database;
  }

  FirebaseService get firebaseService {
    _checkInitialized();
    return _firebaseService;
  }

  PlayerRepository get playerRepository {
    _checkInitialized();
    return _playerRepository;
  }

  UserProfileRepository get userProfileRepository {
    _checkInitialized();
    return _userProfileRepository;
  }

  GameStateRepository get gameStateRepository {
    _checkInitialized();
    return _gameStateRepository;
  }

  MatchRepository get matchRepository {
    _checkInitialized();
    return _matchRepository;
  }

  TacticsRepository get tacticsRepository {
    _checkInitialized();
    return _tacticsRepository;
  }

  TeamRepository get teamRepository {
    _checkInitialized();
    return _teamRepository;
  }

  TransactionRepository get transactionRepository {
    _checkInitialized();
    return _transactionRepository;
  }

  FacilitiesRepository get facilitiesRepository {
    _checkInitialized();
    return _facilitiesRepository;
  }

  ObjectivesRepository get objectivesRepository {
    _checkInitialized();
    return _objectivesRepository;
  }

  ContractRepository get contractRepository {
    _checkInitialized();
    return _contractRepository;
  }

  TransferOfferRepository get transferOfferRepository {
    _checkInitialized();
    return _transferOfferRepository;
  }

  MessagesRepository get messagesRepository {
    _checkInitialized();
    return _messagesRepository;
  }

  NewsRepository get newsRepository {
    _checkInitialized();
    return _newsRepository;
  }

  YouthProspectsRepository get youthProspectsRepository {
    _checkInitialized();
    return _youthProspectsRepository;
  }

  LeagueRepository get leagueRepository {
    _checkInitialized();
    return _leagueRepository;
  }

  MoraleRepository get moraleRepository {
    _checkInitialized();
    return _moraleRepository;
  }

  CompetitionRepository get competitionRepository {
    _checkInitialized();
    return _competitionRepository;
  }

  PlayerSkillsRepository get playerSkillsRepository {
    _checkInitialized();
    return _playerSkillsRepository;
  }

  PlayerRelationshipsRepository get playerRelationshipsRepository {
    _checkInitialized();
    return _playerRelationshipsRepository;
  }

  PlayerLoanRepository get playerLoanRepository {
    _checkInitialized();
    return _playerLoanRepository;
  }

  TrainingWeekRepository get trainingWeekRepository {
    _checkInitialized();
    return _trainingWeekRepository;
  }

  SponsorshipRepository get sponsorshipRepository {
    _checkInitialized();
    return _sponsorshipRepository;
  }

  TicketRevenueRepository get ticketRevenueRepository {
    _checkInitialized();
    return _ticketRevenueRepository;
  }

  void _checkInitialized() {
    if (!_initialized) {
      throw Exception('DataManager not initialized. Call initialize() first.');
    }
  }

  // ── Dispose ───────────────────────────────────────────────────────────────

  /// F3-13-FIX: marca primero `_initialized = false` para que un `initialize()`
  /// posterior (p. ej. tras `_restartApp()`, que vuelve a llamar a main())
  /// pueda re-inicializar el singleton aunque el cierre de la BD aún esté en
  /// vuelo. Antes este método existía pero NADIE lo llamaba: la conexión
  /// SQLite, el temporizador de auto-sync y las suscripciones quedaban
  /// abiertos al desmontar el árbol de la app.
  ///
  /// RESTART-FIX: tras cerrar la BD se olvida el singleton de AppDatabase
  /// (sin re-cerrarlo). Sin esto, tras ErrorApp → Reintentar el factory
  /// devolvía la instancia YA CERRADA y todas las queries lanzaban
  /// "database closed" → bucle infinito de ErrorApp.
  Future<void> dispose() async {
    _initialized = false;
    // INIT-TOCTOU-FIX: permitir que un initialize() posterior (reinicio)
    // lance una inicialización nueva en vez de reutilizar la promesa vieja.
    _initFuture = null;
    try {
      await _database.close();
    } finally {
      db.AppDatabase.forgetInstances();
    }
  }
}

// ── DataManager Provider ──────────────────────────────────────────────────

class DataManagerProvider extends InheritedWidget {
  final DataManager dataManager;

  const DataManagerProvider({
    super.key,
    required this.dataManager,
    required super.child,
  });

  static DataManager of(BuildContext context) {
    final provider = context
        .dependOnInheritedWidgetOfExactType<DataManagerProvider>();
    if (provider == null) {
      throw Exception('DataManagerProvider not found in widget tree');
    }
    return provider.dataManager;
  }

  @override
  bool updateShouldNotify(DataManagerProvider oldWidget) => false;
}
