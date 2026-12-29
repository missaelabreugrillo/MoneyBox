import '../../core/utils/app_dates.dart';
import '../../data/database/app_database.dart';
import '../../data/database/views.dart';
import '../models/enums.dart';
import '../models/finance_models.dart';
import 'budget_calculator.dart';
import 'finance_calculator.dart';
import 'goal_calculator.dart';

/// Construye el resumen completo que muestra el panel principal a partir de
/// los datos ya cargados de la base de datos.
DashboardData buildDashboard({
  required List<Account> accounts,
  required List<TransactionView> transactions,
  required List<Category> categories,
  required List<Budget> budgets,
  required List<SavingsGoal> goals,
  required List<GoalContribution> contributions,
  required List<RecurringRule> rules,
  required DateTime now,
}) {
  final month = monthKeyOf(now);
  final start = monthKeyDate(month);
  final end = monthKeyDate(shiftMonth(month, 1));
  final previousStart = monthKeyDate(shiftMonth(month, -1));

  // Solo las cuentas activas cuentan para el patrimonio y el panel.
  final activeAccounts = accounts.where((account) => account.isActive).toList();
  final accountsWithBalance =
      FinanceCalculator.accountsWithBalance(activeAccounts, transactions);
  final totalBalance =
      accountsWithBalance.fold<int>(0, (sum, item) => sum + item.balanceCents);

  final upcoming = rules.where((rule) => rule.isActive).toList()
    ..sort((a, b) => a.nextDate.compareTo(b.nextDate));

  return DashboardData(
    monthKey: month,
    totalBalanceCents: totalBalance,
    monthIncomeCents: FinanceCalculator.incomeBetween(transactions, start, end),
    monthExpenseCents: FinanceCalculator.expenseBetween(transactions, start, end),
    previousMonthExpenseCents: FinanceCalculator.expenseBetween(transactions, previousStart, start),
    accounts: accountsWithBalance,
    expenseByCategory: FinanceCalculator.categoryBreakdown(
      transactions: transactions,
      type: TransactionType.expense,
      start: start,
      endExclusive: end,
    ),
    lastSixMonths: FinanceCalculator.monthlySeries(
      transactions,
      from: shiftMonth(month, -5),
      months: 6,
    ),
    budgets: BudgetCalculator.statuses(
      budgets: budgets,
      categories: categories,
      transactions: transactions,
      month: month,
    ),
    goals: GoalCalculator.progress(goals: goals, contributions: contributions),
    upcomingRecurring: upcoming,
    recentTransactions: transactions.take(6).toList(growable: false),
  );
}
