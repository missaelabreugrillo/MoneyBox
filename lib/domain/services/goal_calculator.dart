import '../../data/database/app_database.dart';
import '../models/finance_models.dart';

/// Agrupa los aportes por meta y calcula el progreso de cada una.
abstract final class GoalCalculator {
  static List<GoalProgress> progress({
    required List<SavingsGoal> goals,
    required List<GoalContribution> contributions,
  }) {
    final grouped = <int, List<GoalContribution>>{};
    for (final contribution in contributions) {
      grouped.putIfAbsent(contribution.goalId, () => []).add(contribution);
    }
    final result = goals.map((goal) {
      final items = grouped[goal.id] ?? const <GoalContribution>[];
      final saved = items.fold<int>(0, (sum, item) => sum + item.amountCents);
      return GoalProgress(goal: goal, savedCents: saved, contributions: items);
    }).toList();

    // Primero las metas en curso (más cerca del objetivo antes) y al final las
    // completadas.
    result.sort((a, b) {
      if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
      return b.progress.compareTo(a.progress);
    });
    return result;
  }
}
