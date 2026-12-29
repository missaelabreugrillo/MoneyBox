import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/catalog.dart';
import '../../core/constants/labels.dart';
import '../../core/theme/context_x.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/form_dialog.dart';
import '../../core/widgets/pickers.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../domain/exceptions.dart';
import '../../domain/models/enums.dart';

/// Abre el formulario para crear una categoría o editar una existente.
///
/// Al crear se puede elegir entre categoría de gasto o de ingreso mediante
/// [initialType]. Al editar, el tipo se mantiene (los movimientos ya guardados
/// dependen de él).
Future<bool?> showCategoryDialog(
  BuildContext context, {
  Category? editing,
  TransactionType initialType = TransactionType.expense,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => CategoryDialog(editing: editing, initialType: initialType),
  );
}

int _defaultColorFor(TransactionType type) =>
    type == TransactionType.income ? 0xFF16A34A : 0xFFEA580C;

int _defaultIconFor(TransactionType type) =>
    iconIndexFor(type == TransactionType.income ? 'money' : 'cart');

class CategoryDialog extends ConsumerStatefulWidget {
  const CategoryDialog({
    super.key,
    this.editing,
    this.initialType = TransactionType.expense,
  });

  final Category? editing;
  final TransactionType initialType;

  @override
  ConsumerState<CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends ConsumerState<CategoryDialog> {
  late final TextEditingController _nameController;
  late TransactionType _type;
  late int _colorValue;
  late int _iconIndex;
  bool _colorTouched = false;
  bool _iconTouched = false;
  String? _error;
  bool _saving = false;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _nameController = TextEditingController(text: editing?.name ?? '');
    _type = editing?.type ?? widget.initialType;
    _colorValue = editing?.colorValue ?? _defaultColorFor(_type);
    _iconIndex = editing?.iconIndex ?? _defaultIconFor(_type);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _onTypeChanged(TransactionType type) {
    if (type == _type) return;
    setState(() {
      _type = type;
      // Mientras el usuario no haya elegido color o icono, proponemos unos
      // acordes al tipo (naranja para gastos, verde para ingresos).
      if (!_colorTouched) _colorValue = _defaultColorFor(type);
      if (!_iconTouched) _iconIndex = _defaultIconFor(type);
      _error = null;
    });
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      final dao = ref.read(databaseProvider).categoriesDao;
      if (_isEditing) {
        await dao.updateCategory(
          id: widget.editing!.id,
          name: name,
          iconIndex: _iconIndex,
          colorValue: _colorValue,
        );
      } else {
        await dao.createCategory(
          name: name,
          type: _type,
          iconIndex: _iconIndex,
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
          _error = 'No se pudo guardar la categoría: $error';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIncome = _type == TransactionType.income;
    final typeLabel = _type.label.toLowerCase();

    return FormDialog(
      title: _isEditing ? 'Editar categoría' : 'Nueva categoría',
      subtitle: _isEditing
          ? 'Cambia el nombre, el color o el icono. El tipo no se puede modificar.'
          : 'Las categorías te ayudan a clasificar tus ingresos y gastos.',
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
          label: Text(_isEditing ? 'Guardar cambios' : 'Crear categoría'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _nameController,
            autofocus: !_isEditing,
            maxLength: 40,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Nombre',
              hintText: isIncome
                  ? 'Ej.: Bonificaciones, Alquileres, Devoluciones'
                  : 'Ej.: Mascotas, Gimnasio, Suscripciones',
              prefixIcon: const Icon(Icons.label_outline_rounded, size: 18),
              counterText: '',
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onFieldSubmitted: (_) {
              if (!_saving) _save();
            },
          ),
          const SizedBox(height: 14),
          if (_isEditing)
            InputDecorator(
              decoration: InputDecoration(
                labelText: 'Tipo de categoría',
                prefixIcon: Icon(_type.icon, size: 18),
              ),
              child: Text(
                _type == TransactionType.income
                    ? 'Categoría de ingreso'
                    : 'Categoría de gasto',
                style: context.textTheme.bodyMedium?.copyWith(fontSize: 14),
              ),
            )
          else ...[
            Text(
              'Tipo de categoría',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.mutedColor,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<TransactionType>(
              segments: const [
                ButtonSegment(
                  value: TransactionType.expense,
                  icon: Icon(Icons.north_east_rounded, size: 17),
                  label: Text('Gasto'),
                ),
                ButtonSegment(
                  value: TransactionType.income,
                  icon: Icon(Icons.south_west_rounded, size: 17),
                  label: Text('Ingreso'),
                ),
              ],
              selected: {_type},
              showSelectedIcon: false,
              onSelectionChanged: (selection) => _onTypeChanged(selection.first),
            ),
          ],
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
                  'Así se verá tu categoría de $typeLabel en los movimientos, presupuestos e informes.',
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
            onChanged: (value) {
              _colorTouched = true;
              setState(() => _colorValue = value);
            },
          ),
          const SizedBox(height: 16),
          _SectionLabel('Icono'),
          const SizedBox(height: 10),
          IconPicker(
            selectedIndex: _iconIndex,
            colorValue: _colorValue,
            onChanged: (value) {
              _iconTouched = true;
              setState(() => _iconIndex = value);
            },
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
