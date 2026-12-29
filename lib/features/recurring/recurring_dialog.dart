import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/labels.dart';
import '../../core/theme/context_x.dart';
import '../../core/utils/app_dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/form_dialog.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../domain/exceptions.dart';
import '../../domain/models/enums.dart';
import '../../domain/services/recurring_processor.dart';

/// Abre el formulario de una regla recurrente.
///
/// Devuelve el número de movimientos generados al guardar (0 si ninguno), o
/// `null` si se canceló.
Future<int?> showRecurringDialog(
  BuildContext context, {
  RecurringRule? editing,
}) {
  return showDialog<int>(
    context: context,
    builder: (_) => RecurringDialog(editing: editing),
  );
}

class RecurringDialog extends ConsumerStatefulWidget {
  const RecurringDialog({super.key, this.editing});

  final RecurringRule? editing;

  @override
  ConsumerState<RecurringDialog> createState() => _RecurringDialogState();
}

class _RecurringDialogState extends ConsumerState<RecurringDialog> {
  late final TextEditingController _descriptionController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late TransactionType _type;
  late RecurrenceFrequency _frequency;
  late DateTime _nextDate;
  int? _accountId;
  int? _categoryId;
  String? _error;
  bool _saving = false;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _descriptionController = TextEditingController(text: editing?.description ?? '');
    _amountController = TextEditingController(
      text: editing == null ? '' : centsToInput(editing.amountCents),
    );
    _noteController = TextEditingController(text: editing?.note ?? '');
    _type = editing?.type == TransactionType.income
        ? TransactionType.income
        : TransactionType.expense;
    _frequency = editing?.frequency ?? RecurrenceFrequency.monthly;
    _nextDate = editing?.nextDate ?? dateOnly(DateTime.now());
    _accountId = editing?.accountId;
    _categoryId = editing?.categoryId;
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Próxima fecha del movimiento',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (picked != null && mounted) {
      setState(() => _nextDate = dateOnly(picked));
    }
  }

  Future<void> _save({required int? accountId, required int? categoryId}) async {
    final description = _descriptionController.text.trim();
    final amountCents = parseMoneyToCents(_amountController.text);

    String? problem;
    if (description.isEmpty) {
      problem = 'La descripción es obligatoria.';
    } else if (amountCents == null || amountCents <= 0) {
      problem = 'Introduce un importe válido mayor que cero.';
    } else if (accountId == null) {
      problem = 'Crea o activa una cuenta para asociar la regla.';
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
      final db = ref.read(databaseProvider);
      if (_isEditing) {
        await db.recurringDao.updateRule(
          id: widget.editing!.id,
          description: description,
          type: _type,
          amountCents: amountCents!,
          accountId: accountId!,
          categoryId: categoryId,
          frequency: _frequency,
          nextDate: _nextDate,
          note: _noteController.text,
        );
      } else {
        await db.recurringDao.createRule(
          description: description,
          type: _type,
          amountCents: amountCents!,
          accountId: accountId!,
          categoryId: categoryId,
          frequency: _frequency,
          nextDate: _nextDate,
          note: _noteController.text,
        );
      }
      // Si la próxima fecha ya ha llegado, generamos el movimiento al momento.
      final generated = await RecurringProcessor(db).processDue(DateTime.now());
      if (mounted) Navigator.of(context).pop(generated);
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
          _error = 'No se pudo guardar la regla: $error';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final currency = ref.watch(appSettingsProvider).currency;
    final editing = widget.editing;

    if (!accountsAsync.hasValue || !categoriesAsync.hasValue) {
      return FormDialog(
        title: _isEditing ? 'Editar regla recurrente' : 'Nueva regla recurrente',
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
        ],
        child: const SizedBox(
          height: 110,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final allAccounts = accountsAsync.requireValue;
    final allCategories = categoriesAsync.requireValue;

    final availableAccounts = <Account>[
      ...allAccounts.where((account) => account.isActive),
      for (final account in allAccounts)
        if (!account.isActive && account.id == editing?.accountId) account,
    ];
    final accountId =
        _accountId != null && availableAccounts.any((account) => account.id == _accountId)
            ? _accountId
            : (availableAccounts.isEmpty ? null : availableAccounts.first.id);

    final typedCategories = [
      for (final category in allCategories)
        if (category.type == _type) category,
    ];
    final categoryId = _categoryId != null &&
            typedCategories.any((category) => category.id == _categoryId)
        ? _categoryId
        : null;

    return FormDialog(
      title: _isEditing ? 'Editar regla recurrente' : 'Nueva regla recurrente',
      subtitle:
          'Se creará un movimiento automáticamente en cada fecha indicada.',
      maxWidth: 520,
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _saving || availableAccounts.isEmpty
              ? null
              : () => _save(accountId: accountId, categoryId: categoryId),
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_rounded, size: 18),
          label: Text(_isEditing ? 'Guardar cambios' : 'Crear regla'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<TransactionType>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: TransactionType.expense,
                label: Text('Gasto'),
                icon: Icon(Icons.north_east_rounded, size: 17),
              ),
              ButtonSegment(
                value: TransactionType.income,
                label: Text('Ingreso'),
                icon: Icon(Icons.south_west_rounded, size: 17),
              ),
            ],
            selected: {_type},
            onSelectionChanged: (selection) {
              setState(() {
                _type = selection.first;
                _error = null;
              });
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _descriptionController,
            autofocus: !_isEditing,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Descripción',
              hintText: 'Ej.: Alquiler, Salario, Netflix, Gimnasio',
              prefixIcon: Icon(Icons.edit_outlined, size: 18),
              counterText: '',
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Importe',
              hintText: '0.00',
              prefixText: '${currency.symbol} ',
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<int>(
            initialValue: accountId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Cuenta',
              prefixIcon: Icon(Icons.account_balance_wallet_outlined, size: 18),
            ),
            items: [
              for (final account in availableAccounts)
                DropdownMenuItem(
                  value: account.id,
                  child: Text(
                    account.isActive ? account.name : '${account.name} (desactivada)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: availableAccounts.isEmpty
                ? null
                : (value) => setState(() {
                      _accountId = value;
                      _error = null;
                    }),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<int?>(
            initialValue: categoryId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Categoría',
              prefixIcon: Icon(Icons.sell_outlined, size: 18),
            ),
            items: [
              const DropdownMenuItem<int?>(
                value: null,
                child: Text('Sin categoría'),
              ),
              for (final category in typedCategories)
                DropdownMenuItem<int?>(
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
            onChanged: (value) => setState(() {
              _categoryId = value;
              _error = null;
            }),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DropdownButtonFormField<RecurrenceFrequency>(
                  initialValue: _frequency,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Frecuencia',
                    prefixIcon: Icon(Icons.event_repeat_rounded, size: 18),
                  ),
                  items: [
                    for (final frequency in RecurrenceFrequency.values)
                      DropdownMenuItem(
                        value: frequency,
                        child: Text(frequency.label),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _frequency = value);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: _pickDate,
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Próxima fecha',
                prefixIcon: Icon(Icons.calendar_today_rounded, size: 17),
              ),
              child: Text(
                formatDateLong(_nextDate),
                style: context.textTheme.bodyMedium?.copyWith(fontSize: 14),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Si la fecha es hoy o anterior, el movimiento se generará automáticamente al guardar. Después avanzará según la frecuencia elegida.',
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: context.mutedColor,
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _noteController,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Nota (opcional)',
              hintText: 'Se usará como nota del movimiento generado',
              prefixIcon: Icon(Icons.notes_rounded, size: 18),
              counterText: '',
            ),
          ),
          if (availableAccounts.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'No hay cuentas activas. Crea o activa una cuenta en la sección Cuentas.',
                style: TextStyle(fontSize: 13, color: Color(0xFFD97706)),
              ),
            ),
          if (!_isEditing)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                _type == TransactionType.expense
                    ? 'Consejo: para gastos fijos como el alquiler o suscripciones elige una categoría de gasto.'
                    : 'Consejo: para ingresos periódicos como tu salario elige una categoría de ingreso.',
                style: TextStyle(fontSize: 12, color: context.mutedColor),
              ),
            ),
          if (_error != null) DialogErrorText(_error!),
        ],
      ),
    );
  }
}
