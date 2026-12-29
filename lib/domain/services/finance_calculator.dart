import '../../core/constants/catalog.dart';
import '../../core/utils/app_dates.dart';
import '../../data/database/app_database.dart';
import '../../data/database/views.dart';
import '../models/enums.dart';
import '../models/finance_models.dart';

/// Funciones puras para calcular saldos y totales a partir de las transacciones.
/// Al no depender de la base de datos ni de Flutter son fáciles de testear.
abstract final class FinanceCalculator {
  static bool inRange(DateTime date, DateTime start, DateTime endExclusive) =>
      !date.isBefore(start) && date.isBefore(endExclusive);

  /// Saldo actual de cada cuenta: saldo inicial + ingresos - gastos
  /// - transferencias enviadas + transferencias recibidas.
  static Map<int, int> balancesByAccount(
    List<Account> accounts,
    List<TransactionView> transactions,
  ) {
    final balances = <int, int>{
      for (final account in accounts) account.id: account.initialBalanceCents,
    };
    for (final view in transactions) {
      final tx = view.tx;
      switch (tx.type) {
        case TransactionType.income:
          balances[tx.accountId] = (balances[tx.accountId] ?? 0) + tx.amountCents;
        case TransactionType.expense:
          balances[tx.accountId] = (balances[tx.accountId] ?? 0) - tx.amountCents;
        case TransactionType.transfer:
          balances[tx.accountId] = (balances[tx.accountId] ?? 0) - tx.amountCents;
          final target = tx.toAccountId;
          if (target != null) {
            balances[target] = (balances[target] ?? 0) + tx.amountCents;
          }
      }
    }
    return balances;
  }

  static List<AccountWithBalance> accountsWithBalance(
    List<Account> accounts,
    List<TransactionView> transactions,
  ) {
    final balances = balancesByAccount(accounts, transactions);
    return [
      for (final account in accounts)
        AccountWithBalance(
          account: account,
          balanceCents: balances[account.id] ?? 0,
        ),
    ];
  }

  /// Patrimonio neto: suma de los saldos de todas las cuentas.
  static int totalBalance(
    List<Account> accounts,
    List<TransactionView> transactions,
  ) {
    return balancesByAccount(accounts, transactions)
        .values
        .fold<int>(0, (sum, value) => sum + value);
  }

  static int incomeBetween(
    List<TransactionView> transactions,
    DateTime start,
    DateTime endExclusive,
  ) {
    var total = 0;
    for (final view in transactions) {
      if (view.isIncome && inRange(view.tx.date, start, endExclusive)) {
        total += view.tx.amountCents;
      }
    }
    return total;
  }

  static int expenseBetween(
    List<TransactionView> transactions,
    DateTime start,
    DateTime endExclusive,
  ) {
    var total = 0;
    for (final view in transactions) {
      if (view.isExpense && inRange(view.tx.date, start, endExclusive)) {
        total += view.tx.amountCents;
      }
    }
    return total;
  }

  /// Serie mensual de ingresos y gastos para [months] meses desde [from].
  static List<MonthlyPoint> monthlySeries(
    List<TransactionView> transactions, {
    required MonthKey from,
    required int months,
  }) {
    final points = <MonthlyPoint>[];
    for (var i = 0; i < months; i++) {
      final key = shiftMonth(from, i);
      final start = monthKeyDate(key);
      final end = monthKeyDate(shiftMonth(key, 1));
      points.add(
        MonthlyPoint(
          month: key,
          incomeCents: incomeBetween(transactions, start, end),
          expenseCents: expenseBetween(transactions, start, end),
        ),
      );
    }
    return points;
  }

  /// Desglose de importes por categoría para un tipo y un rango de fechas,
  /// ordenado de mayor a menor importe.
  static List<CategorySlice> categoryBreakdown({
    required List<TransactionView> transactions,
    required TransactionType type,
    required DateTime start,
    required DateTime endExclusive,
  }) {
    final totals = <int?, int>{};
    final samples = <int?, TransactionView>{};
    for (final view in transactions) {
      final tx = view.tx;
      if (tx.type != type) continue;
      if (!inRange(tx.date, start, endExclusive)) continue;
      final key = tx.categoryId;
      totals[key] = (totals[key] ?? 0) + tx.amountCents;
      samples.putIfAbsent(key, () => view);
    }
    if (totals.isEmpty) return const [];

    final total = totals.values.fold<int>(0, (sum, value) => sum + value);
    final slices = totals.entries.map((entry) {
      final sample = samples[entry.key]!;
      return CategorySlice(
        categoryId: entry.key,
        name: sample.categoryName ?? 'Sin categoría',
        colorValue: sample.categoryColorValue ?? 0xFF94A3B8,
        iconIndex: sample.categoryIconIndex ?? iconIndexFor('receipt'),
        amountCents: entry.value,
        share: total == 0 ? 0 : entry.value / total,
      );
    }).toList()
      ..sort((a, b) => b.amountCents.compareTo(a.amountCents));
    return slices;
  }
}
