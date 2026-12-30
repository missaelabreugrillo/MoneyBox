import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/catalog.dart';
import '../../core/theme/context_x.dart';
import '../../core/utils/app_dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/async_value_view.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/month_selector.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/providers.dart';
import '../../domain/models/finance_models.dart';
import 'budget_dialog.dart';

enum _BudgetAction { edit, delete }

/// Página de presupuestos mensuales por categoría de gasto.
class BudgetsPage extends ConsumerStatefulWidget {
  const BudgetsPage({super.key});

  @override
  ConsumerState<BudgetsPage> createState() => _BudgetsPageState();
}

class _BudgetsPageState extends ConsumerState<BudgetsPage> {
  late MonthKey _month;

  @override
  void initState() {
    super.initState();
    _month = monthKeyOf(DateTime.now());
  }

  Future<void> _newBudget() async {
    final saved = await showBudgetDialog(context, month: _month);
    if (saved == true && mounted) {
      showAppSnack(context, 'Presupuesto creado correctamente.');
    }
  }

  Future<void> _editBudget(BudgetStatus status) async {
    final saved = await showBudgetDialog(
      context,
      month: _month,
      editing: status,
    );
    if (saved == true && mounted) {
      showAppSnack(context, 'Presupuesto actualizado.');
    }
  }

