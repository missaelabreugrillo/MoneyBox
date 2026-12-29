import 'package:drift/drift.dart';

import '../../../domain/exceptions.dart';
import '../../../domain/models/enums.dart';
import '../app_database.dart';
import '../tables.dart';

part 'categories_dao.g.dart';

@DriftAccessor(tables: [Categories, Transactions, Budgets, RecurringRules])
class CategoriesDao extends DatabaseAccessor<AppDatabase> with _$CategoriesDaoMixin {
  CategoriesDao(super.db);

  Stream<List<Category>> watchAll() {
    return (select(categories)
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.name),
          ]))
        .watch();
  }

  Future<List<Category>> getAll() {
    return (select(categories)
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.name),
          ]))
        .get();
  }

  Future<void> _ensureUniqueName(
    String name,
    TransactionType type, {
    int? excludeId,
  }) async {
    if (type == TransactionType.transfer) {
      throw const ValidationException('Las categorías solo pueden ser de ingreso o de gasto.');
    }
    final rows = await (select(categories)..where((t) => t.type.equalsValue(type))).get();
    final lower = name.toLowerCase();
    for (final row in rows) {
      if (row.id != excludeId && row.name.toLowerCase() == lower) {
        throw ValidationException('Ya existe una categoría llamada "${row.name}" de ese tipo.');
      }
    }
  }

  Future<int> createCategory({
    required String name,
    required TransactionType type,
    required int iconIndex,
    required int colorValue,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('El nombre de la categoría es obligatorio.');
    }
    if (trimmed.length > 40) {
      throw const ValidationException('El nombre no puede superar los 40 caracteres.');
    }
    await _ensureUniqueName(trimmed, type);
    // Las categorías nuevas se añaden al final de la lista.
    final existing = await select(categories).get();
    final nextOrder = existing.fold<int>(
          -1,
          (max, category) => category.sortOrder > max ? category.sortOrder : max,
        ) +
        1;
    return into(categories).insert(
      CategoriesCompanion.insert(
        name: trimmed,
        type: type,
        iconIndex: Value(iconIndex),
        colorValue: Value(colorValue),
        isDefault: const Value(false),
        sortOrder: Value(nextOrder),
      ),
    );
  }

  Future<void> updateCategory({
    required int id,
    required String name,
    required int iconIndex,
    required int colorValue,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('El nombre de la categoría es obligatorio.');
    }
    if (trimmed.length > 40) {
      throw const ValidationException('El nombre no puede superar los 40 caracteres.');
    }
    final existing = await (select(categories)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (existing == null) {
      throw const ValidationException('La categoría ya no existe.');
    }
    await _ensureUniqueName(trimmed, existing.type, excludeId: id);
    await (update(categories)..where((t) => t.id.equals(id))).write(
      CategoriesCompanion(
        name: Value(trimmed),
        iconIndex: Value(iconIndex),
        colorValue: Value(colorValue),
        // Una categoría personalizada por el usuario deja de ser "predeterminada".
        isDefault: const Value(false),
      ),
    );
  }

  /// Borra una categoría sin perder el histórico: las transacciones y reglas
  /// que la usaban se quedan "sin categoría" y sus presupuestos se eliminan.
  Future<void> deleteCategory(int id) async {
    await transaction(() async {
      await (update(transactions)..where((t) => t.categoryId.equals(id)))
          .write(const TransactionsCompanion(categoryId: Value(null)));
      await (update(recurringRules)..where((t) => t.categoryId.equals(id)))
          .write(const RecurringRulesCompanion(categoryId: Value(null)));
      await (delete(budgets)..where((t) => t.categoryId.equals(id))).go();
      await (delete(categories)..where((t) => t.id.equals(id))).go();
    });
  }
}
