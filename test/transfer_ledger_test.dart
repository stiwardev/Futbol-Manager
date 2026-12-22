import 'package:futbol_manager/core/services/game_clock.dart';
import 'package:futbol_manager/data/repositories/transfer_ledger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/data/data_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DataManager dm;
  setUp(() async {
    dm = DataManager.test();
    await dm.initialize();
  });
  tearDown(() => dm.dispose());

  Future<String> record(String type, String category, double amount) =>
      dm.transactionRepository.createTransaction(
        type: type,
        category: category,
        amount: amount,
        description: category,
      );

  test('Las ventas por oferta compensan las compras directas', () async {
    await record('expense', 'transfer', 30);
    await record('income', 'transfer_income', 45);
    await record('expense', 'facilities', 10);
    expect(await dm.transactionRepository.getNetTransferBalance(), 15);
  });

  test('100 ciclos de movimientos mixtos conservan el saldo', () async {
    for (var i = 1; i <= 100; i++) {
      await record('income', 'transfer', 3);
      await record('income', 'transfer_income', 2);
      await record('expense', 'transfer', 6);
      await record('income', 'sponsorship', 10);
      if (i % 10 == 0) {
        expect(await dm.transactionRepository.getNetTransferBalance(), -i);
        expect(await dm.transactionRepository.getBalance(), 9 * i);
      }
    }
  });
  test(
    'Las compras del motor y las ventas forzadas se cuentan una vez',
    () async {
      await record('expense', 'player_purchase', 12);
      await record('income', 'forced_sale', 5);
      await record('income', 'prize', 100);
      final ledger = TransferLedger(
        await dm.transactionRepository.getAllTransactions(),
      );
      expect(ledger.purchases, hasLength(1));
      expect(ledger.sales, hasLength(1));
      expect(ledger.net, -7);
      expect(
        await dm.transactionRepository.getNetTransferBalance(),
        ledger.net,
      );
    },
  );

  test('Las categorías convierten millones a euros con signo', () async {
    await record('income', 'transfer_income', 45);
    await record('expense', 'transfer', 0.25);
    final rows = await dm.transactionRepository.getAllTransactions();
    expect(rows.map(signedEuros), unorderedEquals([45000000, -250000]));
  });
  test(
    'Este mes excluye fechas anteriores y futuras e incluye el día entero',
    () {
      final today = DateTime(2028, 3, 2);
      expect(inFinancePeriod(DateTime(2028, 2, 29), today), isFalse);
      expect(inFinancePeriod(DateTime(2028, 3, 1), today), isTrue);
      expect(inFinancePeriod(DateTime(2028, 3, 2, 23, 59), today), isTrue);
      expect(inFinancePeriod(DateTime(2028, 3, 3), today), isFalse);
    },
  );

  test('100 temporadas mantienen fechas y límites de jornada', () {
    for (var year = 2024; year < 2124; year++) {
      final season = year.toString();
      final start = GameClock.seasonStart(season);
      for (var week = 1; week <= 38; week++) {
        final today = GameClock.now(
          currentSeason: season,
          currentGameweek: week,
        );
        expect(today, DateTime(year, 8, 15 + (week - 1) * 7));
        expect(GameClock.gameweekForDate(season, today), week);
        expect(inFinancePeriod(start, today, seasonStart: start), isTrue);
        expect(
          inFinancePeriod(DateTime(year, 8, 14, 23), today, seasonStart: start),
          isFalse,
        );
        expect(
          inFinancePeriod(DateTime(year + 1, 8, 15), today, seasonStart: start),
          isFalse,
        );
      }
    }
  });
  test('Una venta parcial no borra la deuda restante', () async {
    final state = dm.gameStateRepository;
    await state.saveGameState(
      fundsMillions: -20,
      energyPct: 80,
      approvalPct: 70,
    );
    expect(await state.adjustFunds(6), -14);
    expect(await state.adjustFunds(0), -14);
    expect(await state.adjustFunds(17), 3);
    expect((await state.getGameState())!.fundsMillions, 3);
  });

  test('50 solicitudes simultáneas no gastan dos veces el saldo', () async {
    final state = dm.gameStateRepository;
    await state.saveGameState(
      fundsMillions: 101,
      energyPct: 80,
      approvalPct: 70,
    );
    final results = await Future.wait(
      List.generate(50, (_) => state.tryDeductFunds(10)),
    );
    expect(results.where((paid) => paid), hasLength(10));
    expect((await state.getGameState())!.fundsMillions, 1);
  });
}
