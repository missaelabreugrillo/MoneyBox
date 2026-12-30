import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/context_x.dart';
import '../../core/utils/app_dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/async_value_view.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/stat_card.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/providers.dart';
import '../../domain/models/finance_models.dart';
import 'contribution_dialog.dart';
import 'goal_contributions_dialog.dart';
import 'goal_dialog.dart';

enum _GoalAction { edit, delete }

/// Página de metas de ahorro con su progreso y aportes.
class GoalsPage extends ConsumerWidget {
  const GoalsPage({super.key});

  Future<void> _newGoal(BuildContext context, WidgetRef ref) async {
    final saved = await showGoalDialog(context);
    if (saved == true && context.mounted) {
      showAppSnack(context, 'Meta de ahorro creada correctamente.');
    }
  }

  Future<void> _editGoal(
    BuildContext context,
    WidgetRef ref,
    GoalProgress progress,
  ) async {
    final saved = await showGoalDialog(context, editing: progress.goal);
    if (saved == true && context.mounted) {
      showAppSnack(context, 'Meta actualizada.');
    }
  }

  Future<void> _deleteGoal(
    BuildContext context,
    WidgetRef ref,
    GoalProgress progress,
  ) async {
    final count = progress.contributions.length;
    final confirmed = await showConfirmDialog(
      context,
      title: '¿Eliminar meta de ahorro?',
      message:
          'Se eliminará la meta "${progress.goal.name}" y sus $count ${count == 1 ? 'aporte registrado' : 'aportes registrados'} (${formatMoney(progress.savedCents, currencyCode: ref.read(appSettingsProvider).currencyCode)}). Esta acción no se puede deshacer.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (confirmed != true) return;
    try {
      await ref.read(databaseProvider).goalsDao.deleteGoal(progress.goal.id);
      if (context.mounted) showAppSnack(context, 'Meta eliminada.');
    } catch (error) {
      if (context.mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _addContribution(
    BuildContext context,
    WidgetRef ref,
    GoalProgress progress,
  ) async {
    final saved = await showContributionDialog(context, goal: progress.goal);
    if (saved == true && context.mounted) {
      showAppSnack(context, 'Aporte registrado correctamente.');
    }
  }

  Future<void> _openHistory(BuildContext context, GoalProgress progress) async {
    await showGoalContributionsDialog(context, goalId: progress.goal.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalsAsync = ref.watch(goalsProgressProvider);
    final currencyCode = ref.watch(appSettingsProvider).currencyCode;

    return PageScaffold(
      title: 'Metas de ahorro',
      subtitle: 'Define tus objetivos, registra aportes y sigue tu progreso.',
      actions: [
        FilledButton.icon(
          onPressed: () => _newGoal(context, ref),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Nueva meta'),
        ),
      ],
      child: AsyncValueView<List<GoalProgress>>(
        value: goalsAsync,
        builder: (context, goals) {
          final now = DateTime.now();
          final active = [
            for (final goal in goals)
              if (!goal.isCompleted) goal,
          ];
          final completed = [
            for (final goal in goals)
              if (goal.isCompleted) goal,
          ];
          final totalSaved = goals.fold<int>(
            0,
            (sum, goal) => sum + goal.savedCents,
          );
          final totalTarget = goals.fold<int>(
            0,
            (sum, goal) => sum + goal.targetCents,
          );
          final overall = totalTarget <= 0 ? 0.0 : totalSaved / totalTarget;

          return SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: FadeSlideIn(
                        child: StatCard(
                          title: 'Metas activas',
                          value: '${active.length}',
                          icon: Icons.flag_rounded,
                          color: context.colors.primary,
                          subtitle:
                              '${completed.length} ${completed.length == 1 ? 'meta completada' : 'metas completadas'}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: FadeSlideIn(
                        delay: const Duration(milliseconds: 60),
                        child: StatCard(
                          title: 'Total ahorrado',
                          value: formatMoney(
                            totalSaved,
                            currencyCode: currencyCode,
                          ),
                          valueCents: totalSaved,
                          currencyCode: currencyCode,
                          icon: Icons.savings_rounded,
                          color: const Color(0xFF16A34A),
                          subtitle: 'Suma de todos tus aportes',
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: FadeSlideIn(
                        delay: const Duration(milliseconds: 120),
                        child: StatCard(
                          title: 'Objetivo total',
                          value: formatMoney(
                            totalTarget,
                            currencyCode: currencyCode,
                          ),
                          valueCents: totalTarget,
                          currencyCode: currencyCode,
                          icon: Icons.track_changes_rounded,
                          color: const Color(0xFF2563EB),
                          subtitle:
                              'Progreso global: ${(overall.clamp(0.0, 9.99) * 100).toStringAsFixed(0)}%',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                if (goals.isEmpty)
                  SurfaceCard(
                    child: EmptyState(
                      icon: Icons.savings_outlined,
                      title: 'Aún no tienes metas de ahorro',
                      message: 'Crea una meta, define cuánto quieres ahorrar y registra tus aportes para ver tu avance.',
                      action: FilledButton.icon(
                        onPressed: () => _newGoal(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Crear mi primera meta'),
                      ),
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const spacing = 16.0;
                      final columns = constraints.maxWidth >= 820 ? 2 : 1;
                      final cardWidth =
                          (constraints.maxWidth - spacing * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (var i = 0; i < goals.length; i++)
                            SizedBox(
                              width: cardWidth,
                              child: FadeSlideIn(
                                key: ValueKey('goal_${goals[i].goal.id}'),
                                delay: Duration(
                                  milliseconds: 45 * (i < 8 ? i : 8),
                                ),
                                child: _GoalCard(
                                  progress: goals[i],
                                  currencyCode: currencyCode,
                                  now: now,
                                  onAdd: () =>
                                      _addContribution(context, ref, goals[i]),
                                  onHistory: () =>
                                      _openHistory(context, goals[i]),
                                  onAction: (action) {
                                    switch (action) {
                                      case _GoalAction.edit:
                                        _editGoal(context, ref, goals[i]);
                                      case _GoalAction.delete:
                                        _deleteGoal(context, ref, goals[i]);
                                    }
                                  },
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.progress,
    required this.currencyCode,
    required this.now,
    required this.onAdd,
    required this.onHistory,
    required this.onAction,
  });

  final GoalProgress progress;
  final String currencyCode;
  final DateTime now;
  final VoidCallback onAdd;
  final VoidCallback onHistory;
  final ValueChanged<_GoalAction> onAction;

  String _deadlineLabel(BuildContext context) {
    if (progress.isCompleted) return 'Meta completada';
    final deadline = progress.goal.deadline;
    if (deadline == null) return 'Sin fecha límite';
    final days = progress.daysLeft(now) ?? 0;
    if (days < 0) {
      return 'Fecha límite vencida (${formatDate(deadline)})';
    }
    if (days == 0) return 'Vence hoy';
    if (days == 1) return 'Queda 1 día · ${formatDate(deadline)}';
    return 'Quedan $days días · ${formatDate(deadline)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = Color(progress.goal.colorValue);
    final percent = (progress.progress * 100).toStringAsFixed(0);
    final deadline = progress.goal.deadline;
    final daysLeft = progress.isCompleted ? null : progress.daysLeft(now);
    final deadlineColor = progress.isCompleted
        ? const Color(0xFF16A34A)
        : (deadline != null && (daysLeft ?? 0) < 0
              ? colors.error
              : context.mutedColor);

    return SurfaceCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CategoryAvatar.fromIndex(
                  iconIndex: progress.goal.iconIndex,
                  colorValue: progress.goal.colorValue,
                  size: 44,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          progress.goal.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 15.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          progress.isCompleted
                              ? '¡Objetivo alcanzado!'
                              : (deadline == null
                                    ? 'Sin fecha límite'
                                    : 'Meta para ${formatDate(deadline)}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.bodySmall?.copyWith(
                            color: context.mutedColor,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                PopupMenuButton<_GoalAction>(
                  tooltip: 'Opciones',
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: context.mutedColor,
                    size: 20,
                  ),
                  onSelected: onAction,
                  itemBuilder: (menuContext) => [
                    const PopupMenuItem(
                      value: _GoalAction.edit,
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, size: 18),
                          SizedBox(width: 10),
                          Text('Editar meta', style: TextStyle(fontSize: 13.5)),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: _GoalAction.delete,
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: menuContext.colors.error,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Eliminar',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: menuContext.colors.error,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${formatMoney(progress.savedCents, currencyCode: currencyCode)} de ${formatMoney(progress.targetCents, currencyCode: currencyCode)}',
                            style: context.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 17,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '$percent%',
                          style: TextStyle(
                            color: context.isDark
                                ? Color.lerp(color, Colors.white, 0.45)
                                : color,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AnimatedProgressBar(
                    value: progress.progressClamped,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(5),
                    backgroundColor: color.withValues(alpha: 0.14),
                    color: color,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.event_outlined,
                        size: 14,
                        color: deadlineColor,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          _deadlineLabel(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.bodySmall?.copyWith(
                            color: deadlineColor,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (!progress.isCompleted) ...[
                        const SizedBox(width: 8),
                        Text(
                          'Faltan ${formatMoney(progress.remainingCents, currencyCode: currencyCode)}',
                          style: context.textTheme.bodySmall?.copyWith(
                            color: context.mutedColor,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: onAdd,
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: const Text('Aportar'),
                      ),
                      const SizedBox(width: 6),
                      TextButton.icon(
                        onPressed: onHistory,
                        icon: const Icon(Icons.history_rounded, size: 17),
                        label: Text(
                          'Historial (${progress.contributions.length})',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
