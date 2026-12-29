import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/context_x.dart';
import '../../core/utils/app_dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/form_dialog.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import 'contribution_dialog.dart';

/// Abre el historial de aportes de una meta.
Future<void> showGoalContributionsDialog(
  BuildContext context, {
  required int goalId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => GoalContributionsDialog(goalId: goalId),
  );
}

class GoalContributionsDialog extends ConsumerWidget {
  const GoalContributionsDialog({super.key, required this.goalId});

  final int goalId;

  Future<void> _add(BuildContext context, WidgetRef ref, SavingsGoal goal) async {
    final saved = await showContributionDialog(context, goal: goal);
    if (saved == true && context.mounted) {
      showAppSnack(context, 'Aporte registrado correctamente.');
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    GoalContribution contribution,
    String currencyCode,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '¿Eliminar aporte?',
      message:
          'Se eliminará el aporte de ${formatMoney(contribution.amountCents, currencyCode: currencyCode)} del ${formatDate(contribution.date)}.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (confirmed != true) return;
    try {
      await ref.read(databaseProvider).goalsDao.deleteContribution(contribution.id);
      if (context.mounted) showAppSnack(context, 'Aporte eliminado.');
    } catch (error) {
      if (context.mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencyCode = ref.watch(appSettingsProvider).currencyCode;
    final goals = ref.watch(goalsProvider).value ?? const <SavingsGoal>[];
    final allContributions =
        ref.watch(contributionsProvider).value ?? const <GoalContribution>[];

    SavingsGoal? goal;
    for (final item in goals) {
      if (item.id == goalId) {
        goal = item;
        break;
      }
    }

    if (goal == null) {
      return FormDialog(
        title: 'Historial de aportes',
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
        ],
        child: const Text('La meta ya no existe.'),
      );
    }

    final contributions = [
      for (final item in allContributions)
        if (item.goalId == goalId) item,
    ];
    final savedCents = contributions.fold<int>(0, (sum, item) => sum + item.amountCents);
    final progress = goal.targetCents <= 0
        ? 0.0
        : (savedCents / goal.targetCents).clamp(0.0, 1.0);
    final color = Color(goal.colorValue);

    return FormDialog(
      title: 'Historial de aportes',
      subtitle: goal.name,
      maxWidth: 540,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        FilledButton.icon(
          onPressed: () => _add(context, ref, goal!),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Añadir aporte'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.subtleFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${formatMoney(savedCents, currencyCode: currencyCode)} ahorrados',
                        style: context.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    Text(
                      'Meta: ${formatMoney(goal.targetCents, currencyCode: currencyCode)}',
                      style: context.textTheme.bodySmall?.copyWith(
                        color: context.mutedColor,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                    backgroundColor: color.withValues(alpha: 0.14),
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (contributions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Column(
                children: [
                  Icon(Icons.savings_outlined, size: 34, color: context.mutedColor),
                  const SizedBox(height: 8),
                  Text(
                    'Aún no hay aportes registrados para esta meta.',
                    textAlign: TextAlign.center,
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: context.mutedColor,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: contributions.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final item = contributions[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.savings_rounded, size: 17, color: color),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                formatDate(item.date),
                                style: context.textTheme.bodyMedium?.copyWith(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (item.note.trim().isNotEmpty)
                                Text(
                                  item.note.trim(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textTheme.bodySmall?.copyWith(
                                    color: context.mutedColor,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '+${formatMoney(item.amountCents, currencyCode: currencyCode)}',
                          style: context.textTheme.bodyMedium?.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF16A34A),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Eliminar aporte',
                          iconSize: 18,
                          color: context.colors.error,
                          onPressed: () =>
                              _delete(context, ref, item, currencyCode),
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
