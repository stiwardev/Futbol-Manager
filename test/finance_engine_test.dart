import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/state/game_state.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Mock con lógica financiera real para testing exhaustivo
// ─────────────────────────────────────────────────────────────────────────────

class FinancialTransaction {
  final String teamId;
  final int income;
  final int expenses;
  final int netIncome;
  final DateTime date;

  FinancialTransaction({
    required this.teamId,
    required this.income,
    required this.expenses,
    required this.netIncome,
    required this.date,
  });
}

class MockFinancialEngine {
  int _balanceMillions;
  final List<FinancialTransaction> _transactions = [];

  MockFinancialEngine({int initialBalance = 100})
    : _balanceMillions = initialBalance;

  int get balance => _balanceMillions;
  List<FinancialTransaction> get transactionHistory =>
      List.unmodifiable(_transactions);

  // ── Income sources ──────────────────────────────────────────────────────

  int calculateMatchIncome({
    int leaguePosition = 10,
    int stadiumCapacity = 30000,
  }) {
    // Bonus de asistencia seg├║n posici├│n (en numero de aficionados extra)
    final positionBonus = leaguePosition <= 5
        ? 50000
        : leaguePosition <= 10
        ? 20000
        : 0;
    final attendance =
        (stadiumCapacity * 0.75).round().clamp(0, stadiumCapacity) +
        positionBonus;
    return (attendance * 50) ~/ 1000000; // ~50€ por entrada, en millones
  }

  int calculateTVIncome({int leaguePosition = 10}) {
    if (leaguePosition <= 3) return 8; // Zona Champions directa
    if (leaguePosition <= 6) return 5; // Zona Champions playoff
    if (leaguePosition <= 10) return 3; // Zona media alta
    return 2; // Zona media baja / descenso
  }

  int calculateSponsorshipIncome({int reputationLevel = 3}) {
    return reputationLevel * 2; // 2-10M según reputación (1-5)
  }

  int calculatePlayerSalesIncome({int salesCount = 0, int avgSalePrice = 0}) {
    return salesCount * avgSalePrice;
  }

  int calculateWeeklyIncome({
    int leaguePosition = 10,
    int stadiumCapacity = 30000,
    int tvShare = 3,
    int sponsorship = 6,
    int playerSales = 0,
  }) {
    return calculateMatchIncome(
          leaguePosition: leaguePosition,
          stadiumCapacity: stadiumCapacity,
        ) +
        tvShare +
        sponsorship +
        playerSales;
  }

  // ── Expense sources ─────────────────────────────────────────────────────

  int calculatePlayerSalaries({int squadSize = 25, int avgWeeklySalaryK = 50}) {
    return (squadSize * avgWeeklySalaryK) ~/ 1000;
  }

  int calculateStaffSalaries({int staffCount = 20, int avgStaffSalaryK = 10}) {
    return (staffCount * avgStaffSalaryK) ~/ 1000;
  }

  int calculateFacilityMaintenance({int facilityLevel = 3}) {
    return facilityLevel; // 1-5M según nivel de instalaciones
  }

  int calculateWeeklyExpenses({
    int squadSize = 25,
    int avgWeeklySalaryK = 50,
    int staffCount = 20,
    int facilityLevel = 3,
  }) {
    return calculatePlayerSalaries(
          squadSize: squadSize,
          avgWeeklySalaryK: avgWeeklySalaryK,
        ) +
        calculateStaffSalaries(staffCount: staffCount) +
        calculateFacilityMaintenance(facilityLevel: facilityLevel);
  }

  // ── Balance management ──────────────────────────────────────────────────

  void processWeeklyFinances({
    int income = 10,
    int expenses = 8,
    String teamId = 'team_1',
  }) {
    final net = income - expenses;
    final newBalance = (_balanceMillions + net).clamp(0, 999);
    _transactions.add(
      FinancialTransaction(
        teamId: teamId,
        income: income,
        expenses: expenses,
        netIncome: net,
        date: DateTime.now(),
      ),
    );
    _balanceMillions = newBalance;
  }

  void addFunds(int amount) {
    _balanceMillions = (_balanceMillions + amount).clamp(0, 999);
  }

  void deductFunds(int amount) {
    _balanceMillions = (_balanceMillions - amount).clamp(0, 999);
  }

  bool canAfford(int cost) => _balanceMillions >= cost;
}

// ─────────────────────────────────────────────────────────────────────────────

