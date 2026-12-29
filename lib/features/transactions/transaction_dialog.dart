import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/context_x.dart';
import '../../core/utils/app_dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/form_dialog.dart';
import '../../data/database/app_database.dart';
import '../../data/database/views.dart';
import '../../data/providers.dart';
import '../../domain/exceptions.dart';
import '../../domain/models/enums.dart';

/// Abre el formulario para crear un movimiento o editar uno existente.
/// Devuelve `true` si se guardó.
Future<bool?> showTransactionDialog(
  BuildContext context, {
  TransactionView? editing,
  TransactionType? initialType,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => TransactionDialog(editing: editing, initialType: initialType),
  );
}

class TransactionDialog extends ConsumerStatefulWidget {
  const TransactionDialog({super.key, this.editing, this.initialType});

  final TransactionView? editing;
  final TransactionType? initialType;

  @override
  ConsumerState<TransactionDialog> createState() => _TransactionDialogState();
}

class _TransactionDialogState extends ConsumerState<TransactionDialog> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late TransactionType _type;
  late DateTime _date;
  int? _accountId;
  int? _toAccountId;
  int? _categoryId;
  String? _error;
  bool _saving = false;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _type = editing?.tx.type ?? widget.initialType ?? TransactionType.expense;
    _amountController = TextEditingController(
      text: editing == null ? '' : centsToInput(editing.tx.amountCents),
    );
    _noteController = TextEditingController(text: editing?.tx.note ?? '');
    _date = editing?.tx.date ?? dateOnly(DateTime.now());
    _accountId = editing?.tx.accountId;
    _toAccountId = editing?.tx.toAccountId;
    _categoryId = editing?.tx.categoryId;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Selecciona la fecha',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (picked != null && mounted) {
      setState(() => _date = dateOnly(picked));
    }
  }

  Future<void> _save({
    required int? originId,
    required int? destId,
    required int? categoryId,
  }) async {
    final cents = parseMoneyToCents(_amountController.text);
    String? problem;
    if (cents == null || cents <= 0) {
      problem = 'Introduce un importe válido mayor que cero.';
    } else if (originId == null) {
      problem = 'Crea primero una cuenta para poder registrar movimientos.';
    } else if (_type == TransactionType.transfer && destId == null) {
      problem = 'Selecciona una cuenta de destino diferente a la de origen.';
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
      final dao = ref.read(databaseProvider).transactionsDao;
      if (_isEditing) {
        await dao.updateTransaction(
          id: widget.editing!.tx.id,
          type: _type,
          amountCents: cents!,
          accountId: originId!,
          toAccountId: _type == TransactionType.transfer ? destId : null,
          categoryId: _type == TransactionType.transfer ? null : categoryId,
          date: _date,
          note: _noteController.text,
        );
      } else {
        await dao.createTransaction(
          type: _type,
          amountCents: cents!,
          accountId: originId!,
          toAccountId: _type == TransactionType.transfer ? destId : null,
          categoryId: _type == TransactionType.transfer ? null : categoryId,
          date: _date,
          note: _noteController.text,
        );
      }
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
          _error = 'No se pudo guardar el movimiento: $error';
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
        title: _isEditing ? 'Editar movimiento' : 'Nuevo movimiento',
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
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

    // Cuentas activas + la cuenta que ya tenía el movimiento (aunque esté
    // desactivada) para no perder el dato al editar.
    final availableAccounts = <Account>[
      ...allAccounts.where((account) => account.isActive),
      for (final account in allAccounts)
        if (!account.isActive &&
            (account.id == editing?.tx.accountId ||
                account.id == editing?.tx.toAccountId))
          account,
    ];
    final originId =
        _accountId != null &&
                availableAccounts.any((account) => account.id == _accountId)
            ? _accountId
            : (availableAccounts.isEmpty ? null : availableAccounts.first.id);
    final destId =
        _toAccountId != null &&
                _toAccountId != originId &&
                availableAccounts.any((account) => account.id == _toAccountId)
            ? _toAccountId
            : null;

    final typedCategories = [
      for (final category in allCategories)
        if (category.type == _type) category,
    ];
    final categoryId =
        _categoryId != null &&
                typedCategories.any((category) => category.id == _categoryId)
            ? _categoryId
            : null;

    final canSave = availableAccounts.isNotEmpty;
    final destAccounts = [
      for (final account in availableAccounts)
        if (account.id != originId) account,
    ];

    return FormDialog(
      title: _isEditing ? 'Editar movimiento' : 'Nuevo movimiento',
      subtitle: _isEditing
          ? 'Modifica los datos del movimiento.'
          : 'Registra un ingreso, un gasto o una transferencia.',
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _saving || !canSave
              ? null
              : () => _save(
                    originId: originId,
                    destId: destId,
                    categoryId: categoryId,
                  ),
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_rounded, size: 18),
          label: Text(_isEditing ? 'Guardar cambios' : 'Guardar'),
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
              ButtonSegment(
                value: TransactionType.transfer,
                label: Text('Transferencia'),
                icon: Icon(Icons.swap_horiz_rounded, size: 17),
              ),
            ],
            selected: {_type},
            onSelectionChanged: (selection) {
              setState(() {
                _type = selection.first;
                _error = null;
                if (_type == TransactionType.transfer) {
                  _categoryId = null;
                } else {
                  _toAccountId = null;
                }
              });
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _amountController,
            autofocus: !_isEditing,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Importe',
              hintText: '0.00',
              prefixText: '${currency.symbol} ',
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onFieldSubmitted: (_) {
              if (!_saving && canSave) {
                _save(originId: originId, destId: destId, categoryId: categoryId);
              }
            },
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: originId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _type == TransactionType.transfer
                        ? 'Cuenta de origen'
                        : 'Cuenta',
                    prefixIcon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
                  ),
                  items: [
                    for (final account in availableAccounts)
                      DropdownMenuItem(
                        value: account.id,
                        child: Text(
                          account.isActive
                              ? account.name
                              : '${account.name} (desactivada)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: canSave
                      ? (value) => setState(() {
                            _accountId = value;
                            _error = null;
                            if (_toAccountId == value) _toAccountId = null;
                          })
                      : null,
                ),
              ),
              if (_type == TransactionType.transfer) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: destId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Cuenta de destino',
                      prefixIcon: const Icon(Icons.login_rounded, size: 18),
                    ),
                    hint: Text(
                      destAccounts.isEmpty
                          ? 'Necesitas otra cuenta'
                          : 'Selecciona una cuenta',
                    ),
                    items: [
                      for (final account in destAccounts)
                        DropdownMenuItem(
                          value: account.id,
                          child: Text(
                            account.isActive
                                ? account.name
                                : '${account.name} (desactivada)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: destAccounts.isEmpty
                        ? null
                        : (value) => setState(() {
                              _toAccountId = value;
                              _error = null;
                            }),
                  ),
                ),
              ],
            ],
          ),
          if (_type != TransactionType.transfer) ...[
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
                    child: Text(category.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() {
                _categoryId = value;
                _error = null;
              }),
            ),
          ],
          const SizedBox(height: 14),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: _pickDate,
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Fecha',
                prefixIcon: Icon(Icons.calendar_today_rounded, size: 17),
              ),
              child: Text(
                formatDateLong(_date),
                style: context.textTheme.bodyMedium?.copyWith(fontSize: 14),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _noteController,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Nota (opcional)',
              hintText: 'Ej.: Compra semanal, nómina de marzo...',
              prefixIcon: Icon(Icons.notes_rounded, size: 18),
              counterText: '',
            ),
          ),
          if (!canSave)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'No hay cuentas activas. Activa o crea una cuenta en la sección Cuentas.',
                style: TextStyle(fontSize: 13, color: Color(0xFFD97706)),
              ),
            ),
          if (_error != null) DialogErrorText(_error!),
        ],
      ),
    );
  }
}
