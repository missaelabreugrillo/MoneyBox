import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/catalog.dart';
import '../../core/theme/context_x.dart';
import '../../core/utils/app_dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/async_value_view.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/stat_card.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/providers.dart';
import '../../domain/models/finance_models.dart';
import '../../domain/services/report_builder.dart';

/// Informes por periodo: totales, gráfico mensual, reparto por categorías.
class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  ReportPreset _preset = ReportPreset.last6Months;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final range = rangeForPreset(_preset, now);
    final reportAsync = ref.watch(reportProvider(range));
    final currencyCode = ref.watch(appSettingsProvider).currencyCode;
    final lastDay = range.endExclusive.subtract(const Duration(days: 1));

    return PageScaffold(
      title: 'Informes',
      subtitle: 'Analiza tus ingresos y gastos por periodo.',
      actions: [
        Text(
          '${formatDate(range.start)} — ${formatDate(lastDay)}',
          style: context.textTheme.bodySmall?.copyWith(
            color: context.mutedColor,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<ReportPreset>(
              showSelectedIcon: false,
              segments: [
                for (final preset in ReportPreset.values)
                  ButtonSegment(value: preset, label: Text(preset.label)),
              ],
              selected: {_preset},
              onSelectionChanged: (selection) =>
                  setState(() => _preset = selection.first),
            ),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: AsyncValueView<ReportData>(
              value: reportAsync,
              builder: (context, report) {
                if (report.isEmpty) {
                  return SurfaceCard(
                    child: EmptyState(
                      icon: Icons.bar_chart_rounded,
                      title: 'Sin movimientos en este periodo',
                      message:
                          'No hay ingresos ni gastos registrados entre el ${formatDate(range.start)} y el ${formatDate(lastDay)}. Elige otro periodo o registra nuevos movimientos.',
                    ),
                  );
                }

                final netColor = report.netCents < 0
                    ? context.colors.error
                    : const Color(0xFF16A34A);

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
                                title: 'Ingresos totales',
                                value: formatMoney(
                                  report.incomeCents,
                                  currencyCode: currencyCode,
                                ),
                                valueCents: report.incomeCents,
                                currencyCode: currencyCode,
                                icon: Icons.south_west_rounded,
                                color: const Color(0xFF16A34A),
                                subtitle:
                                    'Promedio mensual: ${formatMoney(report.averageMonthlyIncomeCents, currencyCode: currencyCode)}',
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: FadeSlideIn(
                              delay: const Duration(milliseconds: 60),
                              child: StatCard(
                                title: 'Gastos totales',
                                value: formatMoney(
                                  report.expenseCents,
                                  currencyCode: currencyCode,
                                ),
                                valueCents: report.expenseCents,
                                currencyCode: currencyCode,
                                icon: Icons.north_east_rounded,
                                color: const Color(0xFFDC2626),
                                subtitle:
                                    'Promedio mensual: ${formatMoney(report.averageMonthlyExpenseCents, currencyCode: currencyCode)}',
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: FadeSlideIn(
                              delay: const Duration(milliseconds: 120),
                              child: StatCard(
                                title: 'Balance neto',
                                value: formatMoney(
                                  report.netCents,
                                  currencyCode: currencyCode,
                                  showPlus: true,
                                ),
                                valueCents: report.netCents,
                                currencyCode: currencyCode,
                                showPlus: true,
                                icon: Icons.account_balance_wallet_rounded,
                                color: const Color(0xFF2563EB),
                                valueColor: netColor,
                                subtitle: 'Ingresos menos gastos',
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: FadeSlideIn(
                              delay: const Duration(milliseconds: 180),
                              child: StatCard(
                                title: 'Tasa de ahorro',
                                value:
                                    '${(report.savingsRate * 100).toStringAsFixed(1)}%',
                                icon: Icons.percent_rounded,
                                color: context.colors.primary,
                                subtitle:
                                    'Porcentaje de tus ingresos que ahorras',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 220),
                        child: SectionCard(
                          title: 'Ingresos y gastos por mes',
                          subtitle:
                              '${report.transactionCount} ${report.transactionCount == 1 ? 'movimiento registrado' : 'movimientos registrados'} en el periodo',
                          child: MonthlyBarsChart(
                            points: report.monthly,
                            currencyCode: currencyCode,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: FadeSlideIn(
                              delay: const Duration(milliseconds: 260),
                              child: SectionCard(
                                title: 'Gastos por categoría',
                                subtitle:
                                    'Total: ${formatMoney(report.expenseCents, currencyCode: currencyCode)}',
                                child: CategoryDonut(
                                  slices: report.expenseByCategory,
                                  currencyCode: currencyCode,
                                  centerLabel: 'Gastos',
                                  donutSize: 170,
                                  emptyMessage: 'Sin gastos en este periodo',
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: FadeSlideIn(
                              delay: const Duration(milliseconds: 300),
                              child: SectionCard(
                                title: 'Ingresos por categoría',
                                subtitle:
                                    'Total: ${formatMoney(report.incomeCents, currencyCode: currencyCode)}',
                                child: CategoryDonut(
                                  slices: report.incomeByCategory,
                                  currencyCode: currencyCode,
                                  centerLabel: 'Ingresos',
                                  donutSize: 170,
                                  emptyMessage: 'Sin ingresos en este periodo',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (report.expenseByCategory.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 340),
                          child: SectionCard(
                            title: 'Detalle de gastos por categoría',
                            subtitle: 'Todas las categorías ordenadas de mayor a menor gasto',
                            child: Column(
                              children: [
                                for (
                                  var i = 0;
                                  i < report.expenseByCategory.length;
                                  i++
                                ) ...[
                                  if (i > 0) const Divider(height: 1),
                                  _CategoryDetailRow(
                                    slice: report.expenseByCategory[i],
                                    currencyCode: currencyCode,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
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

class _CategoryDetailRow extends StatelessWidget {
  const _CategoryDetailRow({required this.slice, required this.currencyCode});

  final CategorySlice slice;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final color = Color(slice.colorValue);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          CategoryAvatar(icon: iconAt(slice.iconIndex), color: color, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        slice.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodyMedium?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${(slice.share * 100).toStringAsFixed(slice.share >= 0.095 ? 0 : 1)}%',
                      style: context.textTheme.bodySmall?.copyWith(
                        color: context.mutedColor,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                AnimatedProgressBar(
                  value: slice.share,
                  minHeight: 5,
                  borderRadius: BorderRadius.circular(3),
                  backgroundColor: color.withValues(alpha: 0.13),
                  color: color,
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          SizedBox(
            width: 110,
            child: Text(
              formatMoney(slice.amountCents, currencyCode: currencyCode),
              textAlign: TextAlign.right,
              style: context.textTheme.bodyMedium?.copyWith(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
