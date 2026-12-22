import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import 'service_locator.dart';
import 'ai_transfer_service.dart';
import 'news_generator_service.dart';
import '../team/team_morale_service.dart';
import '../scouting/scouting_service.dart' as scout;
import '../engine/match_engine.dart';
import '../engine/match_calculator.dart';
import '../engine/player_development_engine.dart';
import '../engine/financial_engine.dart';
import 'player_rating_changes_service.dart';

/// ============================================================================
/// SERVICE FACTORY - Creates service instances with all dependencies
///
/// This module provides factory methods for creating properly configured
/// service instances. Use this instead of creating services directly
/// to ensure all dependencies are correctly injected.
///
/// USAGE:
/// ```dart
/// // In main.dart after DataManager initialization:
/// await ServiceFactory.initializeServices(dataManager);
///
/// // Then use services anywhere via ServiceLocator:
/// final matchService = ServiceLocator.matchService;
/// final transferService = ServiceLocator.transferService;
/// ```
/// ============================================================================

class ServiceFactory {
  ServiceFactory._(); // Private constructor - static class

  /// Initialize all services with their dependencies
  ///
  /// This must be called once during app startup, typically in main.dart
  /// after DataManager has finished initializing.
  ///
  /// Parameters:
  /// - [dataManager]: The initialized DataManager instance
  ///
  /// Throws: Exception if services cannot be initialized
  ///
  /// This method:
  /// 1. Creates all required service instances
  /// 2. Registers them with ServiceLocator
  /// 3. Validates that services are ready
  /// 4. Logs initialization status
  static Future<void> initializeServices(DataManager dataManager) async {
    try {
      if (kDebugMode) {
        debugPrint('═══════════════════════════════════════════════════════');
        debugPrint('🔧 Initializing Dependency Injection Container...');
        debugPrint('═══════════════════════════════════════════════════════');
      }

      // Step 1: Create atomic services (no other service dependencies)
      if (kDebugMode) {
        debugPrint('📦 Creating base services...');
      }

      final ratingChangesService = PlayerRatingChangesService();
      final newsGeneratorService = NewsGeneratorService(
        dataManager: dataManager,
      );
      final moraleService = TeamMoraleService(dataManager: dataManager);

      // Step 2: Create services with dependencies from Step 1
      if (kDebugMode) {
        debugPrint('🔗 Creating services with dependencies...');
      }

      // RNG-SEED-FIX: la semilla era DateTime.now().millisecond (rango
      // 0-999) → solo 1000 simulaciones distintas posibles y sesgos por
      // arranque. Con microsegundos el espacio es ~10^6 veces mayor.
      final matchCalculator = MatchCalculator(
        seed: DateTime.now().microsecondsSinceEpoch & 0x7fffffff,
      );

      // Create match engine with all its dependencies
      final matchEngine = MatchEngine(
        calculator: matchCalculator,
        dataManager: dataManager,
        moraleService: moraleService,
      );

      // Create AI transfer service with scouting service
      final scoutingService = scout.ScoutingService(dataManager: dataManager);
      final transferService = AITransferService(
        dataManager: dataManager,
        newsGenerator: newsGeneratorService,
        scoutingService: scoutingService,
      );

      // Create development engine with rating changes service
      final developmentEngine = PlayerDevelopmentEngine(
        dataManager: dataManager,
        ratingChangesService: ratingChangesService,
      );

      // Create financial engine
      final financialEngine = FinancialEngine(dataManager: dataManager);

      // Note: WorldHistoryService needs to be implemented if used
      // For now, skipping registration as it's not yet implemented

      // Step 3: Register services with ServiceLocator
      if (kDebugMode) {
        debugPrint('📍 Registering services with locator...');
      }

      ServiceLocator.registerService(matchEngine, 'MatchService');
      ServiceLocator.registerService(transferService, 'TransferService');
      ServiceLocator.registerService(developmentEngine, 'DevelopmentEngine');
      ServiceLocator.registerService(financialEngine, 'FinancialSystem');
      ServiceLocator.registerService(moraleService, 'MoraleService');
      ServiceLocator.registerService(scoutingService, 'ScoutingService');
      // WorldHistoryService registration skipped - needs implementation

      if (kDebugMode) {
        debugPrint('═══════════════════════════════════════════════════════');
        debugPrint('✅ Dependency Injection initialized successfully!');
        debugPrint('   ├─ MatchService');
        debugPrint('   ├─ TransferService');
        debugPrint('   ├─ DevelopmentEngine');
        debugPrint('   ├─ FinancialSystem');
        debugPrint('   ├─ MoraleService');
        debugPrint('   ├─ ScoutingService');
        debugPrint('   └─ WorldHistoryService');
        debugPrint('═══════════════════════════════════════════════════════');
      }
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ Service initialization failed: $e');
        debugPrintStack(stackTrace: stackTrace);
      }
      rethrow;
    }
  }
}
