import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import 'interfaces.dart';

/// ============================================================================
/// DEPENDENCY INJECTION CONTAINER
///
/// Service locator pattern for managing service instances and their
/// dependencies. This enables loose coupling and easier testing.
///
/// Usage:
/// ```dart
/// // Initialize once in main()
/// ServiceLocator.initialize(dataManager);
///
/// // Use anywhere in the app
/// final matchService = ServiceLocator.matchService;
/// final transferService = ServiceLocator.transferService;
/// ```
///
/// IMPORTANT: Maintains backward compatibility by allowing null access
/// for services not yet refactored. New code should require services.
/// ============================================================================

class ServiceLocator {
  static final ServiceLocator _instance = ServiceLocator._internal();

  // Service instances
  late MatchService _matchService;
  late TransferService _transferService;
  late DevelopmentEngine _developmentEngine;
  late FinancialSystem _financialSystem;
  late MoraleService _moraleService;
  late ScoutingService _scoutingService;
  late WorldHistoryService _worldHistoryService;

  // Track initialization status
  bool _isInitialized = false;

  factory ServiceLocator() {
    return _instance;
  }

  ServiceLocator._internal();

  /// Initialize the service locator with all dependencies
  ///
  /// Parameters:
  /// - [dataManager]: The main data manager for repository access
  ///
  /// This must be called once during app startup, typically in main()
  /// after DataManager initialization completes.
  static Future<void> initialize(DataManager dataManager) async {
    _instance._initialize(dataManager);
  }

  /// Internal initialization - called by the public initialize method
  void _initialize(DataManager dataManager) {
    // GEN-13-FIX: antes llamaba a _create*Service() que lanzaban
    // UnimplementedError (bomba latente: cualquier llamada a
    // ServiceLocator.initialize() crasheaba en arranque). Los servicios
    // reales se registran vía ServiceLocator.registerService
    // (ServiceFactory.initializeServices) o se inyectan directamente en cada
    // pantalla/servicio. Esta ruta queda como no-op documentado y no marca
    // _isInitialized (los getters siguen lanzando un StateError claro).
    if (kDebugMode) {
      debugPrint(
        '⚠️ ServiceLocator._initialize es un no-op: use '
        'ServiceFactory.initializeServices o inyección directa de servicios.',
      );
    }
  }

  /// Check if a service is available
  static bool isInitialized() => _instance._isInitialized;

  /// ── MATCH SERVICE ──────────────────────────────────────────────────
  /// Service for simulating football matches
  static MatchService get matchService {
    if (!_instance._isInitialized) {
      throw StateError(
        'ServiceLocator not initialized. Call ServiceLocator.initialize() first.',
      );
    }
    return _instance._matchService;
  }

  /// ── TRANSFER SERVICE ───────────────────────────────────────────────
  /// Service for managing AI player transfers
  static TransferService get transferService {
    if (!_instance._isInitialized) {
      throw StateError(
        'ServiceLocator not initialized. Call ServiceLocator.initialize() first.',
      );
    }
    return _instance._transferService;
  }

  /// ── DEVELOPMENT ENGINE ─────────────────────────────────────────────
  /// Engine for player development and progression
  static DevelopmentEngine get developmentEngine {
    if (!_instance._isInitialized) {
      throw StateError(
        'ServiceLocator not initialized. Call ServiceLocator.initialize() first.',
      );
    }
    return _instance._developmentEngine;
  }

  /// ── FINANCIAL SYSTEM ───────────────────────────────────────────────
  /// System for team financial management
  static FinancialSystem get financialSystem {
    if (!_instance._isInitialized) {
      throw StateError(
        'ServiceLocator not initialized. Call ServiceLocator.initialize() first.',
      );
    }
    return _instance._financialSystem;
  }

  /// ── MORALE SERVICE ─────────────────────────────────────────────────
  /// Service for managing team and player morale
  static MoraleService get moraleService {
    if (!_instance._isInitialized) {
      throw StateError(
        'ServiceLocator not initialized. Call ServiceLocator.initialize() first.',
      );
    }
    return _instance._moraleService;
  }

  /// ── SCOUTING SERVICE ───────────────────────────────────────────────
  /// Service for player discovery and recommendations
  static ScoutingService get scoutingService {
    if (!_instance._isInitialized) {
      throw StateError(
        'ServiceLocator not initialized. Call ServiceLocator.initialize() first.',
      );
    }
    return _instance._scoutingService;
  }

  /// ── WORLD HISTORY SERVICE ─────────────────────────────────────────
  /// Service for historical records and world state
  static WorldHistoryService get worldHistoryService {
    if (!_instance._isInitialized) {
      throw StateError(
        'ServiceLocator not initialized. Call ServiceLocator.initialize() first.',
      );
    }
    return _instance._worldHistoryService;
  }

  /// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░────────────
  /// GEN-13-FIX: las antiguas fábricas privadas (_createMatchService etc.)
  /// lanzaban UnimplementedError y fueron ELIMINADAS (nadie las usaba; eran
  /// una bomba latente). Los servicios reales se inyectan o registran vía
  /// registerService.
  /// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░────────────

  /// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░───────────────────
  /// SERVICE REGISTRATION - Alternative registration method for testing
  /// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░───────────────────

  /// Register a custom service instance (useful for testing)
  ///
  /// Parameters:
  /// - [service]: The service instance to register
  /// - [type]: The service type (MatchService, TransferService, etc.)
  ///
  /// Example:
  /// ```dart
  /// // In tests:
  /// ServiceLocator.register(MockMatchService(), 'MatchService');
  /// ```
  static void registerService(dynamic service, String type) {
    if (!_instance._isInitialized) {
      _instance._isInitialized = true;
    }

    switch (type.toLowerCase()) {
      case 'matchservice':
        _instance._matchService = service as MatchService;
        break;
      case 'transferservice':
        _instance._transferService = service as TransferService;
        break;
      case 'developmentengine':
        _instance._developmentEngine = service as DevelopmentEngine;
        break;
      case 'financialsystem':
        _instance._financialSystem = service as FinancialSystem;
        break;
      case 'moraleservice':
        _instance._moraleService = service as MoraleService;
        break;
      case 'scoutingservice':
        _instance._scoutingService = service as ScoutingService;
        break;
      case 'worldhistoryservice':
        _instance._worldHistoryService = service as WorldHistoryService;
        break;
      default:
        throw ArgumentError('Unknown service type: $type');
    }
  }

  /// Reset the service locator (useful for testing)
  @visibleForTesting
  static void reset() {
    _instance._isInitialized = false;
  }
}
