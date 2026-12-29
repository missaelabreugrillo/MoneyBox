import 'package:drift/drift.dart';

import '../../../domain/exceptions.dart';
import '../app_database.dart';
import '../tables.dart';

part 'budgets_dao.g.dart';

@DriftAccessor(tables: [Budgets])
class BudgetsDao extends DatabaseAccessor<AppDatabase> with _$BudgetsDaoMixin {
  BudgetsDao(super.db);

  Stream<List<Budget>> watchAll() {
    return (select(budgets)
          ..orderBy([
            (t) => OrderingTerm.desc(t.year),
            (t) => OrderingTerm.desc(t.month),
            (t) => OrderingTerm.asc(t.categoryId),
          ]))
        .watch();
  }

  Future<List<Budget>> getForMonth(int year, int month) {
    return (select(budgets)..where((t) => t.year.equals(year) & t.month.equals(month))).get();
  }

  Future<void> _upsert({
    required int categoryId,
    required int year,
    required int month,
    required int limitCents,
  }) async {
    if (limitCents <= 0) {
      throw const ValidationException('El límite del presupuesto debe ser mayor que cero.');
    }
    final existing = await (select(budgets)
          ..where(
            (t) =>
                t.categoryId.equals(categoryId) &
                t.year.equals(year) &
                t.month.equals(month),
          ))
        .getSingleOrNull();
    if (existing == null) {
      await into(budgets).insert(
        BudgetsCompanion.insert(
          categoryId: categoryId,
          year: year,
          month: month,
          limitCents: limitCents,
        ),
      );
    } else {
      await (update(budgets)..where((t) => t.id.equals(existing.id)))
          .write(BudgetsCompanion(limitCents: Value(limitCents)));
    }
  }

  /// Crea el presupuesto de una categoría para un mes o actualiza su límite
  /// si ya existía.
  Future<void> setBudget({
    required int categoryId,
    required int year,
    required int month,
    required int limitCents,
  }) {
    return transaction(
      () => _upsert(
        categoryId: categoryId,
        year: year,
        month: month,
        limitCents: limitCents,
      ),
    );
  }

  Future<void> deleteBudget(int id) {
    return (delete(budgets)..where((t) => t.id.equals(id))).go();
  }

  /// Copia los presupuestos de un mes a otro. Devuelve cuántos se copiaron.
  Future<int> copyBudgets({
    required int fromYear,
    required int fromMonth,
    required int toYear,
    required int toMonth,
  }) async {
    final source = await getForMonth(fromYear, fromMonth);
    if (source.isEmpty) return 0;
    await transaction(() async {
      for (final budget in source) {
        await _upsert(
          categoryId: budget.categoryId,
          year: toYear,
          month: toMonth,
          limitCents: budget.limitCents,
        );
      }
    });
    return source.length;
  }
}
