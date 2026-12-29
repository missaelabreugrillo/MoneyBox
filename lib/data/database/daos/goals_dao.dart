import 'package:drift/drift.dart';

import '../../../core/utils/app_dates.dart';
import '../../../domain/exceptions.dart';
import '../app_database.dart';
import '../tables.dart';

part 'goals_dao.g.dart';

@DriftAccessor(tables: [SavingsGoals, GoalContributions])
class GoalsDao extends DatabaseAccessor<AppDatabase> with _$GoalsDaoMixin {
  GoalsDao(super.db);

  Stream<List<SavingsGoal>> watchGoals() {
    return (select(savingsGoals)
          ..orderBy([
            (t) => OrderingTerm.desc(t.createdAt),
            (t) => OrderingTerm.desc(t.id),
          ]))
        .watch();
  }

  Stream<List<GoalContribution>> watchContributions() {
    return (select(goalContributions)
          ..orderBy([
            (t) => OrderingTerm.desc(t.date),
            (t) => OrderingTerm.desc(t.id),
          ]))
        .watch();
  }

  Future<int> createGoal({
    required String name,
    required int targetCents,
    DateTime? deadline,
    required int colorValue,
    required int iconIndex,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('El nombre de la meta es obligatorio.');
    }
    if (targetCents <= 0) {
      throw const ValidationException('El importe objetivo debe ser mayor que cero.');
    }
    return into(savingsGoals).insert(
      SavingsGoalsCompanion.insert(
        name: trimmed,
        targetCents: targetCents,
        deadline: Value(deadline == null ? null : dateOnly(deadline)),
        colorValue: Value(colorValue),
        iconIndex: Value(iconIndex),
      ),
    );
  }

  Future<void> updateGoal({
    required int id,
    required String name,
    required int targetCents,
    DateTime? deadline,
    required int colorValue,
    required int iconIndex,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('El nombre de la meta es obligatorio.');
    }
    if (targetCents <= 0) {
      throw const ValidationException('El importe objetivo debe ser mayor que cero.');
    }
    final affected = await (update(savingsGoals)..where((t) => t.id.equals(id))).write(
      SavingsGoalsCompanion(
        name: Value(trimmed),
        targetCents: Value(targetCents),
        deadline: Value(deadline == null ? null : dateOnly(deadline)),
        colorValue: Value(colorValue),
        iconIndex: Value(iconIndex),
      ),
    );
    if (affected == 0) {
      throw const ValidationException('La meta ya no existe.');
    }
  }

  Future<void> deleteGoal(int id) async {
    await transaction(() async {
      await (delete(goalContributions)..where((t) => t.goalId.equals(id))).go();
      await (delete(savingsGoals)..where((t) => t.id.equals(id))).go();
    });
  }

  Future<int> addContribution({
    required int goalId,
    required int amountCents,
    required DateTime date,
    String note = '',
  }) async {
    if (amountCents <= 0) {
      throw const ValidationException('El aporte debe ser mayor que cero.');
    }
    return into(goalContributions).insert(
      GoalContributionsCompanion.insert(
        goalId: goalId,
        amountCents: amountCents,
        date: dateOnly(date),
        note: Value(note.trim()),
      ),
    );
  }

  Future<void> deleteContribution(int id) {
    return (delete(goalContributions)..where((t) => t.id.equals(id))).go();
  }
}
