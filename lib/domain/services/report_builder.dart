import '../../core/utils/app_dates.dart';
import '../../data/database/views.dart';
import '../models/enums.dart';
import '../models/finance_models.dart';
import 'finance_calculator.dart';

/// Rango de fechas de un informe: [start] incluido, [endExclusive] excluido.
typedef ReportRange = ({DateTime start, DateTime endExclusive});

/// Periodos predefinidos que ofrece la pantalla de informes.
enum ReportPreset { last6Months, last12Months, thisYear }

extension ReportPresetLabel on ReportPreset {
  String get label => switch (this) {
        ReportPreset.last6Months => 'Últimos 6 meses',
        ReportPreset.last12Months => 'Últimos 12 meses',
        ReportPreset.thisYear => 'Este año',
      };
}

/// Calcula el rango de fechas de un periodo predefinido tomando [now] como
/// referencia. Los periodos "últimos N meses" incluyen el mes en curso.
ReportRange rangeForPreset(ReportPreset preset, DateTime now) {
  final current = monthKeyOf(now);
  return switch (preset) {
    ReportPreset.last6Months => (
        start: monthKeyDate(shiftMonth(current, -5)),
        endExclusive: monthKeyDate(shiftMonth(current, 1)),
      ),
    ReportPreset.last12Months => (
        start: monthKeyDate(shiftMonth(current, -11)),
        endExclusive: monthKeyDate(shiftMonth(current, 1)),
      ),
    ReportPreset.thisYear => (
        start: DateTime(now.year, 1, 1),
        endExclusive: DateTime(now.year + 1, 1, 1),
      ),
  };
}

/// Construye los datos agregados de un periodo para la pantalla de informes.
/// [endExclusive] no se incluye en el periodo.
ReportData buildReport({
  required List<TransactionView> transactions,
  required DateTime start,
  required DateTime endExclusive,
}) {
  final monthly = <MonthlyPoint>[];
  var cursor = DateTime(start.year, start.month, 1);
  while (cursor.isBefore(endExclusive) && monthly.length < 60) {
    final next = DateTime(cursor.year, cursor.month + 1, 1);
    monthly.add(
      MonthlyPoint(
        month: (year: cursor.year, month: cursor.month),
        incomeCents: FinanceCalculator.incomeBetween(transactions, cursor, next),
        expenseCents: FinanceCalculator.expenseBetween(transactions, cursor, next),
      ),
    );
    cursor = next;
  }

  final count = transactions
      .where((view) => FinanceCalculator.inRange(view.tx.date, start, endExclusive))
      .length;

  return ReportData(
    start: start,
    endExclusive: endExclusive,
    incomeCents: FinanceCalculator.incomeBetween(transactions, start, endExclusive),
    expenseCents: FinanceCalculator.expenseBetween(transactions, start, endExclusive),
    monthly: monthly,
    expenseByCategory: FinanceCalculator.categoryBreakdown(
      transactions: transactions,
      type: TransactionType.expense,
      start: start,
      endExclusive: endExclusive,
    ),
    incomeByCategory: FinanceCalculator.categoryBreakdown(
      transactions: transactions,
      type: TransactionType.income,
      start: start,
      endExclusive: endExclusive,
    ),
    transactionCount: count,
  );
}
