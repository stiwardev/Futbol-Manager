import '../local/database.dart' as db;

const transferCategories = {
  'transfer',
  'transfers',
  'transfer_income',
  'player_purchase',
  'forced_sale',
};

/// Los importes de la partida están en millones. La UI de categorías usa euros.
double signedEuros(db.Transaction tx) =>
    (tx.type == 'income' ? tx.amount : -tx.amount) * 1000000;

/// Desde el primer día del período hasta el cierre del día simulado.
bool inFinancePeriod(DateTime date, DateTime today, {DateTime? seasonStart}) {
  final start = seasonStart ?? DateTime(today.year, today.month);
  final tomorrow = DateTime(today.year, today.month, today.day + 1);
  return !date.isBefore(start) && date.isBefore(tomorrow);
}

class TransferLedger {
  final purchases = <db.Transaction>[];
  final sales = <db.Transaction>[];
  double spent = 0;
  double earned = 0;

  TransferLedger(Iterable<db.Transaction> transactions) {
    for (final tx in transactions) {
      if (!transferCategories.contains(tx.category)) continue;
      if (tx.type == 'income') {
        sales.add(tx);
        earned += tx.amount;
      } else if (tx.type == 'expense') {
        purchases.add(tx);
        spent += tx.amount;
      }
    }
  }

  double get net => earned - spent;
}
