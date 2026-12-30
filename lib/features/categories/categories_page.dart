import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/catalog.dart';
import '../../core/theme/context_x.dart';
import '../../core/widgets/async_value_view.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/database/app_database.dart';
import '../../data/database/views.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import 'category_dialog.dart';

enum _CategoryAction { edit, delete }

/// Página de categorías: permite crear, editar y eliminar las categorías de
/// gasto y de ingreso que se usan para clasificar los movimientos.
class CategoriesPage extends ConsumerStatefulWidget {
  const CategoriesPage({super.key});

  @override
  ConsumerState<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends ConsumerState<CategoriesPage> {
  TransactionType _type = TransactionType.expense;

  Future<void> _newCategory() async {
    final saved = await showCategoryDialog(context, initialType: _type);
    if (saved == true && mounted) {
      showAppSnack(context, 'Categoría creada correctamente.');
    }
  }

  Future<void> _editCategory(Category category) async {
    final saved = await showCategoryDialog(context, editing: category);
    if (saved == true && mounted) {
      showAppSnack(context, 'Categoría actualizada.');
    }
  }

  Future<void> _deleteCategory(Category category) async {
    final transactions =
        ref.read(transactionsProvider).value ?? const <TransactionView>[];
    final budgets = ref.read(budgetsProvider).value ?? const <Budget>[];
    final rules =
        ref.read(recurringRulesProvider).value ?? const <RecurringRule>[];

    final transactionCount = transactions
        .where((view) => view.tx.categoryId == category.id)
        .length;
    final budgetCount = budgets
        .where((budget) => budget.categoryId == category.id)
        .length;
    final ruleCount = rules
        .where((rule) => rule.categoryId == category.id)
        .length;

    final message = StringBuffer(
      'Se eliminará la categoría "${category.name}".',
    );
    if (transactionCount > 0) {
      message.write(
        transactionCount == 1
            ? ' El movimiento que la usa se conservará como "Sin categoría".'
            : ' Los $transactionCount movimientos que la usan se conservarán como "Sin categoría".',
      );
    }
    if (ruleCount > 0) {
      message.write(
        ruleCount == 1
            ? ' 1 regla recurrente quedará sin categoría.'
            : ' $ruleCount reglas recurrentes quedarán sin categoría.',
      );
    }
    if (budgetCount > 0) {
      message.write(
        budgetCount == 1
            ? ' También se eliminará 1 presupuesto mensual asociado.'
            : ' También se eliminarán $budgetCount presupuestos mensuales asociados.',
      );
    }
    if (transactionCount == 0 && ruleCount == 0 && budgetCount == 0) {
      message.write(' No tiene movimientos, reglas ni presupuestos asociados.');
    }

    final confirmed = await showConfirmDialog(
      context,
      title: '¿Eliminar categoría?',
      message: message.toString(),
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (confirmed != true) return;

    try {
      await ref
          .read(databaseProvider)
          .categoriesDao
          .deleteCategory(category.id);
      if (mounted) showAppSnack(context, 'Categoría eliminada.');
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  void _handleAction(Category category, _CategoryAction action) {
    switch (action) {
      case _CategoryAction.edit:
        _editCategory(category);
      case _CategoryAction.delete:
        _deleteCategory(category);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final transactionsAsync = ref.watch(transactionsProvider);
    final all = categoriesAsync.value ?? const <Category>[];

    final expenseCount = all
        .where((category) => category.type == TransactionType.expense)
        .length;
    final incomeCount = all
        .where((category) => category.type == TransactionType.income)
        .length;

    final transactionCounts = <int, int>{};
    for (final view in transactionsAsync.value ?? const <TransactionView>[]) {
      final categoryId = view.tx.categoryId;
      if (categoryId != null) {
        transactionCounts[categoryId] =
            (transactionCounts[categoryId] ?? 0) + 1;
      }
    }

    return PageScaffold(
      title: 'Categorías',
      subtitle: 'Crea, edita o elimina las categorías con las que clasificas tus ingresos y gastos.',
      actions: [
        FilledButton.icon(
          onPressed: _newCategory,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Nueva categoría'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SegmentedButton<TransactionType>(
                segments: [
                  ButtonSegment(
                    value: TransactionType.expense,
                    icon: const Icon(Icons.north_east_rounded, size: 17),
                    label: Text('Gastos ($expenseCount)'),
                  ),
                  ButtonSegment(
                    value: TransactionType.income,
                    icon: const Icon(Icons.south_west_rounded, size: 17),
                    label: Text('Ingresos ($incomeCount)'),
                  ),
                ],
                selected: {_type},
                showSelectedIcon: false,
                onSelectionChanged: (selection) =>
                    setState(() => _type = selection.first),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Pulsa una categoría para editarla.',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.bodySmall?.copyWith(
                    color: context.mutedColor,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: AsyncValueView<List<Category>>(
              value: categoriesAsync,
              builder: (context, categories) {
                final visible = [
                  for (final category in categories)
                    if (category.type == _type) category,
                ];

                if (visible.isEmpty) {
                  final isExpense = _type == TransactionType.expense;
                  return SurfaceCard(
                    child: EmptyState(
                      icon: Icons.category_outlined,
                      title: isExpense
                          ? 'Sin categorías de gasto'
                          : 'Sin categorías de ingreso',
                      message: isExpense
                          ? 'Crea una categoría de gasto para clasificar tus compras y poder asignarles un presupuesto mensual.'
                          : 'Crea una categoría de ingreso para saber de dónde viene tu dinero.',
                      action: FilledButton.icon(
                        onPressed: _newCategory,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Crear categoría'),
                      ),
                    ),
                  );
                }

                return SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 28),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 860 ? 3 : 2;
                      const spacing = 14.0;
                      final cardWidth =
                          (constraints.maxWidth - spacing * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (var i = 0; i < visible.length; i++)
                            SizedBox(
                              width: cardWidth,
                              child: FadeSlideIn(
                                key: ValueKey('category_${visible[i].id}'),
                                delay: Duration(
                                  milliseconds: 35 * (i < 8 ? i : 8),
                                ),
                                child: _CategoryCard(
                                  category: visible[i],
                                  transactionCount:
                                      transactionCounts[visible[i].id] ?? 0,
                                  onEdit: () => _editCategory(visible[i]),
                                  onAction: (action) =>
                                      _handleAction(visible[i], action),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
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

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.transactionCount,
    required this.onEdit,
    required this.onAction,
  });

  final Category category;
  final int transactionCount;
  final VoidCallback onEdit;
  final ValueChanged<_CategoryAction> onAction;

  @override
  Widget build(BuildContext context) {
    final usageLabel = transactionCount == 0
        ? 'Sin movimientos'
        : transactionCount == 1
        ? '1 movimiento'
        : '$transactionCount movimientos';
    final originLabel = category.isDefault ? 'Predeterminada' : 'Personalizada';

    return SurfaceCard(
      hoverable: true,
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
          child: Row(
            children: [
              CategoryAvatar(
                icon: iconAt(category.iconIndex),
                color: Color(category.colorValue),
                size: 42,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$usageLabel · $originLabel',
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
              PopupMenuButton<_CategoryAction>(
                tooltip: 'Opciones',
                icon: Icon(
                  Icons.more_vert_rounded,
                  color: context.mutedColor,
                  size: 20,
                ),
                onSelected: onAction,
                itemBuilder: (menuContext) => [
                  const PopupMenuItem(
                    value: _CategoryAction.edit,
                    child: _MenuRow(icon: Icons.edit_outlined, label: 'Editar'),
                  ),
                  PopupMenuItem(
                    value: _CategoryAction.delete,
                    child: _MenuRow(
                      icon: Icons.delete_outline_rounded,
                      label: 'Eliminar',
                      color: menuContext.colors.error,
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

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.colors.onSurface;
    return Row(
      children: [
        Icon(icon, size: 18, color: tint),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: tint, fontSize: 13.5)),
      ],
    );
  }
}
