import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/context_x.dart';
import '../../core/utils/file_dialog.dart';
import '../../core/utils/image_validation.dart';
import '../../core/widgets/admin_avatar.dart';
import '../../core/widgets/form_dialog.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../domain/exceptions.dart';
import '../auth/pin_dialog.dart';

/// Abre el formulario para editar el nombre, la foto y el PIN del administrador.
Future<bool?> showProfileDialog(BuildContext context, {AdminProfile? profile}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => ProfileDialog(profile: profile),
  );
}

class ProfileDialog extends ConsumerStatefulWidget {
  const ProfileDialog({super.key, this.profile});

  final AdminProfile? profile;

  @override
  ConsumerState<ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends ConsumerState<ProfileDialog> {
  late final TextEditingController _nameController;
  Uint8List? _photo;
  String? _error;
  bool _saving = false;
  bool _readingPhoto = false;
  String? _pinNotice;

  bool get _busy => _saving || _readingPhoto;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile?.name ?? '');
    _photo = widget.profile?.photo;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final path = await pickImageFile();
    if (path == null || !mounted) return;
    setState(() {
      _readingPhoto = true;
      _error = null;
    });
    try {
      final file = File(path);
      final length = await file.length();
      if (!mounted) return;
      if (length > maxProfilePhotoBytes) {
        setState(() {
          _readingPhoto = false;
          _error = 'La imagen no puede superar los 4 MB.';
        });
        return;
      }
      final bytes = await file.readAsBytes();
      final problem = validateProfilePhoto(bytes);
      if (!mounted) return;
      setState(() {
        _readingPhoto = false;
        if (problem != null) {
          _error = problem;
        } else {
          _photo = bytes;
          _error = null;
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _readingPhoto = false;
          _error = 'No se pudo leer la imagen: $error';
        });
      }
    }
  }

  void _removePhoto() {
    setState(() {
      _photo = null;
      _error = null;
    });
  }

  /// Activa, cambia o desactiva el PIN sin cerrar el perfil. El cambio se
  /// guarda al momento (no hace falta pulsar «Guardar cambios»).
  Future<void> _managePin(PinDialogMode mode) async {
    final saved = await showPinDialog(context, mode: mode);
    if (saved != true || !mounted) return;
    // El administrador ya está dentro de la aplicación: la sesión sigue
    // desbloqueada aunque acabe de activar o cambiar el PIN.
    ref.read(sessionUnlockedProvider.notifier).unlock();
    setState(() {
      _pinNotice = switch (mode) {
        PinDialogMode.set => 'PIN activado. Se pedirá al abrir la aplicación.',
        PinDialogMode.change => 'PIN actualizado.',
        PinDialogMode.disable =>
          'PIN desactivado. La aplicación se abrirá sin pedir código.',
      };
    });
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'El nombre es obligatorio.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(databaseProvider).adminDao.updateProfile(
            name: name,
            photo: _photo,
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
          _error = 'No se pudo guardar el perfil: $error';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final liveProfile = ref.watch(adminProfileProvider).value;
    final hasPin =
        liveProfile?.pinHash != null && liveProfile?.pinSalt != null;

    return FormDialog(
      title: 'Perfil de administrador',
      subtitle:
          'Único usuario de MoneyBox. Aquí puedes cambiar tu nombre, tu foto y el PIN de acceso.',
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_rounded, size: 18),
          label: const Text('Guardar cambios'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: AdminAvatar(
              name: _nameController.text,
              photo: _photo,
              size: 96,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickPhoto,
                icon: _readingPhoto
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.photo_camera_outlined, size: 18),
                label: Text(_photo == null ? 'Elegir foto...' : 'Cambiar foto...'),
              ),
              if (_photo != null)
                TextButton.icon(
                  onPressed: _busy ? null : _removePhoto,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Quitar foto'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Formatos: $profilePhotoFormatsLabel. Tamaño máximo: 4 MB.',
            textAlign: TextAlign.center,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.mutedColor,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 18),
          TextFormField(
            controller: _nameController,
            autofocus: true,
            maxLength: 60,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nombre',
              hintText: 'Ej.: María López',
              prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
              counterText: '',
            ),
            onChanged: (_) {
              setState(() => _error = null);
            },
            onFieldSubmitted: (_) {
              if (!_busy) _save();
            },
          ),
          if (_error != null) DialogErrorText(_error!),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.subtleFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      hasPin ? Icons.lock_rounded : Icons.lock_open_rounded,
                      size: 20,
                      color: hasPin
                          ? context.colors.primary
                          : context.mutedColor,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PIN de acceso',
                            style: context.textTheme.bodyMedium?.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            hasPin
                                ? 'Activado: se pide un PIN de 6 dígitos al abrir MoneyBox.'
                                : 'Desactivado: la aplicación se abre sin pedir código.',
                            style: context.textTheme.bodySmall?.copyWith(
                              color: context.mutedColor,
                              fontSize: 12.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (hasPin) ...[
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _managePin(PinDialogMode.change),
                        icon: const Icon(Icons.password_rounded, size: 18),
                        label: const Text('Cambiar PIN'),
                      ),
                      TextButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _managePin(PinDialogMode.disable),
                        icon: const Icon(Icons.lock_open_rounded, size: 18),
                        label: const Text('Desactivar PIN'),
                      ),
                    ] else
                      OutlinedButton.icon(
                        onPressed:
                            _busy ? null : () => _managePin(PinDialogMode.set),
                        icon: const Icon(Icons.lock_outline_rounded, size: 18),
                        label: const Text('Activar PIN'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'El PIN se guarda al momento. El nombre y la foto, al pulsar «Guardar cambios».',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: context.mutedColor,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
                if (_pinNotice != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: context.colors.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _pinNotice!,
                          style: context.textTheme.bodySmall?.copyWith(
                            color: context.colors.primary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
