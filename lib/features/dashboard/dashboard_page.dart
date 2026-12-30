import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/catalog.dart';
import '../../core/constants/labels.dart';
import '../../core/theme/context_x.dart';
import '../../core/utils/app_dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/async_value_view.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/stat_card.dart';
import '../../core/widgets/surface_card.dart';
import '../../core/widgets/transaction_tile.dart';
import '../../data/database/app_database.dart';
import '../../data/database/views.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/finance_models.dart';
import '../transactions/transaction_dialog.dart';

/// Pantalla de inicio: resumen del patrimonio, del mes en curso, gráficos,
/// presupuestos, metas y próximos movimientos recurrentes.
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  Future<void> _newTransaction(BuildContext context, WidgetRef ref) async {
    final saved = await showTransactionDialog(context);
    if (saved == true && context.mounted) {
      showAppSnack(context, 'Movimiento guardado correctamente.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencyCode = ref.watch(appSettingsProvider).currencyCode;
    final dashboard = ref.watch(dashboardProvider);
    final now = DateTime.now();

    return PageScaffold(
      title: 'Panel',
      subtitle: 'Resumen de tus finanzas · ${formatMonthYearOf(now)}',
      actions: [
        FilledButton.icon(
          onPressed: () => _newTransaction(context, ref),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Nuevo movimiento'),
        ),
      ],
      child: AsyncValueView<DashboardData>(
        value: dashboard,
        builder: (context, data) =>
            _DashboardContent(data: data, currencyCode: currencyCode),
      ),
    );
  }
}

class _DashboardContent extends ConsumerWidget {
  const _DashboardContent({required this.data, required this.currencyCode});

  final DashboardData data;
  final String currencyCode;

  Future<void> _newTransaction(BuildContext context, WidgetRef ref) async {
    final saved = await showTransactionDialog(context);
    if (saved == true && context.mounted) {
      showAppSnack(context, 'Movimiento guardado correctamente.');
    }
  }

  Future<void> _editTransaction(
    BuildContext context,
    TransactionView view,
  ) async {
    final saved = await showTransactionDialog(context, editing: view);
    if (saved == true && context.mounted) {
      showAppSnack(context, 'Movimiento actualizado.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final change = data.expenseChange;
    final activeAccounts = data.accounts.length;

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
                    title: 'Saldo total',
                    value: formatMoney(
                      data.totalBalanceCents,
                      currencyCode: currencyCode,
                    ),
                    valueCents: data.totalBalanceCents,
                    currencyCode: currencyCode,
                    icon: Icons.account_balance_wallet_rounded,
                    color: colors.primary,
                    subtitle:
                        '$activeAccounts ${activeAccounts == 1 ? 'cuenta activa' : 'cuentas activas'}',
                    subtitleIcon: Icons.account_balance_outlined,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: FadeSlideIn(
                  delay: const Duration(milliseconds: 50),
                  child: StatCard(
                    title: 'Ingresos del mes',
                    value: formatMoney(
                      data.monthIncomeCents,
                      currencyCode: currencyCode,
                    ),
                    valueCents: data.monthIncomeCents,
                    currencyCode: currencyCode,
                    icon: Icons.south_west_rounded,
                    color: FinanceColors.income,
                    subtitle: 'Recibidos en ${formatMonthYear(data.monthKey)}',
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: FadeSlideIn(
                  delay: const Duration(milliseconds: 100),
                  child: StatCard(
                    title: 'Gastos del mes',
                    value: formatMoney(
                      data.monthExpenseCents,
                      currencyCode: currencyCode,
                    ),
                    valueCents: data.monthExpenseCents,
                    currencyCode: currencyCode,
                    icon: Icons.north_east_rounded,
                    color: FinanceColors.expense,
                    subtitle: change == null
                        ? 'Sin gastos el mes anterior'
                        : '${change >= 0 ? '+' : ''}${(change * 100).toStringAsFixed(0)}% frente al mes anterior',
                    subtitleIcon: change == null
                        ? null
                        : (change > 0
                              ? Icons.arrow_upward_rounded
                              : Icons.arrow_downward_rounded),
                    subtitleColor: change == null
                        ? null
                        : (change > 0
                              ? FinanceColors.expense
                              : FinanceColors.income),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: FadeSlideIn(
                  delay: const Duration(milliseconds: 150),
                  child: StatCard(
                    title: 'Ahorro del mes',
                    value: formatMoney(
                      data.monthNetCents,
                      currencyCode: currencyCode,
                      showPlus: true,
                    ),
                    valueCents: data.monthNetCents,
                    currencyCode: currencyCode,
                    showPlus: true,
                    icon: Icons.savings_rounded,
                    color: FinanceColors.transfer,
                    valueColor: data.monthNetCents < 0 ? colors.error : null,
                    subtitle:
                        'Tasa de ahorro: ${data.monthIncomeCents <= 0 ? '—' : '${(data.savingsRate * 100).toStringAsFixed(0)}%'}',
                    subtitleIcon: Icons.percent_rounded,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: FadeSlideIn(
                  delay: const Duration(milliseconds: 200),
                  child: SectionCard(
                    title: 'Flujo de los últimos 6 meses',
                    subtitle: 'Compara tus ingresos y gastos mes a mes',
                    child: IncomeExpenseLineChart(
                      points: data.lastSixMonths,
                      currencyCode: currencyCode,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 2,
                child: FadeSlideIn(
                  delay: const Duration(milliseconds: 250),
                  child: SectionCard(
                    title: 'Gastos por categoría',
                    subtitle: formatMonthYear(data.monthKey),
                    child: CategoryDonut(
                      slices: data.expenseByCategory,
                      currencyCode: currencyCode,
                      emptyMessage: 'Aún no hay gastos este mes',
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: FadeSlideIn(
                  delay: const Duration(milliseconds: 290),
                  child: SectionCard(
                    title: 'Movimientos recientes',
                    trailing: TextButton(
                      onPressed: () => context.go('/transactions'),
                      child: const Text('Ver todos'),
                    ),
                    child: data.recentTransactions.isEmpty
                        ? EmptyState(
                            compact: true,
                            icon: Icons.receipt_long_rounded,
                            title: 'Aún no hay movimientos',
                            message: 'Registra tu primer ingreso o gasto para verlo aquí.',
                            action: FilledButton.tonalIcon(
                              onPressed: () => _newTransaction(context, ref),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Registrar movimiento'),
                            ),
                          )
                        : Column(
                            children: [
                              for (
                                var i = 0;
                                i < data.recentTransactions.length;
                                i++
                              ) ...[
                                if (i > 0) const Divider(height: 1),
                                TransactionTile(
                                  view: data.recentTransactions[i],
                                  currencyCode: currencyCode,
                                  onTap: () => _editTransaction(
                                    context,
                                    data.recentTransactions[i],
                                  ),
                                  onEdit: () => _editTransaction(
                                    context,
                                    data.recentTransactions[i],
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 2,
                child: FadeSlideIn(
                  delay: const Duration(milliseconds: 330),
                  child: SectionCard(
                    title: 'Presupuestos del mes',
                    trailing: TextButton(
                      onPressed: () => context.go('/budgets'),
                      child: const Text('Gestionar'),
                    ),
                    child: data.budgets.isEmpty
                        ? EmptyState(
                            compact: true,
                            icon: Icons.pie_chart_outline_rounded,
                            title: 'Sin presupuestos este mes',
                            message: 'Define límites de gasto por categoría para controlar mejor tu dinero.',
                            action: OutlinedButton(
                              onPressed: () => context.go('/budgets'),
                              child: const Text('Crear presupuesto'),
                            ),
                          )
                        : Column(
                            children: [
                              for (final status in data.budgets.take(4))
                                _BudgetMiniRow(
                                  status: status,
                                  currencyCode: currencyCode,
                                ),
                              if (data.budgets.length > 4)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    'Y ${data.budgets.length - 4} presupuestos más',
                                    style: context.textTheme.bodySmall
                                        ?.copyWith(
                                          color: context.mutedColor,
                                          fontSize: 12.5,
                                        ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: FadeSlideIn(
                  delay: const Duration(milliseconds: 370),
                  child: SectionCard(
                    title: 'Metas de ahorro',
                    trailing: TextButton(
                      onPressed: () => context.go('/goals'),
                      child: const Text('Ver metas'),
                    ),
                    child: data.goals.isEmpty
                        ? EmptyState(
                            compact: true,
                            icon: Icons.savings_outlined,
                            title: 'Aún no tienes metas de ahorro',
                            message: 'Crea una meta, como un fondo de emergencia o un viaje, y registra tus aportes.',
                            action: OutlinedButton(
                              onPressed: () => context.go('/goals'),
                              child: const Text('Crear una meta'),
                            ),
                          )
                        : Column(
                            children: [
                              for (final goal in data.goals.take(3))
                                _GoalMiniRow(
                                  goal: goal,
                                  currencyCode: currencyCode,
                                ),
                            ],
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 2,
                child: FadeSlideIn(
                  delay: const Duration(milliseconds: 410),
                  child: SectionCard(
                    title: 'Próximos recurrentes',
                    trailing: TextButton(
                      onPressed: () => context.go('/recurring'),
                      child: const Text('Ver todas'),
                    ),
                    child: data.upcomingRecurring.isEmpty
                        ? EmptyState(
                            compact: true,
                            icon: Icons.event_repeat_rounded,
                            title: 'Sin movimientos recurrentes',
                            message: 'Automatiza tu salario, el alquiler o tus suscripciones.',
                            action: OutlinedButton(
                              onPressed: () => context.go('/recurring'),
                              child: const Text('Crear regla'),
                            ),
                          )
                        : Column(
                            children: [
                              for (final rule in data.upcomingRecurring.take(4))
                                _RecurringMiniRow(
                                  rule: rule,
                                  currencyCode: currencyCode,
                                ),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BudgetMiniRow extends StatelessWidget {
  const _BudgetMiniRow({required this.status, required this.currencyCode});

  final BudgetStatus status;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final categoryColor = Color(status.category.colorValue);
    final barColor = status.isOverBudget
        ? colors.error
        : status.isNearLimit
        ? FinanceColors.warning
        : categoryColor;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CategoryAvatar(
            icon: iconAt(status.category.iconIndex),
            color: categoryColor,
            size: 34,
          ),
          const SizedBox(width: 10),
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
                        style: context.textTheme.bodyMedium?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${(status.progress * 100).toStringAsFixed(0)}%',
                      style: context.textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: barColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                AnimatedProgressBar(
                  value: status.progressClamped,
                  minHeight: 6,
                  backgroundColor: categoryColor.withValues(alpha: 0.15),
                  color: barColor,
                ),
                const SizedBox(height: 5),
                Text(
                  status.isOverBudget
                      ? 'Excedido por ${formatMoney(-status.remainingCents, currencyCode: currencyCode)} · Límite ${formatMoney(status.limitCents, currencyCode: currencyCode)}'
                      : '${formatMoney(status.spentCents, currencyCode: currencyCode)} de ${formatMoney(status.limitCents, currencyCode: currencyCode)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.bodySmall?.copyWith(
                    color: status.isOverBudget
                        ? colors.error
                        : context.mutedColor,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalMiniRow extends StatelessWidget {
  const _GoalMiniRow({required this.goal, required this.currencyCode});

  final GoalProgress goal;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final color = Color(goal.goal.colorValue);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CategoryAvatar.fromIndex(
            iconIndex: goal.goal.iconIndex,
            colorValue: goal.goal.colorValue,
            size: 36,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        goal.goal.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodyMedium?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (goal.isCompleted)
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 17,
                        color: FinanceColors.income,
                      )
                    else
                      Text(
                        '${(goal.progress * 100).toStringAsFixed(0)}%',
                        style: context.textTheme.bodySmall?.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: context.mutedColor,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                AnimatedProgressBar(
                  value: goal.progressClamped,
                  minHeight: 6,
                  backgroundColor: color.withValues(alpha: 0.15),
                  color: color,
                ),
                const SizedBox(height: 5),
                Text(
                  '${formatMoney(goal.savedCents, currencyCode: currencyCode)} de ${formatMoney(goal.targetCents, currencyCode: currencyCode)}',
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
        ],
      ),
    );
  }
}

class _RecurringMiniRow extends StatelessWidget {
  const _RecurringMiniRow({required this.rule, required this.currencyCode});

  final RecurringRule rule;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final isIncome = rule.type == TransactionType.income;
    final accent = isIncome ? FinanceColors.income : FinanceColors.expense;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CategoryAvatar(icon: rule.type.icon, color: accent, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rule.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${rule.frequency.everyLabel} · ${formatDate(rule.nextDate)}',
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
            formatMoney(
              isIncome ? rule.amountCents : -rule.amountCents,
              currencyCode: currencyCode,
              showPlus: isIncome,
            ),
            style: context.textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}
