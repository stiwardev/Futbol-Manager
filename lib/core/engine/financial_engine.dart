import 'package:flutter/foundation.dart';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;
import '../services/interfaces.dart';
import '../services/sponsorship_service.dart';
import '../services/ticket_revenue_service.dart';
import '../services/game_clock.dart';
import '../logging/app_logger.dart';

/// Financial Management System
///
/// Manages team economics:
/// - Weekly income from matches, TV rights, sponsors
/// - Weekly expenses for salaries and facilities
/// - Budget tracking and sustainability checks
/// - Financial transaction logging
///
/// This class implements [FinancialSystem] interface for dependency injection.
///
/// ARCHITECTURE NOTES:
/// - Simple, focused responsibility (finances only)
/// - No external dependencies beyond DataManager
/// - All calculations are clearly named and documented
/// - Maintains financial audit trail
///
/// USAGE:
/// ```dart
/// final finances = FinancialEngine(dataManager: dataManager);
/// final income = await finances.calculateWeeklyIncome(teamId);
/// final expenses = await finances.calculateWeeklyExpenses(teamId);
/// await finances.processWeeklyFinances(teamId);
/// ```
class FinancialEngine implements FinancialSystem {
  final DataManager _dataManager;

  // SPON/TICKETS-FIX: servicios reales de patrocinios y taquilla (antes eran
  // código muerto y el motor usaba hardcodes por posición).
  final SponsorshipService _sponsorshipService;
  final TicketRevenueService _ticketRevenueService;

  /// SPON-FIX: resto de pago en MILES de € por equipo. Los contratos pagan
  /// €K/semana pero fundsMillions es entero → el resto (<1M) se acumula aquí
  /// para la semana siguiente (la media pagada es exactamente anual/52).
  static final Map<String, int> _sponsorshipRemainderK = {};

  /// FIN-06-FIX-B: resto de nómina en MILES de € por equipo (misma técnica
  /// que patrocinios): los contratos pagan €/semana pero fundsMillions es
  /// entero → el resto (<1M) se arrastra a la semana siguiente y la media
  /// descontada coincide con la nómina real, sin redondear a millones.
  static final Map<String, int> _payrollRemainderK = {};

  /// FIN-A3-FIX: recorte salarial ACTIVO por equipo (0.0 - 0.15). Antes el
  /// recorte se aplicaba sobre el salario YA recortado cada semana en deuda
  /// (composición exponencial: 3 semanas en rojo grave = salarios ×0.61 para
  /// siempre). Ahora solo se escala cuando la deuda pasa a un nivel peor y se
  /// RESTAURA al recuperar saldo positivo.
  static final Map<String, double> _activeSalaryCut = {};

  /// CAREER-RESET-FIX: los mapas anteriores son estáticos y keyed por teamId;
  /// sobreviven al borrado de la BD ("Empezar nueva partida"). Sin este
  /// reset, la carrera nueva heredaba el recorte salarial del club de la
  /// carrera anterior (ningún recorte nuevo se aplicaba si aquel llegó al
  /// máximo 0.15) y _restoreSalaries podía INFLAR salarios ×1/(1-cut) de
  /// jugadores que nunca fueron recortados. Llamar al reiniciar partida.
  static void resetPersistentState() {
    _sponsorshipRemainderK.clear();
    _payrollRemainderK.clear();
    _activeSalaryCut.clear();
  }

  /// Creates a new FinancialEngine with dependency injection
  ///
  /// Parameters:
  /// - [dataManager]: Data manager for repository access
  FinancialEngine({required DataManager dataManager})
    : _dataManager = dataManager,
      _sponsorshipService = SponsorshipService(dataManager: dataManager),
      _ticketRevenueService = TicketRevenueService(dataManager: dataManager) {
    if (kDebugMode) {
      debugPrint('✓ FinancialEngine initialized with dependencies');
    }
  }

  /// Legacy constructor for backward compatibility
  ///
  /// DO NOT USE in new code. Use the named constructor above instead.
  /// This exists only for compatibility with existing code.
  ///
  /// DEPRECATED: Will be removed in v2.0
  @Deprecated('Use FinancialEngine(dataManager: ...) constructor instead')
  factory FinancialEngine.legacy(DataManager dataManager) {
    return FinancialEngine(dataManager: dataManager);
  }

