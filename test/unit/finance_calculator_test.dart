import 'package:flutter_test/flutter_test.dart';
import 'package:money_box/data/database/app_database.dart';
import 'package:money_box/data/database/views.dart';
import 'package:money_box/domain/models/enums.dart';
import 'package:money_box/domain/models/finance_models.dart';
import 'package:money_box/domain/services/budget_calculator.dart';
import 'package:money_box/domain/services/dashboard_builder.dart';
import 'package:money_box/domain/services/finance_calculator.dart';
import 'package:money_box/domain/services/goal_calculator.dart';
import 'package:money_box/domain/services/report_builder.dart';

int _nextId = 1;

Account _account({
  required int id,
  required String name,
  int initialBalanceCents = 0,
  bool isActive = true,
  AccountType type = AccountType.checking,
}) {
  return Account(
    id: id,
    name: name,
    type: type,
    initialBalanceCents: initialBalanceCents,
    colorValue: 0xFF0F766E,
    isActive: isActive,
    createdAt: DateTime(2026, 1, 1),
  );
}

Category _category({
  required int id,
  required String name,
  TransactionType type = TransactionType.expense,
  int colorValue = 0xFFEA580C,
  int iconIndex = 0,
}) {
  return Category(
    id: id,
    name: name,
    type: type,
    iconIndex: iconIndex,
    colorValue: colorValue,
    isDefault: false,
    sortOrder: 0,
  );
}

TransactionView _view({
  int? id,
  required TransactionType type,
  required int amountCents,
  required DateTime date,
  int accountId = 1,
  int? toAccountId,
  int? categoryId,
  String? categoryName,
  String note = '',
  String accountName = 'Efectivo',
}) {
  return TransactionView(
    tx: Transaction(
      id: id ?? _nextId++,
      type: type,
      amountCents: amountCents,
      accountId: accountId,
      toAccountId: toAccountId,
      categoryId: categoryId,
      date: date,
      note: note,
      recurringRuleId: null,
      createdAt: date,
    ),
    accountName: accountName,
    accountColorValue: 0xFF0F766E,
    categoryName: categoryName,
    categoryIconIndex: categoryId == null ? null : 3,
    categoryColorValue: categoryId == null ? null : 0xFFEA580C,
    toAccountName: toAccountId == null ? null : 'Ahorros',
    toAccountColorValue: toAccountId == null ? null : 0xFF2563EB,
  );
}

