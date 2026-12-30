import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/finance_models.dart';
import '../constants/catalog.dart';
import '../theme/context_x.dart';
import '../utils/app_dates.dart';
import '../utils/money.dart';
import 'motion.dart';

/// Calcula un intervalo "redondo" (1, 2, 2.5, 5, 10...) para el eje vertical.
double _niceInterval(double maxValue) {
  if (maxValue <= 0) return 25;
  final raw = maxValue / 4;
  final exponent = (math.log(raw) / math.ln10).floor();
  final magnitude = math.pow(10, exponent).toDouble();
  final normalized = raw / magnitude;
  final double step;
  if (normalized <= 1) {
    step = 1;
  } else if (normalized <= 2) {
    step = 2;
  } else if (normalized <= 2.5) {
    step = 2.5;
  } else if (normalized <= 5) {
    step = 5;
  } else {
    step = 10;
  }
  return step * magnitude;
}

({double top, double interval}) _axisScale(int maxCents) {
  if (maxCents <= 0) return (top: 100, interval: 25);
  final withMargin = (maxCents / 100) * 1.1;
  final interval = _niceInterval(withMargin);
  final top = (withMargin / interval).ceil() * interval;
  return (top: top <= 0 ? interval : top, interval: interval);
}

int _maxCents(List<MonthlyPoint> points) {
  var result = 0;
  for (final point in points) {
    result = math.max(result, math.max(point.incomeCents, point.expenseCents));
  }
  return result;
}