void main() {
  group('FinancialEngine - Ingresos', () {
    late MockFinancialEngine engine;
    setUp(() => engine = MockFinancialEngine(initialBalance: 100));

    test('CRÍTICO: El balance inicial es el configurado', () {
      expect(engine.balance, equals(100));
      print('✅ Balance inicial: ${engine.balance}M');
    });

    test(
      'Equipos Top 5 tienen más ingresos por partido que los del descenso',
      () {
        final topIncome = engine.calculateMatchIncome(leaguePosition: 2);
        final botIncome = engine.calculateMatchIncome(leaguePosition: 18);
        expect(topIncome, greaterThan(botIncome));
        print('✅ Top5: ${topIncome}M  vs  Bottom: ${botIncome}M por partido');
      },
    );

    test('Ingresos TV decrecen al bajar en la clasificación', () {
      final tv1 = engine.calculateTVIncome(leaguePosition: 1);
      final tv6 = engine.calculateTVIncome(leaguePosition: 6);
      final tv15 = engine.calculateTVIncome(leaguePosition: 15);
      expect(tv1, greaterThan(tv6));
      expect(tv6, greaterThan(tv15));
      print('✅ TV ingresos: pos1=${tv1}M  pos6=${tv6}M  pos15=${tv15}M');
    });

    test('Patrocinio aumenta con la reputación del club', () {
      final rep1 = engine.calculateSponsorshipIncome(reputationLevel: 1);
      final rep5 = engine.calculateSponsorshipIncome(reputationLevel: 5);
      expect(rep5, greaterThan(rep1));
      expect(rep5, equals(10));
      expect(rep1, equals(2));
      print('✅ Patrocinio: rep1=${rep1}M  rep5=${rep5}M');
    });

    test('Ventas de jugadores incrementan ingresos correctamente', () {
      final withSales = engine.calculatePlayerSalesIncome(
        salesCount: 2,
        avgSalePrice: 10,
      );
      final noSales = engine.calculatePlayerSalesIncome();
      expect(withSales, equals(20));
      expect(noSales, equals(0));
      print('✅ Ventas: con ventas=${withSales}M  sin ventas=${noSales}M');
    });

    test('Ingresos totales nunca son negativos', () {
      final income = engine.calculateWeeklyIncome(
        leaguePosition: 20,
        stadiumCapacity: 5000,
        tvShare: 0,
        sponsorship: 0,
        playerSales: 0,
      );
      expect(income, greaterThanOrEqualTo(0));
      print('✅ Ingresos mínimos: ${income}M');
    });

    test('Estadio más grande genera más ingresos por partido', () {
      final small = engine.calculateMatchIncome(stadiumCapacity: 10000);
      final large = engine.calculateMatchIncome(stadiumCapacity: 80000);
      expect(large, greaterThan(small));
      print('✅ Estadio 10k=${small}M  Estadio 80k=${large}M');
    });
  });

  group('FinancialEngine - Gastos', () {
    late MockFinancialEngine engine;
    setUp(() => engine = MockFinancialEngine());

    test('Plantilla más grande genera más gastos en salarios', () {
      final squad18 = engine.calculatePlayerSalaries(
        squadSize: 18,
        avgWeeklySalaryK: 50,
      );
      final squad30 = engine.calculatePlayerSalaries(
        squadSize: 30,
        avgWeeklySalaryK: 50,
      );
      expect(squad30, greaterThan(squad18));
      print('✅ Salarios: plantilla 18=${squad18}M  plantilla 30=${squad30}M');
    });

    test('Salarios semanales más altos = más gastos totales', () {
      final low = engine.calculatePlayerSalaries(
        squadSize: 25,
        avgWeeklySalaryK: 10,
      );
      final high = engine.calculatePlayerSalaries(
        squadSize: 25,
        avgWeeklySalaryK: 200,
      );
      expect(high, greaterThan(low));
      print('✅ Salario 10k/sem=${low}M  Salario 200k/sem=${high}M');
    });

    test('Mantenimiento es proporcional al nivel de instalaciones', () {
      for (int level = 1; level <= 5; level++) {
        final cost = engine.calculateFacilityMaintenance(facilityLevel: level);
        expect(cost, equals(level));
      }
      print('✅ Mantenimiento proporcional al nivel (1-5M)');
    });

    test('Gastos totales = suma de todos los componentes', () {
      const squad = 25;
      const salary = 50;
      const staff = 20;
      const facility = 3;
      final playerPart = engine.calculatePlayerSalaries(
        squadSize: squad,
        avgWeeklySalaryK: salary,
      );
      final staffPart = engine.calculateStaffSalaries(staffCount: staff);
      final facilityPart = engine.calculateFacilityMaintenance(
        facilityLevel: facility,
      );
      final total = engine.calculateWeeklyExpenses(
        squadSize: squad,
        avgWeeklySalaryK: salary,
        staffCount: staff,
        facilityLevel: facility,
      );
      expect(total, equals(playerPart + staffPart + facilityPart));
      print('✅ Gastos total: ${total}M = $playerPart+$staffPart+$facilityPart');
    });
  });

  group('FinancialEngine - Balance y Ciclos Semanales', () {
    late MockFinancialEngine engine;
    setUp(() => engine = MockFinancialEngine(initialBalance: 100));

    test('CRÍTICO: Balance sube cuando ingresos > gastos', () {
      engine.processWeeklyFinances(income: 15, expenses: 10);
      expect(engine.balance, equals(105));
      print('✅ Balance subió a ${engine.balance}M');
    });

    test('CRÍTICO: Balance baja cuando gastos > ingresos', () {
      engine.processWeeklyFinances(income: 5, expenses: 15);
      expect(engine.balance, equals(90));
      print('✅ Balance bajó a ${engine.balance}M');
    });

    test('CRÍTICO: Balance equilibrado si ingresos == gastos', () {
      engine.processWeeklyFinances(income: 10, expenses: 10);
      expect(engine.balance, equals(100));
      print('✅ Balance sin cambio: ${engine.balance}M');
    });

    test('VALIDACIÓN: Balance nunca cae por debajo de 0 (quiebra)', () {
      engine.processWeeklyFinances(income: 0, expenses: 999);
      expect(engine.balance, equals(0));
      print('✅ Balance mínimo protegido: 0M');
    });

    test('VALIDACIÓN: Balance no supera el máximo de 999M', () {
      engine = MockFinancialEngine(initialBalance: 990);
      engine.processWeeklyFinances(income: 50, expenses: 0);
      expect(engine.balance, equals(999));
      print('✅ Balance máximo protegido: 999M');
    });

    test('38 jornadas de superávit acumula correctamente', () {
      for (int i = 0; i < 38; i++) {
        engine.processWeeklyFinances(income: 12, expenses: 10);
      }
      expect(engine.balance, equals(176)); // 100 + 38*2
      print('✅ Balance tras 38 jornadas: ${engine.balance}M');
    });

    test('Historial de transacciones registra cada ciclo', () {
      engine.processWeeklyFinances(income: 10, expenses: 8, teamId: 'team_a');
      engine.processWeeklyFinances(income: 5, expenses: 12, teamId: 'team_a');
      expect(engine.transactionHistory.length, equals(2));
      expect(engine.transactionHistory[0].netIncome, equals(2));
      expect(engine.transactionHistory[1].netIncome, equals(-7));
      print('✅ Historial: ${engine.transactionHistory.length} transacciones');
    });

    test('canAfford devuelve true si hay fondos suficientes', () {
      expect(engine.canAfford(100), isTrue);
      expect(engine.canAfford(101), isFalse);
      print('✅ canAfford funciona correctamente con balance 100M');
    });

    test('addFunds incrementa el balance correctamente', () {
      engine.addFunds(50);
      expect(engine.balance, equals(150));
      print('✅ Después de addFunds(50): ${engine.balance}M');
    });

    test('deductFunds decrementa el balance correctamente', () {
      engine.deductFunds(30);
      expect(engine.balance, equals(70));
      print('✅ Después de deductFunds(30): ${engine.balance}M');
    });

    test('deductFunds no deja balance negativo', () {
      engine.deductFunds(500); // Más que el balance de 100
      expect(engine.balance, equals(0));
      print('✅ deductFunds protege contra balance negativo');
    });
  });

  group('FinancialEngine - Integración con GameState', () {
    test('CRÍTICO: GameState registra fondos correctamente', () {
      final state = GameState(fundsMillions: 200);
      expect(state.fundsMillions, equals(200));
      expect(state.fundsLabel, equals('200M'));
      expect(state.fundsCurrencyLabel, equals('€200M'));
      print('✅ GameState: ${state.fundsCurrencyLabel}');
    });

    test('GameState clampea fondos negativos a 0', () {
      final state = GameState(fundsMillions: 50);
      state.setFundsMillions(-100);
      expect(state.fundsMillions, equals(0));
      print('✅ GameState fondos negativos → 0');
    });

    test('GameState.addFundsMillions suma delta positivo', () {
      final state = GameState(fundsMillions: 100);
      state.addFundsMillions(25);
      expect(state.fundsMillions, equals(125));
      print('✅ addFundsMillions(+25): ${state.fundsMillions}M');
    });

    test('GameState.addFundsMillions con delta negativo resta', () {
      final state = GameState(fundsMillions: 100);
      state.addFundsMillions(-40);
      expect(state.fundsMillions, equals(60));
      print('✅ addFundsMillions(-40): ${state.fundsMillions}M');
    });

    test('Energía se clampea a [0, 100]', () {
      final state = GameState(energyPct: 50);
      state.setEnergyPct(150);
      expect(state.energyPct, equals(100));
      state.setEnergyPct(-10);
      expect(state.energyPct, equals(0));
      print('✅ Energía correctamente clampeada entre 0 y 100');
    });

    test('Aprobación se clampea a [0, 100]', () {
      final state = GameState(approvalPct: 50);
      state.setApprovalPct(200);
      expect(state.approvalPct, equals(100));
      state.setApprovalPct(-5);
      expect(state.approvalPct, equals(0));
      print('✅ Aprobación correctamente clampeada entre 0 y 100');
    });

    test('GameState notifica listeners al cambiar fondos', () {
      final state = GameState(fundsMillions: 100);
      var notified = false;
      state.addListener(() => notified = true);
      state.setFundsMillions(200);
      expect(notified, isTrue);
      print('✅ GameState notificó cambio de fondos a listeners');
    });

    test('GameState no notifica si el valor no cambia', () {
      final state = GameState(fundsMillions: 100);
      var notifyCount = 0;
      state.addListener(() => notifyCount++);
      state.setFundsMillions(100); // Mismo valor
      expect(notifyCount, equals(0));
      print('✅ GameState no notifica si el valor es el mismo');
    });
  });
}