  /// Calcula ingresos semanales de un equipo
  @override
  Future<int> calculateWeeklyIncome(String teamId) async {
    int totalIncome = 0;

    // Ingresos por partidos
    totalIncome += await _calculateMatchIncome(teamId);

    // Derechos de TV
    totalIncome += await _calculateTVIncome(teamId);

    // Patrocinios
    totalIncome += await _calculateSponsorshipIncome(teamId);

    // C8-FIX: las ventas de jugadores YA acreditan el dinero al completarse
    // (incoming_offers_screen y cantera suman el fee a fundsMillions en ese
    // momento). Sumarlas aquí otra vez las cobraba DOS veces — y además sin
    // filtrar por equipo (se sumaban ventas de otras carreras/clubes).
    return totalIncome;
  }

  /// Calcula gastos semanales de un equipo
  @override
  Future<int> calculateWeeklyExpenses(String teamId) async {
    int totalExpenses = 0;

    // Salarios de jugadores
    totalExpenses += await _calculatePlayerSalaries(teamId);

    // Salarios de staff
    totalExpenses += await _calculateStaffSalaries(teamId);

    // Mantenimiento de instalaciones
    totalExpenses += await _calculateFacilityMaintenance(teamId);

    return totalExpenses;
  }

  /// Actualiza finanzas semanales
  ///
  /// CRITICAL FIX P1.3: Budget penalty system for negative balance.
  /// Umbrales REALES implementados en _applyBudgetPenalties (sobre la deuda
  /// acumulada; el texto anterior documentaba una escalera que nunca existió):
  ///   - deuda > 10M → recorte salarial del 15% + venta forzada de jugadores
  ///   - deuda > 5M  → recorte salarial del 10%
  ///   - deuda > 0   → recorte salarial del 5%
  /// Los recortes solo escalan a niveles peores y se restauran al recuperar
  /// saldo positivo (FIN-A3-FIX).
  @override
  Future<void> processWeeklyFinances(String teamId) async {
    final income = await calculateWeeklyIncome(teamId);
    // FIN-06-FIX-B: la nómina liquida su resto de miles SOLO cuando se mueven
    // fondos de verdad; calculateWeeklyExpenses() queda como vista previa pura.
    final payroll = await _calculatePlayerSalaries(
      teamId,
      commitRemainder: true,
    );
    final fixedExpenses =
        await _calculateStaffSalaries(teamId) +
        await _calculateFacilityMaintenance(teamId);
    final expenses = payroll + fixedExpenses;
    final netIncome = income - expenses;

    // Actualizar balance
    final gameState = await _dataManager.gameStateRepository.getGameState();
    if (gameState != null) {
      // FIX-FIN-LOCK (DAT-13b): aplicar el netIncome como DELTA ATÓMICO
      // dentro del lock de gamestate. Antes se leía el estado fuera del lock,
      // se computaba un valor absoluto tras varios awaits y se escribía con
      // updateFunds() → exactamente el patrón que pisa fondos concurrentes
      // (compra/venta/prima entre la lectura y la escritura).
      //
      // FIX-FIN-DEUDA: el saldo puede quedar NEGATIVO (deuda ACUMULADA,
      // suelo -99.999M). Antes el clamp duro a [0,999] borraba la deuda cada
      // semana: la escalera de penalizaciones documentada (CRITICAL FIX
      // P1.3) solo veía el déficit de UNA semana, el mensaje semanal hablaba
      // de una "deuda" que el balance desmentía y un club insolvente crónico
      // nunca escalaba a crisis severa.
      final fundsAfterNet =
          await _dataManager.gameStateRepository.adjustFunds(
        netIncome,
        min: -99999,
        max: 999,
      );

      // CRITICAL FIX P1.3: Apply penalties if budget goes negative.
      // FIN-A2-FIX: la venta forzada acredita lo recuperado a fundsMillions
      // (los fondos gastables del usuario).
      int recoveredMillions = 0;
      if (fundsAfterNet < 0) {
        recoveredMillions =
            await _applyBudgetPenalties(teamId, fundsAfterNet.abs());
      } else {
        // FIN-A3-FIX: saldo recuperado → restaurar salarios recortados.
        await _restoreSalaries(teamId);
      }

      // Acreditar lo recuperado por ventas forzadas (también atómico por
      // delta; sin clamp inferior para no enmascarar deuda residual).
      if (recoveredMillions > 0) {
        await _dataManager.gameStateRepository.adjustFunds(
          recoveredMillions,
          min: -99999,
          max: 999,
        );
      }

      // Registrar transacción semanal
      await _recordWeeklyTransaction(teamId, income, expenses, netIncome);
    }
  }

