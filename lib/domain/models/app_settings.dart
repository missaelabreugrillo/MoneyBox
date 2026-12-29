import '../../core/utils/money.dart';

/// Claves usadas en la tabla `settings`.
abstract final class SettingKeys {
  static const String currency = 'currency';
  static const String themeMode = 'theme_mode';

  /// Carpeta personalizada para las copias de seguridad. Vacío o ausente
  /// significa la carpeta predeterminada (`DatabasePaths.backupsDirectory`).
  static const String backupDirectory = 'backup_directory';
}

/// Modo de tema visual de la aplicación.
enum AppThemeMode { system, light, dark }

/// Ajustes de la aplicación ya interpretados.
class AppSettings {
  const AppSettings({
    this.currencyCode = 'USD',
    this.themeMode = AppThemeMode.system,
    this.backupDirectory,
  });

  final String currencyCode;
  final AppThemeMode themeMode;

  /// Carpeta personalizada para las copias, o `null` para la predeterminada.
  final String? backupDirectory;

  CurrencyOption get currency => currencyByCode(currencyCode);

  static const AppSettings defaults = AppSettings();

  factory AppSettings.fromMap(Map<String, String> map) {
    final rawBackupDirectory = map[SettingKeys.backupDirectory]?.trim() ?? '';
    return AppSettings(
      currencyCode: currencyByCode(map[SettingKeys.currency] ?? 'USD').code,
      themeMode: switch (map[SettingKeys.themeMode]) {
        'light' => AppThemeMode.light,
        'dark' => AppThemeMode.dark,
        _ => AppThemeMode.system,
      },
      backupDirectory:
          rawBackupDirectory.isEmpty ? null : rawBackupDirectory,
    );
  }

  AppSettings copyWith({
    String? currencyCode,
    AppThemeMode? themeMode,
    String? backupDirectory,
  }) {
    return AppSettings(
      currencyCode: currencyCode ?? this.currencyCode,
      themeMode: themeMode ?? this.themeMode,
      backupDirectory: backupDirectory ?? this.backupDirectory,
    );
  }
}