void main() {
  group('saldos de cuentas', () {
    final accounts = [
      _account(id: 1, name: 'Banco', initialBalanceCents: 100000),
      _account(id: 2, name: 'Ahorros'),
      _account(id: 3, name: 'Tarjeta', type: AccountType.creditCard),
    ];
    final transactions = [
      _view(
        type: TransactionType.income,
        amountCents: 50000,
        date: DateTime(2026, 3, 1),
        accountId: 1,
      ),
      _view(
        type: TransactionType.expense,
        amountCents: 20000,
        date: DateTime(2026, 3, 2),
        accountId: 1,
      ),
      _view(
        type: TransactionType.transfer,
        amountCents: 30000,
        date: DateTime(2026, 3, 3),
        accountId: 1,
        toAccountId: 2,
      ),
      _view(
        type: TransactionType.expense,
        amountCents: 4500,
        date: DateTime(2026, 3, 4),
        accountId: 3,
      ),
    ];

    test('saldo = inicial + ingresos - gastos - transferencias enviadas + recibidas', () {
      final balances = FinanceCalculator.balancesByAccount(accounts, transactions);
      expect(balances[1], 100000 + 50000 - 20000 - 30000);
      expect(balances[2], 30000);
      expect(balances[3], -4500);
    });

    test('accountsWithBalance conserva el orden de las cuentas', () {
      final result = FinanceCalculator.accountsWithBalance(accounts, transactions);
      expect(result.map((item) => item.account.id), [1, 2, 3]);
      expect(result.map((item) => item.balanceCents), [100000, 30000, -4500]);
    });

    test('totalBalance suma todas las cuentas (las transferencias no cambian el total)', () {
      expect(
        FinanceCalculator.totalBalance(accounts, transactions),
        100000 + 50000 - 20000 - 4500,
      );
    });
  });

  group('rangos de fechas', () {
    final transactions = [
      _view(
        type: TransactionType.income,
        amountCents: 100000,
        date: DateTime(2026, 3, 1),
        accountId: 1,
      ),
      _view(
        type: TransactionType.expense,
        amountCents: 25000,
        date: DateTime(2026, 3, 31),
        accountId: 1,
        categoryId: 10,
        categoryName: 'Comida',
      ),
      _view(
        type: TransactionType.expense,
        amountCents: 8000,
        date: DateTime(2026, 4, 1),
        accountId: 1,
        categoryId: 10,
        categoryName: 'Comida',
      ),
      _view(
        type: TransactionType.transfer,
        amountCents: 50000,
        date: DateTime(2026, 3, 15),
        accountId: 1,
        toAccountId: 2,
      ),
    ];

    test('inRange incluye el inicio y excluye el fin', () {
      final start = DateTime(2026, 3, 1);
      final end = DateTime(2026, 4, 1);
      expect(FinanceCalculator.inRange(start, start, end), isTrue);
      expect(FinanceCalculator.inRange(DateTime(2026, 3, 31, 23, 59), start, end), isTrue);
      expect(FinanceCalculator.inRange(end, start, end), isFalse);
      expect(FinanceCalculator.inRange(DateTime(2026, 2, 28), start, end), isFalse);
    });

    test('incomeBetween y expenseBetween ignoran transferencias y otros meses', () {
      final start = DateTime(2026, 3, 1);
      final end = DateTime(2026, 4, 1);
      expect(FinanceCalculator.incomeBetween(transactions, start, end), 100000);
      expect(FinanceCalculator.expenseBetween(transactions, start, end), 25000);
    });

    test('monthlySeries genera un punto por mes con sus totales', () {
      final series = FinanceCalculator.monthlySeries(
        transactions,
        from: (year: 2026, month: 2),
        months: 4,
      );
      expect(series.map((point) => point.month), [
        (year: 2026, month: 2),
        (year: 2026, month: 3),
        (year: 2026, month: 4),
        (year: 2026, month: 5),
      ]);
      expect(series[1].incomeCents, 100000);
      expect(series[1].expenseCents, 25000);
      expect(series[1].netCents, 75000);
      expect(series[2].expenseCents, 8000);
      expect(series[0].incomeCents, 0);
      expect(series[3].expenseCents, 0);
    });

    test('monthlySeries cruza el cambio de año', () {
      final series = FinanceCalculator.monthlySeries(
        const [],
        from: (year: 2025, month: 11),
        months: 4,
      );
      expect(series.map((point) => point.month), [
        (year: 2025, month: 11),
        (year: 2025, month: 12),
        (year: 2026, month: 1),
        (year: 2026, month: 2),
      ]);
    });
  });

  group('categoryBreakdown', () {
    final transactions = [
      _view(
        type: TransactionType.expense,
        amountCents: 30000,
        date: DateTime(2026, 3, 2),
        categoryId: 1,
        categoryName: 'Comida',
      ),
      _view(
        type: TransactionType.expense,
        amountCents: 10000,
        date: DateTime(2026, 3, 5),
        categoryId: 2,
        categoryName: 'Transporte',
      ),
      _view(
        type: TransactionType.expense,
        amountCents: 20000,
        date: DateTime(2026, 3, 7),
        categoryId: 1,
        categoryName: 'Comida',
      ),
      _view(
        type: TransactionType.expense,
        amountCents: 5000,
        date: DateTime(2026, 3, 8),
      ),
      _view(
        type: TransactionType.expense,
        amountCents: 90000,
        date: DateTime(2026, 4, 1),
        categoryId: 2,
        categoryName: 'Transporte',
      ),
      _view(
        type: TransactionType.income,
        amountCents: 500000,
        date: DateTime(2026, 3, 1),
        categoryId: 3,
        categoryName: 'Salario',
      ),
      _view(
        type: TransactionType.transfer,
        amountCents: 40000,
        date: DateTime(2026, 3, 9),
        toAccountId: 2,
      ),
    ];

    test('agrupa por categoría, ordena de mayor a menor y calcula la cuota', () {
      final slices = FinanceCalculator.categoryBreakdown(
        transactions: transactions,
        type: TransactionType.expense,
        start: DateTime(2026, 3, 1),
        endExclusive: DateTime(2026, 4, 1),
      );
      expect(slices.map((slice) => slice.name), ['Comida', 'Transporte', 'Sin categoría']);
      expect(slices.map((slice) => slice.amountCents), [50000, 10000, 5000]);
      expect(slices[0].share, closeTo(50000 / 65000, 1e-9));
      expect(slices[2].categoryId, isNull);
      expect(slices[2].iconIndex, isNotNull);
      expect(slices.fold<double>(0, (sum, slice) => sum + slice.share), closeTo(1, 1e-9));
    });

    test('devuelve lista vacía si no hay movimientos del tipo en el rango', () {
      final slices = FinanceCalculator.categoryBreakdown(
        transactions: transactions,
        type: TransactionType.expense,
        start: DateTime(2025, 1, 1),
        endExclusive: DateTime(2025, 2, 1),
      );
      expect(slices, isEmpty);
    });
  });

  group('BudgetCalculator', () {
    final categories = [
      _category(id: 1, name: 'Comida'),
      _category(id: 2, name: 'Transporte'),
      _category(id: 3, name: 'Ocio'),
      _category(id: 4, name: 'Salario', type: TransactionType.income),
    ];
    final budgets = [
      Budget(id: 1, categoryId: 1, year: 2026, month: 3, limitCents: 50000, createdAt: DateTime(2026, 3, 1)),
      Budget(id: 2, categoryId: 2, year: 2026, month: 3, limitCents: 20000, createdAt: DateTime(2026, 3, 1)),
      Budget(id: 3, categoryId: 3, year: 2026, month: 3, limitCents: 10000, createdAt: DateTime(2026, 3, 1)),
      Budget(id: 4, categoryId: 1, year: 2026, month: 4, limitCents: 60000, createdAt: DateTime(2026, 4, 1)),
      Budget(id: 5, categoryId: 99, year: 2026, month: 3, limitCents: 5000, createdAt: DateTime(2026, 3, 1)),
    ];
    final transactions = [
      _view(type: TransactionType.expense, amountCents: 42000, date: DateTime(2026, 3, 5), categoryId: 1),
      _view(type: TransactionType.expense, amountCents: 9000, date: DateTime(2026, 3, 6), categoryId: 1),
      _view(type: TransactionType.expense, amountCents: 20000, date: DateTime(2026, 3, 7), categoryId: 2),
      _view(type: TransactionType.expense, amountCents: 5000, date: DateTime(2026, 3, 8), categoryId: 3),
      _view(type: TransactionType.expense, amountCents: 1000, date: DateTime(2026, 3, 8)),
      _view(type: TransactionType.expense, amountCents: 30000, date: DateTime(2026, 4, 1), categoryId: 1),
      _view(type: TransactionType.income, amountCents: 100000, date: DateTime(2026, 3, 1), categoryId: 4),
      _view(type: TransactionType.transfer, amountCents: 5000, date: DateTime(2026, 3, 9), toAccountId: 2),
    ];

    test('solo incluye presupuestos del mes y categorías existentes', () {
      final statuses = BudgetCalculator.statuses(
        budgets: budgets,
        categories: categories,
        transactions: transactions,
        month: (year: 2026, month: 3),
      );
      expect(statuses.map((status) => status.budget.id).toSet(), {1, 2, 3});
    });

    test('calcula gasto real y ordena por porcentaje consumido', () {
      final statuses = BudgetCalculator.statuses(
        budgets: budgets,
        categories: categories,
        transactions: transactions,
        month: (year: 2026, month: 3),
      );
      expect(statuses.map((status) => status.category.name), ['Comida', 'Transporte', 'Ocio']);
      expect(statuses.map((status) => status.spentCents), [51000, 20000, 5000]);
    });

    test('estados: dentro del límite, cerca del límite y excedido', () {
      final statuses = BudgetCalculator.statuses(
        budgets: budgets,
        categories: categories,
        transactions: transactions,
        month: (year: 2026, month: 3),
      );
      final comida = statuses[0];
      expect(comida.progress, closeTo(1.02, 1e-9));
      expect(comida.progressClamped, 1.0);
      expect(comida.isOverBudget, isTrue);
      expect(comida.isNearLimit, isFalse);
      expect(comida.remainingCents, -1000);

      final transporte = statuses[1];
      expect(transporte.progress, 1.0);
      expect(transporte.isOverBudget, isFalse);
      expect(transporte.isNearLimit, isTrue);
      expect(transporte.remainingCents, 0);

      final ocio = statuses[2];
      expect(ocio.progress, closeTo(0.5, 1e-9));
      expect(ocio.isOverBudget, isFalse);
      expect(ocio.isNearLimit, isFalse);
      expect(ocio.remainingCents, 5000);
    });
  });

  group('GoalCalculator', () {
    final goals = [
      SavingsGoal(id: 1, name: 'Emergencia', targetCents: 100000, deadline: DateTime(2026, 12, 31), colorValue: 0xFF16A34A, iconIndex: 0, createdAt: DateTime(2026, 1, 1)),
      SavingsGoal(id: 2, name: 'Viaje', targetCents: 200000, deadline: null, colorValue: 0xFF2563EB, iconIndex: 0, createdAt: DateTime(2026, 1, 2)),
      SavingsGoal(id: 3, name: 'Auto', targetCents: 50000, deadline: DateTime(2026, 6, 30), colorValue: 0xFF7C3AED, iconIndex: 0, createdAt: DateTime(2026, 1, 3)),
    ];
    final contributions = [
      GoalContribution(id: 1, goalId: 1, amountCents: 40000, date: DateTime(2026, 2, 1), note: '', createdAt: DateTime(2026, 2, 1)),
      GoalContribution(id: 2, goalId: 1, amountCents: 10000, date: DateTime(2026, 3, 1), note: '', createdAt: DateTime(2026, 3, 1)),
      GoalContribution(id: 3, goalId: 2, amountCents: 180000, date: DateTime(2026, 3, 5), note: '', createdAt: DateTime(2026, 3, 5)),
      GoalContribution(id: 4, goalId: 3, amountCents: 50000, date: DateTime(2026, 3, 10), note: '', createdAt: DateTime(2026, 3, 10)),
    ];

    test('suma los aportes de cada meta y ordena activas primero por progreso', () {
      final progress = GoalCalculator.progress(goals: goals, contributions: contributions);
      expect(progress.map((item) => item.goal.id), [2, 1, 3]);
      expect(progress.map((item) => item.savedCents), [180000, 50000, 50000]);
    });

    test('propiedades de GoalProgress', () {
      final progress = GoalCalculator.progress(goals: goals, contributions: contributions);
      final viaje = progress[0];
      expect(viaje.progress, closeTo(0.9, 1e-9));
      expect(viaje.progressClamped, closeTo(0.9, 1e-9));
      expect(viaje.progressPercent, closeTo(90, 1e-9));
      expect(viaje.isCompleted, isFalse);
      expect(viaje.remainingCents, 20000);

      final emergencia = progress[1];
      expect(emergencia.savedCents, 50000);
      expect(emergencia.isCompleted, isFalse);
      expect(emergencia.remainingCents, 50000);

      final auto = progress[2];
      expect(auto.isCompleted, isTrue);
      expect(auto.progressClamped, 1.0);
      expect(auto.remainingCents, 0);
    });

    test('daysLeft cuenta los días hasta la fecha límite', () {
      final progress = GoalCalculator.progress(goals: goals, contributions: contributions);
      final now = DateTime(2026, 3, 1, 18, 30);
      expect(progress[0].daysLeft(now), isNull);
      expect(progress[1].daysLeft(now), 305);
      expect(progress[2].daysLeft(now), 121);
      expect(progress[1].daysLeft(DateTime(2026, 12, 31)), 0);
    });
  });

  group('buildReport', () {
    final transactions = [
      _view(type: TransactionType.income, amountCents: 300000, date: DateTime(2026, 1, 10), categoryId: 1, categoryName: 'Salario'),
      _view(type: TransactionType.expense, amountCents: 60000, date: DateTime(2026, 1, 15), categoryId: 2, categoryName: 'Comida'),
      _view(type: TransactionType.income, amountCents: 200000, date: DateTime(2026, 2, 10), categoryId: 1, categoryName: 'Salario'),
      _view(type: TransactionType.expense, amountCents: 90000, date: DateTime(2026, 2, 20), categoryId: 2, categoryName: 'Comida'),
      _view(type: TransactionType.expense, amountCents: 10000, date: DateTime(2026, 2, 21), categoryId: 3, categoryName: 'Ocio'),
      _view(type: TransactionType.transfer, amountCents: 50000, date: DateTime(2026, 2, 25), accountId: 1, toAccountId: 2),
      _view(type: TransactionType.expense, amountCents: 99900, date: DateTime(2026, 3, 1), categoryId: 2, categoryName: 'Comida'),
    ];
    final start = DateTime(2026, 1, 1);
    final end = DateTime(2026, 3, 1);

    test('agrega ingresos, gastos, conteo y serie mensual del periodo', () {
      final report = buildReport(transactions: transactions, start: start, endExclusive: end);
      expect(report.incomeCents, 500000);
      expect(report.expenseCents, 160000);
      expect(report.netCents, 340000);
      expect(report.savingsRate, closeTo(0.68, 1e-9));
      // Cuenta todos los movimientos del rango, incluidas las transferencias.
      expect(report.transactionCount, 6);
      expect(report.isEmpty, isFalse);
      expect(report.monthly.map((point) => point.month), [
        (year: 2026, month: 1),
        (year: 2026, month: 2),
      ]);
      expect(report.monthly[0].incomeCents, 300000);
      expect(report.monthly[0].expenseCents, 60000);
      expect(report.monthly[1].incomeCents, 200000);
      expect(report.monthly[1].expenseCents, 100000);
      expect(report.monthsCount, 2);
      expect(report.averageMonthlyExpenseCents, 80000);
      expect(report.averageMonthlyIncomeCents, 250000);
    });

    test('desglosa gastos e ingresos por categoría', () {
      final report = buildReport(transactions: transactions, start: start, endExclusive: end);
      expect(report.expenseByCategory.map((slice) => slice.name), ['Comida', 'Ocio']);
      expect(report.expenseByCategory.map((slice) => slice.amountCents), [150000, 10000]);
      expect(report.incomeByCategory.map((slice) => slice.name), ['Salario']);
      expect(report.incomeByCategory.single.amountCents, 500000);
      expect(report.incomeByCategory.single.share, 1.0);
    });

    test('un periodo sin movimientos se marca como vacío', () {
      final report = buildReport(
        transactions: transactions,
        start: DateTime(2025, 1, 1),
        endExclusive: DateTime(2025, 7, 1),
      );
      expect(report.isEmpty, isTrue);
      expect(report.incomeCents, 0);
      expect(report.expenseCents, 0);
      expect(report.savingsRate, 0);
      expect(report.monthly, hasLength(6));
    });

    test('rangeForPreset calcula los periodos predefinidos', () {
      final now = DateTime(2026, 3, 15, 10);
      final last6 = rangeForPreset(ReportPreset.last6Months, now);
      expect(last6.start, DateTime(2025, 10, 1));
      expect(last6.endExclusive, DateTime(2026, 4, 1));

      final last12 = rangeForPreset(ReportPreset.last12Months, now);
      expect(last12.start, DateTime(2025, 4, 1));
      expect(last12.endExclusive, DateTime(2026, 4, 1));

      final thisYear = rangeForPreset(ReportPreset.thisYear, now);
      expect(thisYear.start, DateTime(2026, 1, 1));
      expect(thisYear.endExclusive, DateTime(2027, 1, 1));

      final january = rangeForPreset(ReportPreset.last6Months, DateTime(2026, 1, 31));
      expect(january.start, DateTime(2025, 8, 1));
      expect(january.endExclusive, DateTime(2026, 2, 1));
    });
  });

  group('buildDashboard', () {
    final now = DateTime(2026, 3, 20, 12);
    final accounts = [
      _account(id: 1, name: 'Banco', initialBalanceCents: 100000),
      _account(id: 2, name: 'Antigua', initialBalanceCents: 50000, isActive: false),
    ];
    final categories = [
      _category(id: 1, name: 'Comida'),
      _category(id: 2, name: 'Salario', type: TransactionType.income),
    ];
    final transactions = [
      for (var i = 0; i < 8; i++)
        _view(
          type: TransactionType.expense,
          amountCents: 1000 + i,
          date: DateTime(2026, 3, 1 + i),
          accountId: 1,
          categoryId: 1,
          categoryName: 'Comida',
        ),
      _view(type: TransactionType.expense, amountCents: 20000, date: DateTime(2026, 2, 10), accountId: 1, categoryId: 1),
      _view(type: TransactionType.income, amountCents: 80000, date: DateTime(2026, 3, 5), accountId: 1, categoryId: 2),
      _view(type: TransactionType.income, amountCents: 40000, date: DateTime(2026, 3, 6), accountId: 2, categoryId: 2),
    ];
    final budgets = [
      Budget(id: 1, categoryId: 1, year: 2026, month: 3, limitCents: 20000, createdAt: DateTime(2026, 3, 1)),
    ];
    final goals = [
      SavingsGoal(id: 1, name: 'Viaje', targetCents: 100000, deadline: null, colorValue: 0xFF2563EB, iconIndex: 0, createdAt: DateTime(2026, 1, 1)),
    ];
    final contributions = [
      GoalContribution(id: 1, goalId: 1, amountCents: 25000, date: DateTime(2026, 3, 2), note: '', createdAt: DateTime(2026, 3, 2)),
    ];
    final rules = [
      RecurringRule(id: 1, description: 'Alquiler', type: TransactionType.expense, amountCents: 50000, accountId: 1, categoryId: 1, frequency: RecurrenceFrequency.monthly, nextDate: DateTime(2026, 4, 1), isActive: true, note: '', createdAt: DateTime(2026, 1, 1)),
      RecurringRule(id: 2, description: 'Pausada', type: TransactionType.expense, amountCents: 1000, accountId: 1, categoryId: null, frequency: RecurrenceFrequency.monthly, nextDate: DateTime(2026, 3, 1), isActive: false, note: '', createdAt: DateTime(2026, 1, 1)),
      RecurringRule(id: 3, description: 'Salario', type: TransactionType.income, amountCents: 300000, accountId: 1, categoryId: 2, frequency: RecurrenceFrequency.monthly, nextDate: DateTime(2026, 3, 30), isActive: true, note: '', createdAt: DateTime(2026, 1, 1)),
    ];

    DashboardData build() => buildDashboard(
          accounts: accounts,
          transactions: transactions,
          categories: categories,
          budgets: budgets,
          goals: goals,
          contributions: contributions,
          rules: rules,
          now: now,
        );

    test('solo las cuentas activas cuentan para el saldo total del panel', () {
      final data = build();
      expect(data.accounts.map((item) => item.account.id), [1]);
      // Banco: 100000 + 80000 - (1000+...+1007 = 8028) - 20000 = 151972
      expect(data.accounts.single.balanceCents, 151972);
      expect(data.totalBalanceCents, 151972);
    });

    test('totales del mes en curso y comparación con el mes anterior', () {
      final data = build();
      expect(data.monthKey, (year: 2026, month: 3));
      expect(data.monthIncomeCents, 120000);
      expect(data.monthExpenseCents, 8028);
      expect(data.previousMonthExpenseCents, 20000);
      expect(data.monthNetCents, 120000 - 8028);
      expect(data.savingsRate, closeTo((120000 - 8028) / 120000, 1e-9));
      expect(data.expenseChange, closeTo((8028 - 20000) / 20000, 1e-9));
    });

    test('los gastos del mes excluyen los del mes anterior en el desglose', () {
      final data = build();
      expect(data.expenseByCategory.single.amountCents, 8028);
      expect(data.expenseByCategory.single.name, 'Comida');
    });

    test('serie de 6 meses terminando en el mes actual', () {
      final data = build();
      expect(data.lastSixMonths.map((point) => point.month), [
        (year: 2025, month: 10),
        (year: 2025, month: 11),
        (year: 2025, month: 12),
        (year: 2026, month: 1),
        (year: 2026, month: 2),
        (year: 2026, month: 3),
      ]);
      expect(data.lastSixMonths.last.incomeCents, 120000);
      expect(data.lastSixMonths[4].expenseCents, 20000);
    });

    test('presupuestos, metas y recurrentes activos ordenados por fecha', () {
      final data = build();
      expect(data.budgets.single.spentCents, 8028);
      expect(data.goals.single.savedCents, 25000);
      expect(data.upcomingRecurring.map((rule) => rule.id), [3, 1]);
    });

    test('recentTransactions se limita a los 6 movimientos más recientes recibidos', () {
      final data = build();
      expect(data.recentTransactions, hasLength(6));
      expect(data.recentTransactions.first.tx.date, DateTime(2026, 3, 1));
      expect(data.recentTransactions.last.tx.date, DateTime(2026, 3, 6));
    });

    test('sin gasto previo no hay variación porcentual', () {
      final data = buildDashboard(
        accounts: accounts,
        transactions: transactions.where((view) => view.tx.date.month == 3).toList(),
        categories: categories,
        budgets: const [],
        goals: const [],
        contributions: const [],
        rules: const [],
        now: now,
      );
      expect(data.expenseChange, isNull);
      expect(data.budgets, isEmpty);
      expect(data.goals, isEmpty);
      expect(data.upcomingRecurring, isEmpty);
    });
  });
}
