import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/catalog.dart';
import '../../core/constants/labels.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/form_dialog.dart';
import '../../core/widgets/pickers.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../domain/exceptions.dart';
import '../../domain/models/enums.dart';

/// Abre el formulario para crear una cuenta o editar una existente.
Future<bool?> showAccountDialog(BuildContext context, {Account? editing}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => AccountDialog(editing: editing),
  );
}

class AccountDialog extends ConsumerStatefulWidget {
  const AccountDialog({super.key, this.editing});

  final Account? editing;

  @override
  ConsumerState<AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends ConsumerState<AccountDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _balanceController;
  late AccountType _type;
  late int _colorValue;
  String? _error;
  bool _saving = false;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _nameController = TextEditingController(text: editing?.name ?? '');
    _type = editing?.type ?? AccountType.checking;
    _balanceController = TextEditingController(
      text: editing == null ? '' : centsToInput(editing.initialBalanceCents),
    );
    _colorValue = editing?.colorValue ?? kColorPalette.first.toARGB32();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final balanceText = _balanceController.text.trim();
    final initialCents = balanceText.isEmpty ? 0 : parseMoneyToCents(balanceText);

    String? problem;
    if (name.isEmpty) {
      problem = 'El nombre de la cuenta es obligatorio.';
    } else if (initialCents == null) {
      problem = 'El saldo inicial no es un importe válido. Usa solo números, por ejemplo 1250.00';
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
      final dao = ref.read(databaseProvider).accountsDao;
      if (_isEditing) {
        await dao.updateAccount(
          id: widget.editing!.id,
          name: name,
          type: _type,
          initialBalanceCents: initialCents!,
          colorValue: _colorValue,
        );
      } else {
        await dao.createAccount(
          name: name,
          type: _type,
          initialBalanceCents: initialCents!,
          colorValue: _colorValue,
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
          _error = 'No se pudo guardar la cuenta: $error';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(appSettingsProvider).currency;

    return FormDialog(
      title: _isEditing ? 'Editar cuenta' : 'Nueva cuenta',
      subtitle: _isEditing
          ? 'Cambia el nombre, el tipo, el color o el saldo inicial.'
          : 'Añade una cuenta para registrar tus movimientos.',
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_rounded, size: 18),
          label: Text(_isEditing ? 'Guardar cambios' : 'Crear cuenta'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _nameController,
            autofocus: !_isEditing,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: 'Nombre',
              hintText: 'Ej.: Cuenta nómina, Tarjeta Visa, Ahorros',
              prefixIcon: Icon(Icons.edit_outlined, size: 18),
              counterText: '',
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<AccountType>(
            initialValue: _type,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Tipo de cuenta',
              prefixIcon: Icon(Icons.category_outlined, size: 18),
            ),
            items: [
              for (final type in AccountType.values)
                DropdownMenuItem(
                  value: type,
                  child: Row(
                    children: [
                      Icon(type.icon, size: 18),
                      const SizedBox(width: 8),
                      Text(type.label),
                    ],
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _type = value);
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _balanceController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Saldo inicial',
              hintText: '0.00',
              prefixText: '${currency.symbol} ',
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 6),
          Text(
            _type == AccountType.creditCard
                ? 'En tarjetas de crédito suele ser 0: los gastos harán que el saldo sea negativo (deuda).'
                : 'Saldo que tiene la cuenta antes de registrar movimientos. Los gastos e ingresos se suman o restan automáticamente.',
            style: TextStyle(fontSize: 12, height: 1.35, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Text(
            'Color',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          ColorPicker(
            selectedValue: _colorValue,
            onChanged: (value) => setState(() => _colorValue = value),
          ),
          if (_error != null) DialogErrorText(_error!),
        ],
      ),
    );
  }
}
