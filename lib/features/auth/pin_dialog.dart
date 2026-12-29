import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/context_x.dart';
import '../../core/widgets/form_dialog.dart';
import '../../data/providers.dart';
import '../../domain/exceptions.dart';
import '../../domain/services/pin_hasher.dart';

enum PinDialogMode { set, change, disable }

/// Abre el diálogo para configurar, cambiar o desactivar el PIN de acceso.
Future<bool?> showPinDialog(
  BuildContext context, {
  required PinDialogMode mode,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => PinDialog(mode: mode),
  );
}

class PinDialog extends ConsumerStatefulWidget {
  const PinDialog({super.key, required this.mode});

  final PinDialogMode mode;

  @override
  ConsumerState<PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends ConsumerState<PinDialog> {
  final TextEditingController _currentController = TextEditingController();
  final TextEditingController _newController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  String? _error;
  bool _saving = false;

  PinDialogMode get _mode => widget.mode;
  bool get _needsCurrent => _mode != PinDialogMode.set;
  bool get _needsNew => _mode != PinDialogMode.disable;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String get _title => switch (_mode) {
        PinDialogMode.set => 'Configurar PIN de acceso',
        PinDialogMode.change => 'Cambiar PIN de acceso',
        PinDialogMode.disable => 'Desactivar PIN de acceso',
      };

  String get _subtitle => switch (_mode) {
        PinDialogMode.set =>
          'Elige un PIN de 6 dígitos. Se te pedirá cada vez que abras MoneyBox.',
        PinDialogMode.change =>
          'Introduce tu PIN actual y elige uno nuevo de 6 dígitos.',
        PinDialogMode.disable =>
          'Introduce tu PIN actual. La aplicación se abrirá directamente sin pedir código.',
      };

  String get _submitLabel => switch (_mode) {
        PinDialogMode.set => 'Activar PIN',
        PinDialogMode.change => 'Cambiar PIN',
        PinDialogMode.disable => 'Desactivar PIN',
      };

  Future<void> _save() async {
    if (_saving) return;
    final current = _currentController.text;
    final newPin = _newController.text;
    final confirmation = _confirmController.text;

    String? problem;
    if (_needsCurrent && !PinHasher.isValidFormat(current)) {
      problem = 'Introduce tu PIN actual de 6 dígitos.';
    } else if (_needsNew && !PinHasher.isValidFormat(newPin)) {
      problem = 'El PIN debe tener exactamente 6 dígitos.';
    } else if (_needsNew && newPin != confirmation) {
      problem = 'Los PIN no coinciden. Vuelve a escribirlo.';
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
      final dao = ref.read(databaseProvider).adminDao;
      if (_needsCurrent) {
        final valid = await dao.verifyPin(current);
        if (!mounted) return;
        if (!valid) {
          setState(() {
            _error = 'El PIN actual no es correcto.';
            _saving = false;
          });
          return;
        }
      }
      if (_mode == PinDialogMode.disable) {
        await dao.clearPin();
      } else {
        await dao.setPin(newPin);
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
          _error = 'No se pudo guardar el PIN: $error';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final destructive = _mode == PinDialogMode.disable;
    final colors = context.colors;

    return FormDialog(
      title: _title,
      subtitle: _subtitle,
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: colors.error,
                  foregroundColor: colors.onError,
                )
              : null,
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(destructive ? Icons.lock_open_rounded : Icons.lock_rounded, size: 18),
          label: Text(_submitLabel),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_needsCurrent) ...[
            _buildPinField(
              controller: _currentController,
              label: 'PIN actual',
              autofocus: true,
              action: TextInputAction.next,
            ),
            const SizedBox(height: 14),
          ],
          if (_needsNew) ...[
            _buildPinField(
              controller: _newController,
              label: _mode == PinDialogMode.change ? 'PIN nuevo' : 'PIN',
              autofocus: !_needsCurrent,
              action: TextInputAction.next,
            ),
            const SizedBox(height: 14),
            _buildPinField(
              controller: _confirmController,
              label: 'Confirmar PIN',
              action: TextInputAction.done,
              onSubmitted: _save,
            ),
            const SizedBox(height: 8),
            const Text(
              'El PIN debe tener exactamente 6 dígitos numéricos.',
              style: TextStyle(fontSize: 12.5, height: 1.35),
            ),
            const SizedBox(height: 6),
            Text(
              'Guarda tu PIN en un lugar seguro: si lo olvidas no podrás acceder a la aplicación.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          if (destructive) ...[
            const SizedBox(height: 8),
            Text(
              'Podrás volver a activarlo cuando quieras desde tu perfil.',
              style: TextStyle(fontSize: 12.5, height: 1.35, color: colors.onSurfaceVariant),
            ),
          ],
          if (_error != null) DialogErrorText(_error!),
        ],
      ),
    );
  }

  Widget _buildPinField({
    required TextEditingController controller,
    required String label,
    required TextInputAction action,
    bool autofocus = false,
    VoidCallback? onSubmitted,
  }) {
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      obscureText: true,
      keyboardType: TextInputType.number,
      maxLength: PinHasher.pinLength,
      textInputAction: action,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(PinHasher.pinLength),
      ],
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
        counterText: '',
      ),
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
      onFieldSubmitted: (_) {
        if (onSubmitted != null) {
          onSubmitted();
        } else {
          _save();
        }
      },
    );
  }
}