  /// Aplica penalidades por presupuesto negativo
  /// - Reduce salarios (sin composición semanal: solo escala a niveles peores)
  /// - Venta forzada de jugadores si es muy negativo
  /// - Envía advertencia formal de la directiva al buzón de mensajes
  Future<int> _applyBudgetPenalties(String teamId, int debtAmount) async {
    debugPrint('⚠️ BUDGET PENALTY TRIGGERED: Team in debt of €${debtAmount}M');

    String alertTitle = '⚠️ Advertencia Financiera de la Directiva';
    String alertBody = '';
    int recoveredMillions = 0;

    // FIN-A3-FIX: nivel objetivo de recorte según deuda. Solo se aplica el
    // INCREMENTO respecto al recorte ya activo (no se re-aplica cada semana).
    double targetCut;
    if (debtAmount > 10) {
      targetCut = 0.15;
      recoveredMillions = await _forcedPlayerSales(teamId, debtAmount ~/ 2);
      debugPrint('🔴 SEVERE: 15% salary cut + forced player sales');
      alertTitle = '🚨 CRISIS FINANCIERA CRÍTICA - Intervención de la Directiva';
      alertBody =
          'El club acumula una deuda de €${debtAmount}M. La Junta Directiva se ha visto obligada a reducir un 15% los salarios y vender activos de la plantilla para evitar la bancarrota. Tu puesto como mánager está en grave peligro si no restableces el equilibrio financiero.';
    } else if (debtAmount > 5) {
      targetCut = 0.10;
      debugPrint('🟠 MODERATE: 10% salary reduction');
      alertTitle = '⚠️ Déficit Presupuestario Grave - Ajuste Salarial';
      alertBody =
          'El déficit de €${debtAmount}M ha forzado a la directiva a recortar un 10% los salarios del plantel. Se exige moderación en el gasto y congelación de nuevas contrataciones.';
    } else if (debtAmount > 0) {
      targetCut = 0.05;
      debugPrint('🟡 LIGHT: 5% salary reduction');
      alertTitle = '⚠️ Aviso de Tesorería - Saldo Negativo';
      alertBody =
          'El balance semanal ha caído en números rojos (-€${debtAmount}M). Se ha aplicado un ajuste preventivo del 5% en salarios. Por favor, vigila las finanzas en la próxima jornada.';
    } else {
      return recoveredMillions;
    }

    final currentCut = _activeSalaryCut[teamId] ?? 0.0;
    if (targetCut > currentCut) {
      await _reduceSalaries(teamId, currentCut, targetCut);
      _activeSalaryCut[teamId] = targetCut;
    }

    try {
      await _dataManager.messagesRepository.createMessage(
        messageType: 'board',
        title: alertTitle,
        body: alertBody,
        senderName: 'Junta Directiva',
        priority: 2, // High priority
        amount: debtAmount,
      );
    } catch (e) {
      debugPrint('⚠️ Could not send board penalty message: $e');
    }

    return recoveredMillions;
  }

  /// Reduce salarios de todos los jugadores del equipo desde [fromCut] hasta
  /// [toCut] (fracciones acumuladas del salario ORIGINAL, p.ej. 0.05 → 0.15).
  Future<void> _reduceSalaries(
    String teamId,
    double fromCut,
    double toCut,
  ) async {
    try {
      final players = await _dataManager.playerRepository.getPlayersByTeam(
        teamId,
      );
      // Factor para pasar del nivel actual al nuevo SIN componer semanas:
      // newSalary = original * (1 - toCut); como el salario actual refleja
      // fromCut, basta multiplicar por (1-toCut)/(1-fromCut).
      final factor = (1 - toCut) / (1 - fromCut);
      for (final player in players) {
        final newSalary = (player.salary * factor).round();
        await _dataManager.playerRepository.updatePlayer(
          player.id,
          salary: newSalary,
        );

        debugPrint(
          '💰 Reduced salary: ${player.name} from €${player.salary} to €$newSalary',
        );
      }
    } catch (e) {
      debugPrint('Error reducing salaries: $e');
    }
  }

