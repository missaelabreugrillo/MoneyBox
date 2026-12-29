import '../../core/utils/app_dates.dart';
import '../../data/database/app_database.dart';
import '../../data/database/views.dart';
import '../models/enums.dart';
import '../models/finance_models.dart';
import 'finance_calculator.dart';

/// Cálculos de presupuestos: cuánto se ha gastado en cada categoría del mes.
abstract final class BudgetCalculator {
  static List<BudgetStatus> statuses({
    required List<Budget> budgets,
    required List<Category> categories,
    required List<TransactionView> transactions,
    required MonthKey month,
  }) {
    final start = monthKeyDate(month);
    final end = monthKeyDate(shiftMonth(month, 1));
    final categoryById = {for (final category in categories) category.id: category};

    final spentByCategory = <int, int>{};
    for (final view in transactions) {
      final tx = view.tx;
      if (tx.type != TransactionType.expense || tx.categoryId == null) continue;
      if (!FinanceCalculator.inRange(tx.date, start, end)) continue;
      spentByCategory[tx.categoryId!] =
          (spentByCategory[tx.categoryId!] ?? 0) + tx.amountCents;
    }

    final result = <BudgetStatus>[];
    for (final budget in budgets) {
      if (budget.year != month.year || budget.month != month.month) continue;
      final category = categoryById[budget.categoryId];
      if (category == null) continue;
      result.add(
        BudgetStatus(
          budget: budget,
          category: category,
          spentCents: spentByCategory[budget.categoryId] ?? 0,
        ),
      );
    }
    result.sort((a, b) => b.progress.compareTo(a.progress));
    return result;
  }
}
