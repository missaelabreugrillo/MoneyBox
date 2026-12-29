import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/catalog.dart';
import '../../core/theme/context_x.dart';
import '../../core/utils/app_dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/form_dialog.dart';
import '../../core/widgets/pickers.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../domain/exceptions.dart';

/// Abre el formulario para crear una meta de ahorro o editar una existente.
Future<bool?> showGoalDialog(BuildContext context, {SavingsGoal? editing}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => GoalDialog(editing: editing),
  );
}

class GoalDialog extends ConsumerStatefulWidget {
  const GoalDialog({super.key, this.editing});

  final SavingsGoal? editing;

  @override
  ConsumerState<GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends ConsumerState<GoalDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _targetController;
  DateTime? _deadline;
  late int _colorValue;
  late int _iconIndex;
  String? _error;
  bool _saving = false;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _nameController = TextEditingController(text: editing?.name ?? '');
    _targetController = TextEditingController(
      text: editing == null ? '' : centsToInput(editing.targetCents),
    );
    _deadline = editing?.deadline;
    _colorValue = editing?.colorValue ?? 0xFF16A34A;
    _iconIndex = editing?.iconIndex ?? iconIndexFor('savings');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final today = dateOnly(DateTime.now());
    final initial = _deadline != null && !_deadline!.isBefore(today)
        ? _deadline!
        : today.add(const Duration(days: 30));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: DateTime(2100),
      helpText: 'Fecha límite de la meta',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (picked != null && mounted) {
      setState(() => _deadline = dateOnly(picked));
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final targetCents = parseMoneyToCents(_targetController.text);

    String? problem;
    if (name.isEmpty) {
      problem = 'El nombre de la meta es obligatorio.';
    } else if (targetCents == null || targetCents <= 0) {
      problem = 'Introduce un importe objetivo válido mayor que cero.';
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
      final dao = ref.read(databaseProvider).goalsDao;
      if (_isEditing) {
        await dao.updateGoal(
          id: widget.editing!.id,
          name: name,
          targetCents: targetCents!,
          deadline: _deadline,
          colorValue: _colorValue,
          iconIndex: _iconIndex,
        );
      } else {
        await dao.createGoal(
          name: name,
          targetCents: targetCents!,
          deadline: _deadline,
          colorValue: _colorValue,
          iconIndex: _iconIndex,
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
          _error = 'No se pudo guardar la meta: $error';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(appSettingsProvider).currency;

    return FormDialog(
      title: _isEditing ? 'Editar meta de ahorro' : 'Nueva meta de ahorro',
      subtitle: _isEditing
          ? 'Ajusta el objetivo, la fecha o el aspecto de tu meta.'
          : 'Define cuánto quieres ahorrar y, si quieres, para cuándo.',
      maxWidth: 520,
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
          label: Text(_isEditing ? 'Guardar cambios' : 'Crear meta'),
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
              labelText: 'Nombre de la meta',
              hintText: 'Ej.: Fondo de emergencia, Viaje a Japón, Auto nuevo',
              prefixIcon: Icon(Icons.flag_outlined, size: 18),
              counterText: '',
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _targetController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Importe objetivo',
              hintText: '0.00',
              prefixText: '${currency.symbol} ',
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _pickDeadline,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Fecha límite (opcional)',
                      prefixIcon: Icon(Icons.event_outlined, size: 18),
                    ),
                    child: Text(
                      _deadline == null
                          ? 'Sin fecha límite'
                          : formatDateLong(_deadline!),
                      style: context.textTheme.bodyMedium?.copyWith(
                        fontSize: 14,
                        color: _deadline == null ? context.mutedColor : null,
                      ),
                    ),
                  ),
                ),
              ),
              if (_deadline != null)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: IconButton(
                    tooltip: 'Quitar fecha límite',
                    onPressed: () => setState(() => _deadline = null),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              CategoryAvatar(
                icon: iconAt(_iconIndex),
                color: Color(_colorValue),
                size: 44,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Elige un color y un icono para identificar tu meta de un vistazo.',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: context.mutedColor,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SectionLabel('Color'),
          const SizedBox(height: 10),
          ColorPicker(
            selectedValue: _colorValue,
            onChanged: (value) => setState(() => _colorValue = value),
          ),
          const SizedBox(height: 16),
          _SectionLabel('Icono'),
          const SizedBox(height: 10),
          IconPicker(
            selectedIndex: _iconIndex,
            colorValue: _colorValue,
            onChanged: (value) => setState(() => _iconIndex = value),
          ),
          if (_error != null) DialogErrorText(_error!),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: context.mutedColor,
      ),
    );
  }
}