  /// FIN-A3-FIX: restaura los salarios originales (desde la tabla `contracts`
  /// si existe fila; si no, revirtiendo el factor de recorte) cuando el club
  /// sale de números rojos.
  Future<void> _restoreSalaries(String teamId) async {
    final cut = _activeSalaryCut[teamId];
    if (cut == null || cut <= 0) return;

    try {
      final players = await _dataManager.playerRepository.getPlayersByTeam(
        teamId,
      );
      final restoreFactor = 1 / (1 - cut);
      for (final player in players) {
        int restoredSalary = (player.salary * restoreFactor).round();

        // Preferir el salario contractual real si hay fila de contrato.
        try {
          final contract = await _dataManager.contractRepository
              .getContractByPlayer(player.id);
          final contractSalary = contract?.salaryWeekly;
          if (contractSalary != null && contractSalary > 0) {
            restoredSalary = contractSalary;
          }
        } catch (e) {
          // N2-FIX: sin log, un fallo de lectura de contrato pasaba desapercibido
          // y el jugador restauraba con salario recalculado silenciosamente.
          AppLogger.warning(
            'Contrato no legible para ${player.id}; se usa salario recalculado: $e',
          );
        }

        if (restoredSalary != player.salary) {
          await _dataManager.playerRepository.updatePlayer(
            player.id,
            salary: restoredSalary,
          );
          debugPrint(
            '💰 Restored salary: ${player.name} to €$restoredSalary',
          );
        }
      }
    } catch (e) {
      debugPrint('Error restoring salaries: $e');
    } finally {
      _activeSalaryCut.remove(teamId);
    }
  }

  /// Libera jugadores automáticamente en crisis financiera para AHORRAR
  /// NÓMINA.
  ///
  /// CRISIS-SALE-FIX: antes se acreditaba el 30% del valor de mercado como
  /// ingreso aunque NO EXISTE COMPRADOR (el jugador solo se liberaba como
  /// agente libre): cada crisis "imprimía" dinero de la nada — el mismo
  /// anti-patrón eliminado en TeamAIManager (F3-12-FIX). Ahora la venta
  /// forzada NO genera ingreso alguno (retorna 0): el único alivio real es
  /// dejar de pagar salarios, que processWeeklyFinances refleja la semana
  /// siguiente. La selección sigue priorizando a quienes más alivian la
  /// nómina: veteranos con bajo rating y jóvenes con bajo potencial.
  /// CRISIS-CONTRACT-FIX: además termina su contrato activo (antes quedaba
  /// un contrato huérfano que _restoreSalaries podía reutilizar).
  Future<int> _forcedPlayerSales(String teamId, int targetMoney) async {
    try {
      final players = await _dataManager.playerRepository.getPlayersByTeam(
        teamId,
      );

      // Selección por AHORRO DE NÓMINA (no por "ingreso" ficticio): ~38
      // semanas restantes de temporada como aproximación del ahorro.
      int salarySavingsEuros = 0;
      final targetEuros = targetMoney * 1000000;
      final toSell = <db.Player>[];

      // Prioridad 1: Veteranos con bajo rating
      for (final player
          in players.where((p) => p.age > 32 && p.rating < 70)) {
        toSell.add(player);
        salarySavingsEuros += player.salary * 38;
        if (salarySavingsEuros >= targetEuros) break;
      }

      // Prioridad 2: Jóvenes con bajo potencial
      if (salarySavingsEuros < targetEuros) {
        for (final player in players.where(
          (p) => p.age < 26 && (p.potential ?? 0) < 70,
        )) {
          toSell.add(player);
          salarySavingsEuros += player.salary * 38;
          if (salarySavingsEuros >= targetEuros) break;
        }
      }

      for (final player in toSell) {
        // CRISIS-CONTRACT-FIX: terminar contrato activo antes de liberar.
        try {
          final contract = await _dataManager.contractRepository
              .getContractByPlayer(player.id);
          if (contract != null) {
            await _dataManager.contractRepository.terminateContract(
              contract.id,
            );
          }
        } catch (e) {
          debugPrint(
            '  ⚠️ No se pudo terminar contrato de ${player.name}: $e',
          );
        }
        // Liberar al jugador (agente libre disponible)
        await _dataManager.playerRepository.updatePlayer(
          player.id,
          teamId: null,
          clearTeamId: true,
          transferStatus: 'available',
        );
        debugPrint(
          '  📤 Released ${player.name} '
          '(age ${player.age}, ahorro €${player.salary}/sem — cost cutting)',
        );
      }

      debugPrint(
        '💰 Forced sales: ${toSell.length} jugadores liberados '
        '(ahorro nómina estimado €${(salarySavingsEuros / 1000000).toStringAsFixed(1)}M/temporada). '
        'Ingreso: €0 (sin comprador real no hay venta).',
      );
    } catch (e) {
      debugPrint('Error in forced player sales: $e');
    }
    return 0;
  }

