import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/catalog.dart';
import '../../core/constants/labels.dart';
import '../../core/theme/context_x.dart';
import '../../core/utils/app_dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/async_value_view.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/month_selector.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/surface_card.dart';
import '../../core/widgets/transaction_tile.dart';
import '../../data/database/views.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import 'transaction_dialog.dart';

const List<String> _weekdayNames = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

class _DayGroup {
  _DayGroup(this.date, this.items);

  final DateTime date;
  final List<TransactionView> items;
}

/// Lista completa de movimientos con búsqueda y filtros por tipo y mes.
class TransactionsPage extends ConsumerStatefulWidget {
  const TransactionsPage({super.key});

  @override
  ConsumerState<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends ConsumerState<TransactionsPage> {
  final TextEditingController _searchController = TextEditingController();
  late MonthKey _currentMonth;
  MonthKey? _month;
  TransactionType? _typeFilter;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _currentMonth = monthKeyOf(DateTime.now());
    _month = _currentMonth;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _query.trim().isNotEmpty ||
      _typeFilter != null ||
      _month == null ||
      _month != _currentMonth;

  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _query = '';
      _typeFilter = null;
      _month = _currentMonth;
    });
  }

  Future<void> _openNew() async {
    final saved = await showTransactionDialog(
      context,
      initialType: _typeFilter,
    );
    if (saved == true && mounted) {
      showAppSnack(context, 'Movimiento guardado correctamente.');
    }
  }

  Future<void> _edit(TransactionView view) async {
    final saved = await showTransactionDialog(context, editing: view);
    if (saved == true && mounted) {
      showAppSnack(context, 'Movimiento actualizado.');
    }
  }

  Future<void> _delete(TransactionView view) async {
    final tx = view.tx;
    final description = view.isTransfer
        ? 'Se eliminará la transferencia de ${formatMoney(tx.amountCents, currencyCode: ref.read(appSettingsProvider).currencyCode)} de ${view.accountName} a ${view.toAccountName ?? 'otra cuenta'}.'
        : 'Se eliminará el ${view.isIncome ? 'ingreso' : 'gasto'} de ${formatMoney(tx.amountCents, currencyCode: ref.read(appSettingsProvider).currencyCode)}${view.categoryName != null ? ' en ${view.categoryName}' : ''} del ${formatDate(tx.date)}.';
    final recurringNote = tx.recurringRuleId != null
        ? ' Este movimiento se generó con una regla recurrente; la regla no se modificará.'
        : '';
    final confirmed = await showConfirmDialog(
      context,
      title: '¿Eliminar movimiento?',
      message: '$description$recurringNote Esta acción no se puede deshacer.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (confirmed != true) return;
    try {
      await ref.read(databaseProvider).transactionsDao.deleteTransaction(tx.id);
      if (mounted) showAppSnack(context, 'Movimiento eliminado.');
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  List<TransactionView> _applyFilters(List<TransactionView> all) {
    final query = _query.trim().toLowerCase();
    final month = _month;
    return [
      for (final view in all)
        if (_matches(view, query, month)) view,
    ];
  }

  bool _matches(TransactionView view, String query, MonthKey? month) {
    final tx = view.tx;
    if (_typeFilter != null && tx.type != _typeFilter) return false;
    if (month != null &&
        (tx.date.year != month.year || tx.date.month != month.month)) {
      return false;
    }
    if (query.isEmpty) return true;
    final haystack = [
      view.categoryName ?? '',
      view.accountName,
      view.toAccountName ?? '',
      tx.note,
      tx.type.label,
    ].join(' ').toLowerCase();
    return haystack.contains(query);
  }

  List<_DayGroup> _groupByDay(List<TransactionView> items) {
    final groups = <_DayGroup>[];
    for (final view in items) {
      final day = dateOnly(view.tx.date);
      if (groups.isEmpty || groups.last.date != day) {
        groups.add(_DayGroup(day, [view]));
      } else {
        groups.last.items.add(view);
      }
    }
    return groups;
  }

  String _dayTitle(DateTime day) {
    final today = dateOnly(DateTime.now());
    final weekday = capitalize(_weekdayNames[day.weekday - 1]);
    final suffix = day == today
        ? ' · Hoy'
        : day == today.subtract(const Duration(days: 1))
        ? ' · Ayer'
        : '';
    return '$weekday, ${formatDateLong(day)}$suffix';
  }

  @override
  Widget build(BuildContext context) {
    final transactionsAsync = ref.watch(transactionsProvider);
    final currencyCode = ref.watch(appSettingsProvider).currencyCode;

    return PageScaffold(
      title: 'Movimientos',
      subtitle: 'Todos tus ingresos, gastos y transferencias en un solo lugar.',
      actions: [
        FilledButton.icon(
          onPressed: _openNew,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Nuevo movimiento'),
        ),
      ],
      child: AsyncValueView<List<TransactionView>>(
        value: transactionsAsync,
        builder: (context, all) {
          if (all.isEmpty) {
            return SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 28),
              child: SurfaceCard(
                child: EmptyState(
                  icon: Icons.receipt_long_rounded,
                  title: 'Aún no hay movimientos',
                  message: 'Registra tu primer ingreso, gasto o transferencia y aquí verás el historial completo.',
                  action: FilledButton.icon(
                    onPressed: _openNew,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Registrar el primero'),
                  ),
                ),
              ),
            );
          }

          final filtered = _applyFilters(all);
          final groups = _groupByDay(filtered);
          final income = filtered
              .where((view) => view.isIncome)
              .fold<int>(0, (sum, view) => sum + view.tx.amountCents);
          final expense = filtered
              .where((view) => view.isExpense)
              .fold<int>(0, (sum, view) => sum + view.tx.amountCents);
          final net = income - expense;
          final netColor = net < 0
              ? context.colors.error
              : FinanceColors.income;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SurfaceCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          hintText: 'Buscar por categoría, cuenta o nota...',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Borrar búsqueda',
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 200,
                      child: DropdownButtonFormField<TransactionType?>(
                        initialValue: _typeFilter,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Tipo',
                          prefixIcon: Icon(Icons.filter_list_rounded, size: 19),
                        ),
                        items: [
                          const DropdownMenuItem<TransactionType?>(
                            value: null,
                            child: Text('Todos'),
                          ),
                          for (final type in TransactionType.values)
                            DropdownMenuItem<TransactionType?>(
                              value: type,
                              child: Text(type.label),
                            ),
                        ],
                        onChanged: (value) =>
                            setState(() => _typeFilter = value),
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (_month != null)
                      MonthSelector(
                        month: _month!,
                        onChanged: (month) => setState(() => _month = month),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _month = _currentMonth),
                        icon: const Icon(Icons.today_rounded, size: 17),
                        label: const Text('Todos los meses'),
                      ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: _month == null
                          ? 'Filtrar por mes'
                          : 'Ver todos los meses',
                      onPressed: () => setState(
                        () => _month = _month == null ? _currentMonth : null,
                      ),
                      icon: Icon(
                        _month == null
                            ? Icons.filter_alt_off_rounded
                            : Icons.all_inclusive_rounded,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${filtered.length} ${filtered.length == 1 ? 'movimiento' : 'movimientos'}',
                        style: context.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                          color: context.mutedColor,
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: 18,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _SummaryLabel(
                          label: 'Ingresos',
                          value: formatMoney(
                            income,
                            currencyCode: currencyCode,
                          ),
                          color: FinanceColors.income,
                        ),
                        _SummaryLabel(
                          label: 'Gastos',
                          value: formatMoney(
                            expense,
                            currencyCode: currencyCode,
                          ),
                          color: FinanceColors.expense,
                        ),
                        _SummaryLabel(
                          label: 'Neto',
                          value: formatMoney(
                            net,
                            currencyCode: currencyCode,
                            showPlus: true,
                          ),
                          color: netColor,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: filtered.isEmpty
                    ? EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'Sin resultados',
                        message: 'No hay movimientos que coincidan con los filtros seleccionados.',
                        action: OutlinedButton.icon(
                          onPressed: _clearFilters,
                          icon: const Icon(
                            Icons.filter_alt_off_rounded,
                            size: 17,
                          ),
                          label: const Text('Limpiar filtros'),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 28),
                        itemCount: groups.length + (_hasActiveFilters ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == groups.length) {
                            return Center(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: TextButton.icon(
                                  onPressed: _clearFilters,
                                  icon: const Icon(
                                    Icons.filter_alt_off_rounded,
                                    size: 17,
                                  ),
                                  label: const Text('Limpiar filtros'),
                                ),
                              ),
                            );
                          }
                          final group = groups[index];
                          final dayKey =
                              '${group.date.year}-${group.date.month}-${group.date.day}';
                          return FadeSlideIn(
                            key: ValueKey('tx_day_$dayKey'),
                            duration: AppMotion.medium,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      4,
                                      6,
                                      4,
                                      8,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            _dayTitle(group.date),
                                            style: context.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: context.mutedColor,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                        Text(
                                          '${group.items.length} ${group.items.length == 1 ? 'movimiento' : 'movimientos'}',
                                          style: context.textTheme.bodySmall
                                              ?.copyWith(
                                                color: context.mutedColor,
                                                fontSize: 12,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SurfaceCard(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    child: Column(
                                      children: [
                                        for (
                                          var i = 0;
                                          i < group.items.length;
                                          i++
                                        ) ...[
                                          if (i > 0)
                                            const Divider(
                                              height: 1,
                                              indent: 62,
                                            ),
                                          TransactionTile(
                                            view: group.items[i],
                                            currencyCode: currencyCode,
                                            onTap: () => _edit(group.items[i]),
                                            onEdit: () => _edit(group.items[i]),
                                            onDelete: () =>
                                                _delete(group.items[i]),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SummaryLabel extends StatelessWidget {
  const _SummaryLabel({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: context.textTheme.bodySmall?.copyWith(
            color: context.mutedColor,
            fontSize: 12.5,
          ),
        ),
        Text(
          value,
          style: context.textTheme.bodySmall?.copyWith(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