/// Punto de color + texto para las leyendas de los gráficos.
class ChartLegendDot extends StatelessWidget {
  const ChartLegendDot({super.key, required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: context.textTheme.bodySmall?.copyWith(
            color: context.mutedColor,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

/// Gráfico de líneas con la evolución mensual de ingresos y gastos.
class IncomeExpenseLineChart extends StatelessWidget {
  const IncomeExpenseLineChart({
    super.key,
    required this.points,
    required this.currencyCode,
    this.height = 230,
  });

  final List<MonthlyPoint> points;
  final String currencyCode;
  final double height;

  @override
  Widget build(BuildContext context) {
    final labelStyle = TextStyle(
      fontSize: 11,
      color: context.mutedColor,
      fontWeight: FontWeight.w500,
    );
    final scale = _axisScale(_maxCents(points));

    LineChartBarData bar(List<int> values, Color color, {bool fill = false}) {
      return LineChartBarData(
        spots: [
          for (var i = 0; i < values.length; i++)
            FlSpot(i.toDouble(), values[i] / 100),
        ],
        isCurved: true,
        curveSmoothness: 0.3,
        preventCurveOverShooting: true,
        barWidth: 3,
        isStrokeCapRound: true,
        gradient: LinearGradient(
          colors: [color, Color.lerp(color, Colors.white, 0.25) ?? color],
        ),
        dotData: FlDotData(
          show: points.length <= 8,
          getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
            radius: 3.2,
            color: color,
            strokeWidth: 2,
            strokeColor: context.cardColor,
          ),
        ),
        belowBarData: BarAreaData(
          show: fill,
          color: color.withValues(alpha: 0.08),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            ChartLegendDot(color: FinanceColors.income, label: 'Ingresos'),
            SizedBox(width: 16),
            ChartLegendDot(color: FinanceColors.expense, label: 'Gastos'),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: height,
          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: points.length <= 1 ? 1 : (points.length - 1).toDouble(),
              minY: 0,
              maxY: scale.top,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: scale.interval,
                getDrawingHorizontalLine: (value) =>
                    FlLine(color: context.borderColor, strokeWidth: 1),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 54,
                    interval: scale.interval,
                    getTitlesWidget: (value, meta) {
                      if (value == meta.max) return const SizedBox.shrink();
                      return SideTitleWidget(
                        meta: meta,
                        space: 8,
                        child: Text(
                          formatMoneyCompact(
                            (value * 100).round(),
                            currencyCode: currencyCode,
                          ),
                          style: labelStyle,
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    interval: 1,
                    getTitlesWidget: (value, meta) {
                      final index = value.round();
                      if ((value - index).abs() > 0.01 ||
                          index < 0 ||
                          index >= points.length) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        space: 8,
                        child: Text(
                          kMonthShortNames[points[index].month.month - 1],
                          style: labelStyle,
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  tooltipBorderRadius: BorderRadius.circular(10),
                  maxContentWidth: 170,
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipColor: (_) => const Color(0xFF0F172A),
                  getTooltipItems: (spots) => [
                    for (final spot in spots)
                      LineTooltipItem(
                        '${spot.barIndex == 0 ? 'Ingresos' : 'Gastos'}\n',
                        TextStyle(
                          color: spot.barIndex == 0
                              ? const Color(0xFF86EFAC)
                              : const Color(0xFFFCA5A5),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                        children: [
                          TextSpan(
                            text: formatMoney(
                              (spot.y * 100).round(),
                              currencyCode: currencyCode,
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              lineBarsData: [
                bar(
                  [for (final point in points) point.incomeCents],
                  FinanceColors.income,
                  fill: true,
                ),
                bar([
                  for (final point in points) point.expenseCents,
                ], FinanceColors.expense),
              ],
            ),
            duration: AppMotion.slow,
            curve: AppMotion.curve,
          ),
        ),
      ],
    );
  }
}

/// Gráfico de barras agrupadas (ingresos y gastos por mes) para informes.
class MonthlyBarsChart extends StatelessWidget {
  const MonthlyBarsChart({
    super.key,
    required this.points,
    required this.currencyCode,
    this.height = 260,
  });

  final List<MonthlyPoint> points;
  final String currencyCode;
  final double height;

  @override
  Widget build(BuildContext context) {
    final labelStyle = TextStyle(
      fontSize: 11,
      color: context.mutedColor,
      fontWeight: FontWeight.w500,
    );
    final scale = _axisScale(_maxCents(points));
    final labelStep = points.length > 8 ? 2 : 1;
    final barWidth = points.length > 8 ? 7.0 : 11.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            ChartLegendDot(color: FinanceColors.income, label: 'Ingresos'),
            SizedBox(width: 16),
            ChartLegendDot(color: FinanceColors.expense, label: 'Gastos'),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: height,
          child: BarChart(
            BarChartData(
              alignment: BarChartAlignment.spaceAround,
              minY: 0,
              maxY: scale.top,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: scale.interval,
                getDrawingHorizontalLine: (value) =>
                    FlLine(color: context.borderColor, strokeWidth: 1),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 54,
                    interval: scale.interval,
                    getTitlesWidget: (value, meta) {
                      if (value == meta.max) return const SizedBox.shrink();
                      return SideTitleWidget(
                        meta: meta,
                        space: 8,
                        child: Text(
                          formatMoneyCompact(
                            (value * 100).round(),
                            currencyCode: currencyCode,
                          ),
                          style: labelStyle,
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    interval: 1,
                    getTitlesWidget: (value, meta) {
                      final index = value.round();
                      if ((value - index).abs() > 0.01 ||
                          index < 0 ||
                          index >= points.length ||
                          index % labelStep != 0) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        space: 8,
                        child: Text(
                          kMonthShortNames[points[index].month.month - 1],
                          style: labelStyle,
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  tooltipBorderRadius: BorderRadius.circular(10),
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipColor: (_) => const Color(0xFF0F172A),
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    final isIncome = rodIndex == 0;
                    return BarTooltipItem(
                      '${isIncome ? 'Ingresos' : 'Gastos'}\n',
                      TextStyle(
                        color: isIncome
                            ? const Color(0xFF86EFAC)
                            : const Color(0xFFFCA5A5),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                      children: [
                        TextSpan(
                          text: formatMoney(
                            (rod.toY * 100).round(),
                            currencyCode: currencyCode,
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              barGroups: [
                for (var i = 0; i < points.length; i++)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 5,
                    barRods: [
                      BarChartRodData(
                        toY: points[i].incomeCents / 100,
                        color: FinanceColors.income,
                        width: barWidth,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                      BarChartRodData(
                        toY: points[i].expenseCents / 100,
                        color: FinanceColors.expense,
                        width: barWidth,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            duration: AppMotion.slow,
            curve: AppMotion.curve,
          ),
        ),
      ],
    );
  }
}

/// Agrupa las porciones más pequeñas en una sola llamada "Otros".
List<CategorySlice> groupSlices(List<CategorySlice> slices, {int max = 5}) {
  if (slices.length <= max) return slices;
  final keep = slices.take(max - 1).toList();
  final rest = slices.skip(max - 1).toList();
  final amount = rest.fold<int>(0, (sum, slice) => sum + slice.amountCents);
  final share = rest.fold<double>(0, (sum, slice) => sum + slice.share);
  return [
    ...keep,
    CategorySlice(
      categoryId: null,
      name: 'Otros',
      colorValue: 0xFF94A3B8,
      iconIndex: iconIndexFor('more'),
      amountCents: amount,
      share: share,
    ),
  ];
}

/// Gráfico de anillo con leyenda (nombre, porcentaje e importe).
class CategoryDonut extends StatelessWidget {
  const CategoryDonut({
    super.key,
    required this.slices,
    required this.currencyCode,
    this.centerLabel = 'Gastos',
    this.donutSize = 180,
    this.emptyMessage = 'Sin datos en este periodo',
  });

  final List<CategorySlice> slices;
  final String currencyCode;
  final String centerLabel;
  final double donutSize;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    if (slices.isEmpty) {
      return SizedBox(
        height: donutSize,
        child: Center(
          child: Text(
            emptyMessage,
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.mutedColor,
              fontSize: 13.5,
            ),
          ),
        ),
      );
    }

    final visible = groupSlices(slices, max: 5);
    final total = slices.fold<int>(0, (sum, slice) => sum + slice.amountCents);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: donutSize,
          height: donutSize,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: donutSize * 0.3,
                  startDegreeOffset: -90,
                  pieTouchData: PieTouchData(enabled: false),
                  sections: [
                    for (final slice in visible)
                      PieChartSectionData(
                        value: slice.amountCents.toDouble(),
                        color: Color(slice.colorValue),
                        radius: donutSize * 0.14,
                        showTitle: false,
                        cornerRadius: 4,
                      ),
                  ],
                ),
                duration: AppMotion.slow,
                curve: AppMotion.curve,
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    centerLabel,
                    style: context.textTheme.bodySmall?.copyWith(
                      color: context.mutedColor,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: total.toDouble()),
                    duration: AppMotion.slow,
                    curve: AppMotion.curve,
                    builder: (context, value, _) => Text(
                      formatMoneyCompact(
                        value.round(),
                        currencyCode: currencyCode,
                      ),
                      style: context.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 22),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final slice in visible)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: Color(slice.colorValue),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          slice.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.bodyMedium?.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${(slice.share * 100).toStringAsFixed(slice.share >= 0.095 ? 0 : 1)}%',
                        style: context.textTheme.bodySmall?.copyWith(
                          color: context.mutedColor,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        formatMoney(
                          slice.amountCents,
                          currencyCode: currencyCode,
                        ),
                        style: context.textTheme.bodySmall?.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