  /// Calcula ingresos por partidos (taquilla)
  Future<int> _calculateMatchIncome(String teamId) async {
    // Obtener último partido jugado
    final lastMatch = await _dataManager.matchRepository.getLastMatchForTeam(
      teamId,
    );
    if (lastMatch == null) return 0;

    // FIN-07-FIX: solo los partidos de LOCAL generan taquilla (antes se
    // cobraba ingresos de estadio también jugando fuera).
    if (lastMatch.homeTeamId != teamId) return 0;

    // TICKETS-FIX: taquilla vía TicketRevenueService — capacidad REAL del
    // estadio (mapa de estadios), asistencia acumulada, posición, rival y
    // forma. Antes: capacidad por defecto 30k y fórmula ad-hoc.
    final revenue = await _ticketRevenueService.calculateMatchRevenue(
      teamId: teamId,
      opponentTeamId: lastMatch.awayTeamId,
      isHomeMatch: true,
    );

    // Afina la asistencia futura con la real del partido, si se registró.
    if (lastMatch.attendance != null && lastMatch.attendance! > 0) {
      try {
        final config = await _ticketRevenueService.getOrCreateConfig(teamId);
        if (config.stadiumCapacity > 0) {
          await _ticketRevenueService.recordAttendance(
            teamId,
            (lastMatch.attendance! / config.stadiumCapacity).clamp(0.0, 1.0),
          );
        }
      } catch (e) {
        debugPrint('⚠️ No se pudo registrar asistencia: $e');
      }
    }

    return revenue.clamp(0, 999);
  }

  /// Calcula ingresos por TV
  ///
  /// FIN-A5-FIX: antes 10-15M POR SEMANA (~380-570M/temporada) frente a
  /// patrocinios reales de 8-45M AL AÑO → fondos estructuralmente infinitos
  /// hasta el clamp de 999M y las comprobaciones de "salud financiera"
  /// triviales. Ahora 2-4M/semana (≈76-152M/temporada el club grande), la
  /// principal fuente de ingresos pero sostenible con las nóminas.
  Future<int> _calculateTVIncome(String teamId) async {
    final leaguePosition = await _getLeaguePosition(teamId);

    // Ingresos base por TV
    int tvIncome = 2; // Millones base por semana

    // Bonus por posición
    if (leaguePosition <= 5) {
      tvIncome += 2;
    } else if (leaguePosition <= 10) {
      tvIncome += 1;
    }

    return tvIncome;
  }

  /// Calcula ingresos por patrocinios
  ///
  /// SPON-FIX: ahora paga los CONTRATOS reales de la tabla sponsorships
  /// (auto-firmados según reputación y renovados al expirar) en lugar de un
  /// hardcode por posición de liga. Pago semanal con acumulador de miles:
  /// la media pagada es exactamente anual/52 sin perder los <1M por semana.
  Future<int> _calculateSponsorshipIncome(String teamId) async {
    try {
      await _sponsorshipService.ensureDefaultSponsorships(teamId);
      final weeklyK = await _sponsorshipService
          .calculateWeeklySponsorshipIncomeThousands(teamId);

      final totalK = weeklyK + (_sponsorshipRemainderK[teamId] ?? 0);
      final payM = totalK ~/ 1000;
      _sponsorshipRemainderK[teamId] = totalK % 1000;
      return payM.clamp(0, 999);
    } catch (e) {
      debugPrint('⚠️ Error calculando patrocinios: $e');
      return 0;
    }
  }

  /// Calcula gastos en salarios de jugadores
  ///
  /// FIN-06-FIX-B: los salarios son €/semana pero fundsMillions es entero
  /// en millones. Antes round()+clamp(1,...): un club modesto pagaba de más
  /// (€0,4M→1M) o nada (€0,4M→0 sin arrastre). Ahora se liquidan miles con
  /// arrastre semanal: la media descontada es exactamente la nómina real.
  /// [commitRemainder] solo en el descenso real de fondos (processWeekly-
  /// Finances); las vistas previas no mutan el acumulador.
  Future<int> _calculatePlayerSalaries(
    String teamId, {
    bool commitRemainder = false,
  }) async {
    final team = await _dataManager.teamRepository.getTeamWithPlayers(
      teamId,
      _dataManager.playerRepository,
    );
    if (team == null) return 0;

    // Salarios semanales totales en EUR/semana
    int totalWeeklySalaries = 0;
    for (final player in team.players) {
      totalWeeklySalaries += player.salary;
    }

    final totalK =
        (totalWeeklySalaries ~/ 1000) + (_payrollRemainderK[teamId] ?? 0);
    final payM = totalK ~/ 1000;
    if (commitRemainder) {
      _payrollRemainderK[teamId] = totalK % 1000;
    }
    return payM.clamp(0, 999);
  }

