import 'package:drift/drift.dart';

import '../../../core/utils/app_dates.dart';
import '../../../domain/exceptions.dart';
import '../../../domain/models/enums.dart';
import '../app_database.dart';
import '../tables.dart';

part 'recurring_dao.g.dart';

@DriftAccessor(tables: [RecurringRules, Transactions])
class RecurringDao extends DatabaseAccessor<AppDatabase> with _$RecurringDaoMixin {
  RecurringDao(super.db);

  Stream<List<RecurringRule>> watchAll() {
    return (select(recurringRules)
          ..orderBy([
            (t) => OrderingTerm.desc(t.isActive),
            (t) => OrderingTerm.asc(t.nextDate),
            (t) => OrderingTerm.asc(t.description),
          ]))
        .watch();
  }

  Future<List<RecurringRule>> getActiveDue(DateTime until) {
    return (select(recurringRules)
          ..where(
            (t) => t.isActive.equals(true) & t.nextDate.isSmallerOrEqualValue(until),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.nextDate)]))
        .get();
  }

  void _validate({
    required String description,
    required TransactionType type,
    required int amountCents,
  }) {
    if (description.trim().isEmpty) {
      throw const ValidationException('La descripción es obligatoria.');
    }
    if (amountCents <= 0) {
      throw const ValidationException('El importe debe ser mayor que cero.');
    }
    if (type == TransactionType.transfer) {
      throw const ValidationException(
        'Una regla recurrente solo puede ser un ingreso o un gasto.',
      );
    }
  }

  Future<int> createRule({
    required String description,
    required TransactionType type,
    required int amountCents,
    required int accountId,
    int? categoryId,
    required RecurrenceFrequency frequency,
    required DateTime nextDate,
    String note = '',
  }) async {
    _validate(description: description, type: type, amountCents: amountCents);
    return into(recurringRules).insert(
      RecurringRulesCompanion.insert(
        description: description.trim(),
        type: type,
        amountCents: amountCents,
        accountId: accountId,
        categoryId: Value(categoryId),
        frequency: frequency,
        nextDate: dateOnly(nextDate),
        note: Value(note.trim()),
      ),
    );
  }

  Future<void> updateRule({
    required int id,
    required String description,
    required TransactionType type,
    required int amountCents,
    required int accountId,
    int? categoryId,
    required RecurrenceFrequency frequency,
    required DateTime nextDate,
    String note = '',
  }) async {
    _validate(description: description, type: type, amountCents: amountCents);
    final affected = await (update(recurringRules)..where((t) => t.id.equals(id))).write(
      RecurringRulesCompanion(
        description: Value(description.trim()),
        type: Value(type),
        amountCents: Value(amountCents),
        accountId: Value(accountId),
        categoryId: Value(categoryId),
        frequency: Value(frequency),
        nextDate: Value(dateOnly(nextDate)),
        note: Value(note.trim()),
      ),
    );
    if (affected == 0) {
      throw const ValidationException('La regla recurrente ya no existe.');
    }
  }

  Future<void> setActive(int id, bool isActive) {
    return (update(recurringRules)..where((t) => t.id.equals(id)))
        .write(RecurringRulesCompanion(isActive: Value(isActive)));
  }

  Future<void> updateNextDate(int id, DateTime nextDate) {
    return (update(recurringRules)..where((t) => t.id.equals(id)))
        .write(RecurringRulesCompanion(nextDate: Value(dateOnly(nextDate))));
  }

  /// Borra la regla pero conserva los movimientos que ya había generado.
  Future<void> deleteRule(int id) async {
    await transaction(() async {
      await (update(transactions)..where((t) => t.recurringRuleId.equals(id)))
          .write(const TransactionsCompanion(recurringRuleId: Value(null)));
      await (delete(recurringRules)..where((t) => t.id.equals(id))).go();
    });
  }
}
