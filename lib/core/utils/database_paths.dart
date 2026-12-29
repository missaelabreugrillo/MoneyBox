import 'dart:io';

import 'package:path/path.dart' as p;

/// Rutas donde MoneyBox guarda sus datos.
///
/// En Windows los datos viven en `%APPDATA%\MoneyBox\`, de modo que no se
/// mezclan con los documentos del usuario y sobreviven a actualizaciones.
abstract final class DatabasePaths {
  static const String appName = 'MoneyBox';
  static const String _legacyAppName = 'MoneyStorage';
  static const String _databaseName = 'money_box.sqlite';
  static const String _legacyDatabaseName = 'money_storage.sqlite';
  static const String defaultBackupPrefix = 'money_box_';
  static const String legacyBackupPrefix = 'money_storage_';

  static String get dataDirectory {
    final appData = Platform.environment['APPDATA'];
    if (Platform.isWindows && appData != null && appData.isNotEmpty) {
      return p.join(appData, appName);
    }
    final home = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.current.path;
    return p.join(home, '.money_box');
  }

  static String get databaseFile => p.join(dataDirectory, _databaseName);

  static String get backupsDirectory => p.join(dataDirectory, 'backups');

  /// Carpeta usada por versiones anteriores de la aplicación (MoneyStorage).
  static String get _legacyDataDirectory {
    final appData = Platform.environment['APPDATA'];
    if (Platform.isWindows && appData != null && appData.isNotEmpty) {
      return p.join(appData, _legacyAppName);
    }
    final home = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.current.path;
    return p.join(home, '.money_storage');
  }

  static String get _legacyDatabaseFile =>
      p.join(_legacyDataDirectory, _legacyDatabaseName);

  static Future<void> ensureDirectories() async {
    await Directory(dataDirectory).create(recursive: true);
    await Directory(backupsDirectory).create(recursive: true);
    await _migrateLegacyData();
  }

  /// Si existe una instalación anterior de MoneyStorage y todavía no hay una
  /// base de MoneyBox, copia la base (con sus archivos WAL/SHM) y las copias
  /// de seguridad predeterminadas a las rutas nuevas. La carpeta antigua no se
  /// borra. Si algo falla a medias se limpia lo copiado para reintentarlo en
  /// el siguiente arranque, sin impedir que la aplicación abra.
  static Future<void> _migrateLegacyData() async {
    if (p.equals(_legacyDataDirectory, dataDirectory)) return;
    if (await File(databaseFile).exists()) return;
    if (!await File(_legacyDatabaseFile).exists()) return;
    try {
      for (final suffix in ['', '-wal', '-shm']) {
        final source = File('$_legacyDatabaseFile$suffix');
        if (await source.exists()) {
          await source.copy('$databaseFile$suffix');
        }
      }
      await _copyLegacyBackups();
    } on FileSystemException {
      for (final suffix in ['', '-wal', '-shm']) {
        try {
          final partial = File('$databaseFile$suffix');
          if (await partial.exists()) await partial.delete();
        } on FileSystemException {
          // Sin permisos para limpiar: se dejará como está.
        }
      }
    }
  }

  static Future<void> _copyLegacyBackups() async {
    final legacyBackups = Directory(p.join(_legacyDataDirectory, 'backups'));
    if (!await legacyBackups.exists()) return;
    final pattern = RegExp(r'^\d{8}_\d{6}(?:_\d+)?\.sqlite$');
    await for (final entity in legacyBackups.list()) {
      if (entity is! File) continue;
      final rest = p.basename(entity.path);
      if (!rest.startsWith(legacyBackupPrefix)) continue;
      final stamp = rest.substring(legacyBackupPrefix.length);
      if (!pattern.hasMatch(stamp)) continue;
      final target = File(p.join(backupsDirectory, '$defaultBackupPrefix$stamp'));
      if (!await target.exists()) {
        await entity.copy(target.path);
      }
    }
  }
}