  Future<void> _deleteBudget(BudgetStatus status) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '¿Eliminar presupuesto?',
      message:
          'Se eliminará el presupuesto de "${status.category.name}" para ${formatMonthYear(_month)}. Los movimientos ya registrados no se verán afectados.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(databaseProvider)
          .budgetsDao
          .deleteBudget(status.budget.id);
      if (mounted) showAppSnack(context, 'Presupuesto eliminado.');
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _copyFromPrevious(List<BudgetStatus> current) async {
    final previous = shiftMonth(_month, -1);
    final dao = ref.read(databaseProvider).budgetsDao;
    final source = await dao.getForMonth(previous.year, previous.month);
    if (!mounted) return;
    if (source.isEmpty) {
      showAppSnack(
        context,
        'No hay presupuestos en ${formatMonthYear(previous)} para copiar.',
        isError: true,
      );
      return;
    }
    if (current.isNotEmpty) {
      final confirmed = await showConfirmDialog(
        context,
        title: '¿Copiar presupuestos?',
        message:
            'Se copiarán los ${source.length} presupuestos de ${formatMonthYear(previous)} en ${formatMonthYear(_month)}. Si alguna categoría ya tiene presupuesto este mes, se actualizará su límite.',
        confirmLabel: 'Copiar',
      );
      if (confirmed != true) return;
    }
    try {
      final count = await dao.copyBudgets(
        fromYear: previous.year,
        fromMonth: previous.month,
        toYear: _month.year,
        toMonth: _month.month,
      );
      if (mounted) {
        showAppSnack(
          context,
          count == 1
              ? 'Se copió 1 presupuesto de ${formatMonthYear(previous)}.'
              : 'Se copiaron $count presupuestos de ${formatMonthYear(previous)}.',
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusesAsync = ref.watch(budgetStatusesProvider(_month));
    final currencyCode = ref.watch(appSettingsProvider).currencyCode;

    return PageScaffold(
      title: 'Presupuestos',
      subtitle: 'Define límites mensuales de gasto por categoría y compáralos con lo que gastas.',
      actions: [
        OutlinedButton.icon(
          onPressed: () {
            final statuses = statusesAsync.value ?? const <BudgetStatus>[];
            _copyFromPrevious(statuses);
          },
          icon: const Icon(Icons.copy_all_rounded, size: 17),
          label: const Text('Copiar mes anterior'),
        ),
        FilledButton.icon(
          onPressed: _newBudget,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Nuevo presupuesto'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              MonthSelector(
                month: _month,
                onChanged: (month) => setState(() => _month = month),
              ),
              const SizedBox(width: 12),
              if (_month != monthKeyOf(DateTime.now()))
                TextButton(
                  onPressed: () =>
                      setState(() => _month = monthKeyOf(DateTime.now())),
                  child: const Text('Volver al mes actual'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: AsyncValueView<List<BudgetStatus>>(
              value: statusesAsync,
              builder: (context, statuses) {
                if (statuses.isEmpty) {
                  return SurfaceCard(
                    child: EmptyState(
                      icon: Icons.pie_chart_outline_rounded,
                      title: 'Sin presupuestos para ${formatMonthYear(_month)}',
                      message: 'Crea un presupuesto para una categoría de gasto y te avisaremos cuando estés cerca del límite.',
                      action: FilledButton.icon(
                        onPressed: _newBudget,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Crear presupuesto'),
                      ),
                    ),
                  );
                }

                final totalLimit = statuses.fold<int>(
                  0,
                  (sum, status) => sum + status.limitCents,
                );
                final totalSpent = statuses.fold<int>(
                  0,
                  (sum, status) => sum + status.spentCents,
                );

                return ListView(
                  padding: const EdgeInsets.only(bottom: 28),
                  children: [
                    FadeSlideIn(
                      child: _BudgetSummary(
                        totalLimitCents: totalLimit,
                        totalSpentCents: totalSpent,
                        currencyCode: currencyCode,
                      ),
                    ),
                    const SizedBox(height: 16),
                    for (var i = 0; i < statuses.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      FadeSlideIn(
                        key: ValueKey('budget_${statuses[i].budget.id}'),
                        delay: Duration(milliseconds: 40 * (i < 8 ? i : 8)),
                        child: _BudgetCard(
                          status: statuses[i],
                          currencyCode: currencyCode,
                          onEdit: () => _editBudget(statuses[i]),
                          onDelete: () => _deleteBudget(statuses[i]),
                          onAction: (action) {
                            switch (action) {
                              case _BudgetAction.edit:
                                _editBudget(statuses[i]);
                              case _BudgetAction.delete:
                                _deleteBudget(statuses[i]);
                            }
                          },
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetSummary extends StatelessWidget {
  const _BudgetSummary({
    required this.totalLimitCents,
    required this.totalSpentCents,
    required this.currencyCode,
  });

  final int totalLimitCents;
  final int totalSpentCents;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final remaining = totalLimitCents - totalSpentCents;
    final progress = totalLimitCents <= 0
        ? 0.0
        : totalSpentCents / totalLimitCents;
    final barColor = progress > 1
        ? colors.error
        : progress >= 0.8
        ? FinanceColors.warning
        : colors.primary;

    return SurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _SummaryValue(
                  label: 'Presupuestado',
                  value: formatMoney(
                    totalLimitCents,
                    currencyCode: currencyCode,
                  ),
                ),
              ),
              Expanded(
                child: _SummaryValue(
                  label: 'Gastado',
                  value: formatMoney(
                    totalSpentCents,
                    currencyCode: currencyCode,
                  ),
                  color: FinanceColors.expense,
                ),
              ),
              Expanded(
                child: _SummaryValue(
                  label: remaining >= 0 ? 'Disponible' : 'Excedido',
                  value: formatMoney(
                    remaining >= 0 ? remaining : -remaining,
                    currencyCode: currencyCode,
                  ),
                  color: remaining < 0 ? colors.error : FinanceColors.income,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${(progress * 100).toStringAsFixed(0)}%',
                    style: context.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 22,
                      color: barColor,
                    ),
                  ),
                  Text(
                    'consumido',
                    style: context.textTheme.bodySmall?.copyWith(
                      color: context.mutedColor,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          AnimatedProgressBar(
            value: progress,
            minHeight: 8,
            borderRadius: BorderRadius.circular(5),
            backgroundColor: context.subtleFill,
            color: barColor,
          ),
        ],
      ),
    );
  }
}

class _SummaryValue extends StatelessWidget {
  const _SummaryValue({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.textTheme.bodySmall?.copyWith(
            color: context.mutedColor,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 17,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.status,
    required this.currencyCode,
    required this.onEdit,
    required this.onDelete,
    required this.onAction,
  });

  final BudgetStatus status;
  final String currencyCode;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<_BudgetAction> onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final categoryColor = Color(status.category.colorValue);
    final barColor = status.isOverBudget
        ? colors.error
        : status.isNearLimit
        ? FinanceColors.warning
        : categoryColor;
    final percent = (status.progress * 100).toStringAsFixed(0);

    return SurfaceCard(
      hoverable: true,
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 8, 16),
          child: Row(
            children: [
              CategoryAvatar(
                icon: iconAt(status.category.iconIndex),
                color: categoryColor,
                size: 42,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            status.category.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (status.isOverBudget)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.error.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Excedido',
                              style: TextStyle(
                                color: colors.error,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        else if (status.isNearLimit)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: FinanceColors.warning.withValues(
                                alpha: 0.14,
                              ),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'Cerca del límite',
                              style: TextStyle(
                                color: FinanceColors.warning,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        Text(
                          '$percent%',
                          style: context.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: barColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    AnimatedProgressBar(
                      value: status.progressClamped,
                      minHeight: 7,
                      backgroundColor: categoryColor.withValues(alpha: 0.14),
                      color: barColor,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${formatMoney(status.spentCents, currencyCode: currencyCode)} de ${formatMoney(status.limitCents, currencyCode: currencyCode)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.bodySmall?.copyWith(
                              color: context.mutedColor,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          status.isOverBudget
                              ? 'Excedido por ${formatMoney(-status.remainingCents, currencyCode: currencyCode)}'
                              : 'Quedan ${formatMoney(status.remainingCents, currencyCode: currencyCode)}',
                          style: context.textTheme.bodySmall?.copyWith(
                            color: status.isOverBudget
                                ? colors.error
                                : colors.onSurface,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<_BudgetAction>(
                tooltip: 'Opciones',
                icon: Icon(
                  Icons.more_vert_rounded,
                  color: context.mutedColor,
                  size: 20,
                ),
                onSelected: onAction,
                itemBuilder: (menuContext) => [
                  const PopupMenuItem(
                    value: _BudgetAction.edit,
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('Editar límite', style: TextStyle(fontSize: 13.5)),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: _BudgetAction.delete,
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
        ),
      ),
    );
  }
}
