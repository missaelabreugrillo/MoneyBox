import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/theme/context_x.dart';
import '../../core/utils/database_paths.dart';
import '../../core/utils/money.dart';
import '../../core/utils/platform_shell.dart';
import '../../core/widgets/admin_avatar.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/form_dialog.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/providers.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/services/backup_service.dart';
import '../../domain/services/csv_exporter.dart';
import '../profile/profile_dialog.dart';

/// Ajustes de la aplicación: apariencia, copias de seguridad y exportación.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _busyBackup = false;
  bool _busyExport = false;

  void _reloadBackups() {
    if (!mounted) return;
    ref.invalidate(backupsProvider);
  }

  Future<void> _saveSetting(String key, String value) async {
    try {
      await ref.read(databaseProvider).settingsDao.setValue(key, value);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  /// Pide al usuario una carpeta con el diálogo nativo de Windows y la guarda
  /// como carpeta de copias de seguridad. Si elige la predeterminada, quita
  /// la personalización.
  Future<void> _chooseBackupDirectory() async {
    final picker = ref.read(folderPickerProvider);
    final picked = await picker(
      title: 'Selecciona una carpeta para las copias de seguridad',
    );
    if (picked == null || !mounted) return;
    try {
      final dir = Directory(picked);
      await dir.create(recursive: true);
      // Comprobamos que se puede escribir antes de guardar la preferencia.
      final probe = File(p.join(dir.path, '.money_box_prueba'));
      await probe.writeAsString('ok');
      await probe.delete();
      final normalized = p.normalize(picked);
      final useDefault = p.equals(normalized, DatabasePaths.backupsDirectory);
      await ref
          .read(databaseProvider)
          .settingsDao
          .setValue(SettingKeys.backupDirectory, useDefault ? '' : normalized);
      if (!mounted) return;
      _reloadBackups();
      showAppSnack(
        context,
        useDefault
            ? 'Se usarán de nuevo las copias de la carpeta predeterminada.'
            : 'Carpeta de copias actualizada.',
      );
    } catch (error) {
      if (mounted) {
        showErrorSnack(context, 'No se pudo usar esa carpeta: $error');
      }
    }
  }

  Future<void> _useDefaultBackupDirectory() async {
    try {
      await ref
          .read(databaseProvider)
          .settingsDao
          .setValue(SettingKeys.backupDirectory, '');
      if (!mounted) return;
      _reloadBackups();
      showAppSnack(
        context,
        'Se usarán de nuevo las copias de la carpeta predeterminada.',
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openBackupsFolder() async {
    try {
      final dir = ref.read(backupDirectoryProvider);
      await Directory(dir).create(recursive: true);
      await openInFileExplorer(dir);
    } catch (error) {
      if (mounted) {
        showErrorSnack(context, 'No se pudo abrir la carpeta: $error');
      }
    }
  }

  Future<void> _createBackup() async {
    setState(() => _busyBackup = true);
    try {
      final file = await ref.read(databaseProvider.notifier).createBackup();
      if (!mounted) return;
      _reloadBackups();
      showAppSnack(context, 'Copia creada: ${p.basename(file.path)}');
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _deleteBackup(File file) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '¿Eliminar copia de seguridad?',
      message:
          'Se eliminará la copia del ${BackupService.describe(file)}. Tus datos actuales no se verán afectados.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (confirmed != true) return;
    try {
      await BackupService.deleteBackup(file);
      if (!mounted) return;
      _reloadBackups();
      showAppSnack(context, 'Copia de seguridad eliminada.');
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _restoreBackup(File file) async {
    final label = BackupService.describe(file);
    final confirmed = await showConfirmDialog(
      context,
      title: '¿Restaurar copia de seguridad?',
      message:
          'Se reemplazarán TODOS los datos actuales por los de la copia del $label. Antes de restaurar se guardará automáticamente una copia de tus datos actuales por si necesitas volver atrás.',
      confirmLabel: 'Restaurar',
      destructive: true,
      icon: Icons.restore_rounded,
    );
    if (confirmed != true || !mounted) return;

    final controller = ref.read(databaseProvider.notifier);
    try {
      // Red de seguridad: guardamos el estado actual antes de reemplazarlo.
      await controller.createBackup();
      await controller.restoreBackup(file.path);
      if (!mounted) return;
      _reloadBackups();
      showAppSnack(context, 'Copia restaurada correctamente.');
    } catch (error) {
      if (mounted) {
        showErrorSnack(context, 'No se pudo restaurar la copia: $error');
      }
    }
  }

  Future<void> _exportCsv() async {
    setState(() => _busyExport = true);
    try {
      final views = await ref
          .read(databaseProvider)
          .transactionsDao
          .getAllViews();
      final file = await CsvExporter.exportToFile(views);
      if (!mounted) return;
      await _showExportResult(file, views.length);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busyExport = false);
    }
  }

  Future<void> _showExportResult(File file, int count) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => FormDialog(
        title: 'Exportación completada',
        subtitle: count == 1
            ? 'Se exportó 1 movimiento.'
            : 'Se exportaron $count movimientos.',
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cerrar'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await openInFileExplorer(file.path);
            },
            icon: const Icon(Icons.folder_open_rounded, size: 18),
            label: const Text('Abrir carpeta'),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'El archivo CSV se ha guardado en:',
              style: dialogContext.textTheme.bodyMedium?.copyWith(
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: dialogContext.subtleFill,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: dialogContext.borderColor),
              ),
              child: SelectableText(
                file.path,
                style: const TextStyle(
                  fontFamily: 'Consolas',
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Puedes abrirlo con Excel o cualquier hoja de cálculo. Incluye fecha, tipo, categoría, cuentas, importe y nota de cada movimiento.',
              style: dialogContext.textTheme.bodySmall?.copyWith(
                color: dialogContext.mutedColor,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editProfile() async {
    final profile = ref.read(adminProfileProvider).value;
    if (profile == null) return;
    final saved = await showProfileDialog(context, profile: profile);
    if (saved == true && mounted) {
      showAppSnack(context, 'Perfil actualizado.');
    }
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '$bytes B';
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final backupsAsync = ref.watch(backupsProvider);
    final profileAsync = ref.watch(adminProfileProvider);
    final backupDirectory = ref.watch(backupDirectoryProvider);
    final usesCustomBackupDirectory =
        settings.backupDirectory != null &&
        settings.backupDirectory!.isNotEmpty;
    final colors = context.colors;

    return PageScaffold(
      title: 'Ajustes',
      subtitle: 'Personaliza la aplicación y protege tus datos.',
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FadeSlideIn(
              child: SectionCard(
                title: 'Perfil',
                subtitle: 'Datos del administrador. El PIN de acceso se configura dentro del perfil.',
                child: profileAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                  error: (error, _) => Text(
                    'No se pudo cargar el perfil: $error',
                    style: TextStyle(color: colors.error, fontSize: 13),
                  ),
                  data: (profile) {
                    if (profile == null) {
                      return Text(
                        'No se encontró el perfil del administrador.',
                        style: context.textTheme.bodySmall?.copyWith(
                          color: context.mutedColor,
                          fontSize: 13,
                        ),
                      );
                    }
                    final hasPin =
                        profile.pinHash != null && profile.pinSalt != null;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            AdminAvatar(
                              name: profile.name,
                              photo: profile.photo,
                              size: 64,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    profile.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.textTheme.titleMedium
                                        ?.copyWith(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Administrador · único usuario',
                                    style: context.textTheme.bodySmall
                                        ?.copyWith(
                                          color: context.mutedColor,
                                          fontSize: 12.5,
                                        ),
                                  ),
                                  const SizedBox(height: 3),
                                  Row(
                                    children: [
                                      Icon(
                                        hasPin
                                            ? Icons.lock_rounded
                                            : Icons.lock_open_rounded,
                                        size: 14,
                                        color: hasPin
                                            ? colors.primary
                                            : context.mutedColor,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          hasPin
                                              ? 'PIN de acceso activado (se pide al abrir la aplicación)'
                                              : 'Sin PIN de acceso (la aplicación se abre directamente)',
                                          style: context.textTheme.bodySmall
                                              ?.copyWith(
                                                color: hasPin
                                                    ? colors.primary
                                                    : context.mutedColor,
                                                fontSize: 12.5,
                                                fontWeight: hasPin
                                                    ? FontWeight.w600
                                                    : FontWeight.w400,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),
                            OutlinedButton.icon(
                              onPressed: _editProfile,
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('Editar perfil'),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 20),
            FadeSlideIn(
              delay: const Duration(milliseconds: 70),
              child: SectionCard(
                title: 'Apariencia',
                subtitle: 'Moneda y tema visual de la aplicación',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Moneda',
                                style: context.textTheme.bodyMedium?.copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Todos los importes se muestran con esta moneda. Cambiarla no convierte los valores que ya tienes registrados.',
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: context.mutedColor,
                                  fontSize: 12.5,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 24),
                        SizedBox(
                          width: 320,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              DropdownButtonFormField<String>(
                                initialValue: settings.currencyCode,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Moneda',
                                  prefixIcon: Icon(
                                    Icons.payments_outlined,
                                    size: 18,
                                  ),
                                ),
                                items: [
                                  for (final currency in kCurrencies)
                                    DropdownMenuItem(
                                      value: currency.code,
                                      child: Text(
                                        '${currency.code} · ${currency.name}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (value) async {
                                  if (value == null ||
                                      value == settings.currencyCode) {
                                    return;
                                  }
                                  await _saveSetting(
                                    SettingKeys.currency,
                                    value,
                                  );
                                  if (context.mounted) {
                                    showAppSnack(
                                      context,
                                      'Moneda actualizada.',
                                    );
                                  }
                                },
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Ejemplo: ${formatMoney(123456, currencyCode: settings.currencyCode)}',
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: context.mutedColor,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 30),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tema',
                                style: context.textTheme.bodyMedium?.copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Elige el aspecto claro, oscuro o deja que siga la configuración de Windows.',
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: context.mutedColor,
                                  fontSize: 12.5,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 24),
                        SegmentedButton<AppThemeMode>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: AppThemeMode.system,
                              label: Text('Sistema'),
                              icon: Icon(
                                Icons.brightness_auto_rounded,
                                size: 17,
                              ),
                            ),
                            ButtonSegment(
                              value: AppThemeMode.light,
                              label: Text('Claro'),
                              icon: Icon(Icons.light_mode_outlined, size: 17),
                            ),
                            ButtonSegment(
                              value: AppThemeMode.dark,
                              label: Text('Oscuro'),
                              icon: Icon(Icons.dark_mode_outlined, size: 17),
                            ),
                          ],
                          selected: {settings.themeMode},
                          onSelectionChanged: (selection) {
                            final mode = selection.first;
                            final value = switch (mode) {
                              AppThemeMode.system => 'system',
                              AppThemeMode.light => 'light',
                              AppThemeMode.dark => 'dark',
                            };
                            _saveSetting(SettingKeys.themeMode, value);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FadeSlideIn(
              delay: const Duration(milliseconds: 140),
              child: SectionCard(
                title: 'Datos y copias de seguridad',
                subtitle: 'Tu información se guarda solo en este equipo, en una base de datos SQLite.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                      decoration: BoxDecoration(
                        color: context.subtleFill,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: context.borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.folder_shared_outlined,
                                size: 19,
                                color: context.mutedColor,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            'Carpeta de copias de seguridad',
                                            style: context.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: context.mutedColor,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                        if (usesCustomBackupDirectory) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: colors.primary.withValues(
                                                alpha: context.isDark
                                                    ? 0.22
                                                    : 0.1,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              'Personalizada',
                                              style: TextStyle(
                                                color: colors.primary,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    SelectableText(
                                      backupDirectory,
                                      style: context.textTheme.bodySmall
                                          ?.copyWith(
                                            fontSize: 12.5,
                                            fontFamily: 'Consolas',
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      usesCustomBackupDirectory
                                          ? 'Las copias nuevas se guardan en esta carpeta y la lista muestra solo las copias que contiene. Las copias que ya tenías en la carpeta anterior no se mueven.'
                                          : 'Puedes elegir otra carpeta, por ejemplo una unidad externa o tu carpeta de OneDrive. La lista mostrará las copias de la carpeta elegida.',
                                      style: context.textTheme.bodySmall
                                          ?.copyWith(
                                            color: context.mutedColor,
                                            fontSize: 12,
                                            height: 1.4,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.end,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _chooseBackupDirectory,
                                icon: const Icon(
                                  Icons.drive_folder_upload_outlined,
                                  size: 17,
                                ),
                                label: const Text('Cambiar carpeta...'),
                              ),
                              if (usesCustomBackupDirectory)
                                TextButton.icon(
                                  onPressed: _useDefaultBackupDirectory,
                                  icon: const Icon(
                                    Icons.settings_backup_restore_rounded,
                                    size: 17,
                                  ),
                                  label: const Text('Usar predeterminada'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed: _busyBackup ? null : _createBackup,
                          icon: _busyBackup
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.backup_outlined, size: 18),
                          label: const Text('Crear copia de seguridad'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busyExport ? null : _exportCsv,
                          icon: _busyExport
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.table_view_rounded, size: 18),
                          label: const Text('Exportar movimientos a CSV'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _openBackupsFolder,
                          icon: const Icon(Icons.folder_open_rounded, size: 18),
                          label: const Text('Abrir carpeta de copias'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Copias de seguridad',
                            style: context.textTheme.bodyMedium?.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Actualizar lista',
                          onPressed: _reloadBackups,
                          icon: const Icon(Icons.refresh_rounded, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Las copias se guardan en la carpeta indicada arriba. Puedes restaurar cualquiera de las que aparecen en la lista: se reemplazarán todos los datos actuales por los de la copia.',
                      style: context.textTheme.bodySmall?.copyWith(
                        color: context.mutedColor,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    backupsAsync.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ),
                      error: (error, _) => Text(
                        'No se pudieron leer las copias de seguridad: $error',
                        style: TextStyle(color: colors.error, fontSize: 13),
                      ),
                      data: (backups) {
                        if (backups.isEmpty) {
                          return Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: context.subtleFill,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: context.borderColor),
                            ),
                            child: Text(
                              'Todavía no has creado ninguna copia de seguridad. Crea una para proteger tus datos ante cualquier imprevisto.',
                              style: context.textTheme.bodySmall?.copyWith(
                                color: context.mutedColor,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                          );
                        }
                        return Column(
                          children: [
                            for (final backup in backups)
                              Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                                decoration: BoxDecoration(
                                  color: context.subtleFill,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: context.borderColor,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: colors.primary.withValues(
                                          alpha: context.isDark ? 0.22 : 0.1,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        Icons.archive_outlined,
                                        size: 18,
                                        color: colors.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            BackupService.describe(backup.file),
                                            style: context.textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${p.basename(backup.file.path)} · ${_formatBytes(backup.sizeBytes)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: context.mutedColor,
                                                  fontSize: 11.5,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _restoreBackup(backup.file),
                                      icon: const Icon(
                                        Icons.restore_rounded,
                                        size: 17,
                                      ),
                                      label: const Text('Restaurar'),
                                    ),
                                    const SizedBox(width: 2),
                                    IconButton(
                                      tooltip: 'Eliminar copia',
                                      color: colors.error,
                                      onPressed: () =>
                                          _deleteBackup(backup.file),
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 19,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FadeSlideIn(
              delay: const Duration(milliseconds: 210),
              child: SectionCard(
                title: 'Acerca de MoneyBox',
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppLogo(size: 44),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MoneyBox 1.0.2',
                            style: context.textTheme.bodyMedium?.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Aplicación de finanzas personales para Windows. Funciona sin conexión y guarda todos tus datos localmente en SQLite: nada sale de tu equipo.',
                            style: context.textTheme.bodySmall?.copyWith(
                              color: context.mutedColor,
                              fontSize: 12.5,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