  /// Calcula gastos en staff
  Future<int> _calculateStaffSalaries(String teamId) async {
    // FIN-03-FIX: antes 5M fijos por semana (más que la nómina de jugadores
    // de muchos clubes) → déficit estructural. Se reduce a 1M.
    return 1;
  }

  /// Calcula mantenimiento de instalaciones
  Future<int> _calculateFacilityMaintenance(String teamId) async {
    final facilities = await _dataManager.facilitiesRepository.getFacilities(
      teamId,
    );

    // FIN-03-FIX: antes 1M por nivel y por instalación (12 instalaciones ×
    // niveles 1-3 = 12-36M/semana) → mejorar el club llevaba a la quiebra.
    // Ahora 0,1M por nivel: ~1-5M/semana típico según el desarrollo.
    double maintenance = 0;
    for (final facility in facilities) {
      maintenance += facility.level * 0.1;
    }

    return maintenance.round();
  }

  /// Obtiene posición en liga
  Future<int> _getLeaguePosition(String teamId) async {
    final gameState = await _dataManager.gameStateRepository.getGameState();
    if (gameState == null) return 10; // Default medio

    final leagueId = gameState.leagueId;
    if (leagueId == null) return 10; // Default medio

    final leagueTable = await _dataManager.leagueRepository.getLeagueTable(
      leagueId,
    );

    // Buscar entrada del equipo
    db.League? teamEntry;
    try {
      teamEntry = leagueTable.firstWhere((entry) => entry.teamId == teamId);
    } catch (e) {
      return 10; // Default medio si no se encuentra el equipo
    }

    return teamEntry.position;
  }

  /// Registra transacción semanal
  Future<void> _recordWeeklyTransaction(
    String teamId,
    int income,
    int expenses,
    int netIncome,
  ) async {
    await _dataManager.transactionRepository.createTransaction(
      type: netIncome >= 0 ? 'income' : 'expense',
      category: 'weekly_balance',
      amount: netIncome.abs().toDouble(),
      description:
          'Balance semanal: +${income}M ingresos, -${expenses}M gastos = ${netIncome >= 0 ? '+' : ''}${netIncome}M',
      transactionDate: await _gameNow(),
    );
  }

  /// FIX-AUDIT-RELOJ: fecha del juego para asientos contables (los ingresos
  /// semanales, ventas forzadas y compras quedan fechados dentro de la
  /// temporada simulada y el gráfico de Finanzas cuadra).
  Future<DateTime> _gameNow() async {
    final gs = await _dataManager.gameStateRepository.getGameState();
    return GameClock.now(
      currentSeason: gs?.currentSeason,
      currentGameweek: gs?.currentGameweek ?? 1,
    );
  }

  /// Verifica si el equipo puede hacer una compra
  Future<bool> canAffordPurchase(String teamId, int amountMillions) async {
    final gameState = await _dataManager.gameStateRepository.getGameState();
    return gameState != null && gameState.fundsMillions >= amountMillions;
  }

  /// Procesa compra de jugador
  Future<bool> processPlayerPurchase(
    String teamId,
    String playerId,
    int amountMillions,
  ) async {
    // FIX-FIN-LOCK (DAT-13b): deducción ATÓMICA con validación de saldo
    // dentro del mismo lock. Antes: canAffordPurchase leía fuera del lock y
    // la escritura era un read-modify-write con valor absoluto → una venta o
    // ajuste concurrente entre lectura y escritura quedaba pisado.
    final deducted = await _dataManager.gameStateRepository.tryDeductFunds(
      amountMillions,
    );
    if (!deducted) return false;

    // Registrar gasto
    await _recordPurchaseTransaction(
      teamId,
      playerId,
      amountMillions,
      'player_purchase',
    );

    return true;
  }

  /// Registra transacción de compra
  Future<void> _recordPurchaseTransaction(
    String teamId,
    String playerId,
    int amount,
    String category,
  ) async {
    final player = await _dataManager.playerRepository.getPlayer(playerId);
    final description = player != null
        ? 'Compra de ${player.name}'
        : 'Compra de jugador';

    await _dataManager.transactionRepository.createTransaction(
      type: 'expense',
      category: category,
      amount: amount.toDouble(),
      description: description,
      relatedEntityId: playerId,
      transactionDate: await _gameNow(),
    );
  }
}
