import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/context_x.dart';
import '../../core/utils/app_dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/form_dialog.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../domain/exceptions.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/finance_models.dart';

/// Abre el formulario para crear o editar el presupuesto de una categoría en
/// un mes concreto.
Future<bool?> showBudgetDialog(
  BuildContext context, {
  required MonthKey month,
  BudgetStatus? editing,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => BudgetDialog(month: month, editing: editing),
  );
}

class BudgetDialog extends ConsumerStatefulWidget {
  const BudgetDialog({super.key, required this.month, this.editing});

  final MonthKey month;
  final BudgetStatus? editing;

  @override
  ConsumerState<BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends ConsumerState<BudgetDialog> {
  late final TextEditingController _limitController;
  int? _categoryId;
  String? _error;
  bool _saving = false;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    _categoryId = widget.editing?.category.id;
    _limitController = TextEditingController(
      text: _isEditing ? centsToInput(widget.editing!.limitCents) : '',
    );
  }

  @override
  void dispose() {
    _limitController.dispose();
    super.dispose();
  }

  Future<void> _save(int? categoryId) async {
    final cents = parseMoneyToCents(_limitController.text);
    String? problem;
    if (categoryId == null) {
      problem = 'Selecciona una categoría.';
    } else if (cents == null || cents <= 0) {
      problem = 'Introduce un límite válido mayor que cero.';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await ref.read(databaseProvider).budgetsDao.setBudget(
            categoryId: categoryId!,
            year: widget.month.year,
            month: widget.month.month,
            limitCents: cents!,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on ValidationException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _saving = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = 'No se pudo guardar el presupuesto: $error';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final month = widget.month;
    final currency = ref.watch(appSettingsProvider).currency;
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
    final budgets = ref.watch(budgetsProvider).value ?? const <Budget>[];

    final editingCategory = widget.editing?.category;
    final budgetedIds = <int>{
      for (final budget in budgets)
        if (budget.year == month.year && budget.month == month.month)
          budget.categoryId,
    };
    final available = <Category>[
      if (editingCategory != null)
        editingCategory
      else
        for (final category in categories)
          if (category.type == TransactionType.expense &&
              !budgetedIds.contains(category.id))
            category,
    ];
    final categoryId = available.isEmpty
        ? null
        : (available.any((category) => category.id == _categoryId)
            ? _categoryId
            : available.first.id);

    if (available.isEmpty) {
      final hasExpenseCategories =
          categories.any((category) => category.type == TransactionType.expense);
      return FormDialog(
        title: hasExpenseCategories
            ? 'Nuevo presupuesto'
            : 'Sin categorías de gasto',
        subtitle: formatMonthYear(month),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Entendido'),
          ),
        ],
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, color: context.colors.primary, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                hasExpenseCategories
                    ? 'Todas las categorías de gasto ya tienen un presupuesto para ${formatMonthYear(month)}. Puedes editar su límite desde la lista.'
                    : 'Todavía no tienes categorías de gasto. Crea una en la sección Categorías para poder asignarle un presupuesto mensual.',
                style: context.textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  height: 1.4,
                  color: context.mutedColor,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return FormDialog(
      title: _isEditing ? 'Editar presupuesto' : 'Nuevo presupuesto',
      subtitle: formatMonthYear(month),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : () => _save(categoryId),
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_rounded, size: 18),
          label: Text(_isEditing ? 'Guardar cambios' : 'Crear presupuesto'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<int>(
            initialValue: categoryId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Categoría de gasto',
              prefixIcon: Icon(Icons.category_outlined, size: 18),
            ),
            items: [
              for (final category in available)
                DropdownMenuItem(
                  value: category.id,
                  child: Row(
                    children: [
                      CategoryAvatar.fromIndex(
                        iconIndex: category.iconIndex,
                        colorValue: category.colorValue,
                        size: 24,
                        iconSize: 14,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(category.name, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
            ],
            onChanged: _isEditing || available.length <= 1
                ? null
                : (value) => setState(() {
                      _categoryId = value;
                      _error = null;
                    }),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _limitController,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Límite mensual',
              hintText: '0.00',
              prefixText: '${currency.symbol} ',
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onFieldSubmitted: (_) {
              if (!_saving) _save(categoryId);
            },
          ),
          const SizedBox(height: 8),
          Text(
            'Gasto máximo que quieres permitir en esta categoría durante ${formatMonthYear(month)}. Si lo superas, el presupuesto se marcará en rojo.',
            style: context.textTheme.bodySmall?.copyWith(
              color: context.mutedColor,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          if (_error != null) DialogErrorText(_error!),
        ],
      ),
    );
  }
}
