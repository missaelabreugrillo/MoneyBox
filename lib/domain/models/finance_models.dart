import '../../core/utils/app_dates.dart';
import '../../data/database/app_database.dart';
import '../../data/database/views.dart';

/// Cuenta junto a su saldo actual calculado.
class AccountWithBalance {
  const AccountWithBalance({required this.account, required this.balanceCents});

  final Account account;
  final int balanceCents;
}

/// Porción de un total atribuida a una categoría (para gráficos y listados).
class CategorySlice {
  const CategorySlice({
    required this.categoryId,
    required this.name,
    required this.colorValue,
    required this.iconIndex,
    required this.amountCents,
    required this.share,
  });

  final int? categoryId;
  final String name;
  final int colorValue;
  final int iconIndex;
  final int amountCents;

  /// Fracción del total (0.0 a 1.0).
  final double share;
}

/// Ingresos y gastos de un mes concreto.
class MonthlyPoint {
  const MonthlyPoint({
    required this.month,
    required this.incomeCents,
    required this.expenseCents,
  });

  final MonthKey month;
  final int incomeCents;
  final int expenseCents;

  int get netCents => incomeCents - expenseCents;
}

/// Presupuesto de una categoría para un mes junto al gasto real.
class BudgetStatus {
  const BudgetStatus({
    required this.budget,
    required this.category,
    required this.spentCents,
  });

  final Budget budget;
  final Category category;
  final int spentCents;

  int get limitCents => budget.limitCents;
  int get remainingCents => budget.limitCents - spentCents;
  double get progress => budget.limitCents <= 0 ? 0 : spentCents / budget.limitCents;
  double get progressClamped => progress.clamp(0.0, 1.0);
  bool get isOverBudget => spentCents > budget.limitCents;
  bool get isNearLimit => !isOverBudget && progress >= 0.8;
}

/// Meta de ahorro junto a sus aportes y progreso.
class GoalProgress {
  const GoalProgress({
    required this.goal,
    required this.savedCents,
    required this.contributions,
  });

  final SavingsGoal goal;
  final int savedCents;
  final List<GoalContribution> contributions;

  int get targetCents => goal.targetCents;
  int get remainingCents =>
      savedCents >= goal.targetCents ? 0 : goal.targetCents - savedCents;
  double get progress =>
      goal.targetCents <= 0 ? 0 : savedCents / goal.targetCents;
  double get progressClamped => progress.clamp(0.0, 1.0);
  bool get isCompleted => savedCents >= goal.targetCents;
  double get progressPercent => progress * 100;

  /// Días que quedan hasta la fecha límite (null si no tiene fecha).
  int? daysLeft(DateTime now) {
    final deadline = goal.deadline;
    if (deadline == null) return null;
    return dateOnly(deadline).difference(dateOnly(now)).inDays;
  }
}

/// Todos los datos que muestra el panel principal.
class DashboardData {
  const DashboardData({
    required this.monthKey,
    required this.totalBalanceCents,
    required this.monthIncomeCents,
    required this.monthExpenseCents,
    required this.previousMonthExpenseCents,
    required this.accounts,
    required this.expenseByCategory,
    required this.lastSixMonths,
    required this.budgets,
    required this.goals,
    required this.upcomingRecurring,
    required this.recentTransactions,
  });

  final MonthKey monthKey;
  final int totalBalanceCents;
  final int monthIncomeCents;
  final int monthExpenseCents;
  final int previousMonthExpenseCents;
  final List<AccountWithBalance> accounts;
  final List<CategorySlice> expenseByCategory;
  final List<MonthlyPoint> lastSixMonths;
  final List<BudgetStatus> budgets;
  final List<GoalProgress> goals;
  final List<RecurringRule> upcomingRecurring;
  final List<TransactionView> recentTransactions;

  int get monthNetCents => monthIncomeCents - monthExpenseCents;

  double get savingsRate =>
      monthIncomeCents <= 0 ? 0 : monthNetCents / monthIncomeCents;

  /// Variación porcentual del gasto respecto al mes anterior (null si no hay
  /// gasto previo con el que comparar).
  double? get expenseChange {
    if (previousMonthExpenseCents <= 0) return null;
    return (monthExpenseCents - previousMonthExpenseCents) /
        previousMonthExpenseCents;
  }
}

/// Datos agregados de un periodo para la pantalla de informes.
class ReportData {
  const ReportData({
    required this.start,
    required this.endExclusive,
    required this.incomeCents,
    required this.expenseCents,
    required this.monthly,
    required this.expenseByCategory,
    required this.incomeByCategory,
    required this.transactionCount,
  });

  final DateTime start;
  final DateTime endExclusive;
  final int incomeCents;
  final int expenseCents;
  final List<MonthlyPoint> monthly;
  final List<CategorySlice> expenseByCategory;
  final List<CategorySlice> incomeByCategory;
  final int transactionCount;

  int get netCents => incomeCents - expenseCents;

  double get savingsRate => incomeCents <= 0 ? 0 : netCents / incomeCents;

  int get monthsCount => monthly.isEmpty ? 1 : monthly.length;

  int get averageMonthlyExpenseCents => expenseCents ~/ monthsCount;

  int get averageMonthlyIncomeCents => incomeCents ~/ monthsCount;

  bool get isEmpty => transactionCount == 0;
}
