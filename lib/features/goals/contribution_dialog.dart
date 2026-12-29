import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/app_dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/form_dialog.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../domain/exceptions.dart';

/// Abre el formulario para registrar un aporte a una meta de ahorro.
Future<bool?> showContributionDialog(
  BuildContext context, {
  required SavingsGoal goal,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => ContributionDialog(goal: goal),
  );
}

class ContributionDialog extends ConsumerStatefulWidget {
  const ContributionDialog({super.key, required this.goal});

  final SavingsGoal goal;

  @override
  ConsumerState<ContributionDialog> createState() => _ContributionDialogState();
}

class _ContributionDialogState extends ConsumerState<ContributionDialog> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  DateTime _date = dateOnly(DateTime.now());
  String? _error;
  bool _saving = false;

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
      helpText: 'Fecha del aporte',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (picked != null && mounted) {
      setState(() => _date = dateOnly(picked));
    }
  }

  Future<void> _save() async {
    final cents = parseMoneyToCents(_amountController.text);
    if (cents == null || cents <= 0) {
      setState(() => _error = 'Introduce un importe válido mayor que cero.');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await ref.read(databaseProvider).goalsDao.addContribution(
            goalId: widget.goal.id,
            amountCents: cents,
            date: _date,
            note: _noteController.text,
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
          _error = 'No se pudo registrar el aporte: $error';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(appSettingsProvider).currency;
    final currencyCode = currency.code;
    final contributions = ref.watch(contributionsProvider).value ?? const <GoalContribution>[];
    final saved = contributions
        .where((item) => item.goalId == widget.goal.id)
        .fold<int>(0, (sum, item) => sum + item.amountCents);
    final remaining = widget.goal.targetCents - saved;
    final completed = remaining <= 0;

    return FormDialog(
      title: 'Añadir aporte',
      subtitle: widget.goal.name,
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
          label: const Text('Registrar aporte'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _amountController,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Importe del aporte',
              hintText: '0.00',
              prefixText: '${currency.symbol} ',
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onFieldSubmitted: (_) {
              if (!_saving) _save();
            },
          ),
          if (!completed)
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton(
                  onPressed: () {
                    _amountController.text = centsToInput(remaining);
                    _amountController.selection = TextSelection.collapsed(
                      offset: _amountController.text.length,
                    );
                    setState(() => _error = null);
                  },
                  child: Text(
                    'Completar meta (${formatMoney(remaining, currencyCode: currencyCode)})',
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Esta meta ya está completada. Puedes seguir añadiendo aportes si quieres.',
                style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 10),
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
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 14),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _noteController,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Nota (opcional)',
              hintText: 'Ej.: Aporte mensual, aguinaldo...',
              prefixIcon: Icon(Icons.notes_rounded, size: 18),
              counterText: '',
            ),
          ),
          if (_error != null) DialogErrorText(_error!),
        ],
      ),
    );
  }
}
