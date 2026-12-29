import '../../core/utils/app_dates.dart';
import '../../data/database/app_database.dart';

/// Genera las transacciones de las reglas recurrentes que ya han vencido.
///
/// Se ejecuta al arrancar la aplicación, periódicamente mientras está abierta y
/// al guardar una regla. Por cada regla vencida crea un movimiento por cada
/// fecha pendiente hasta hoy y avanza `nextDate` a la siguiente fecha futura.
class RecurringProcessor {
  const RecurringProcessor(this.db);

  final AppDatabase db;

  /// Límite de seguridad para no generar cientos de movimientos de golpe si la
  /// app lleva mucho tiempo sin abrirse.
  static const int maxOccurrencesPerRule = 120;

  /// Devuelve cuántas transacciones se han generado.
  Future<int> processDue(DateTime now) async {
    final today = dateOnly(now);
    final due = await db.recurringDao.getActiveDue(
      DateTime(today.year, today.month, today.day, 23, 59, 59),
    );
    var generated = 0;

    for (final rule in due) {
      var next = dateOnly(rule.nextDate);
      var count = 0;
      await db.transaction(() async {
        while (!next.isAfter(today) && count < maxOccurrencesPerRule) {
          await db.transactionsDao.createTransaction(
            type: rule.type,
            amountCents: rule.amountCents,
            accountId: rule.accountId,
            categoryId: rule.categoryId,
            date: next,
            note: rule.note.isEmpty ? rule.description : rule.note,
            recurringRuleId: rule.id,
          );
          next = addRecurrence(next, rule.frequency);
          count++;
          generated++;
        }
        if (count > 0) {
          await db.recurringDao.updateNextDate(rule.id, next);
        }
      });
    }
    return generated;
  }
}
