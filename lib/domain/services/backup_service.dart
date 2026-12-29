import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/utils/database_paths.dart';
import '../../data/database/app_database.dart';

/// Copias de seguridad de la base de datos.
///
/// Las copias se crean con `VACUUM INTO`, que produce un archivo SQLite
/// completo y consistente aunque la base esté en uso.
abstract final class BackupService {
  static const String _prefix = DatabasePaths.defaultBackupPrefix;
  static const String _legacyPrefix = DatabasePaths.legacyBackupPrefix;
  static const String _extension = '.sqlite';

  /// Carpeta efectiva de copias: la personalizada si tiene valor o la
  /// predeterminada (`%APPDATA%\MoneyBox\backups`) en caso contrario.
  static String resolveDirectory(String? configured) {
    final trimmed = configured?.trim() ?? '';
    return trimmed.isEmpty ? DatabasePaths.backupsDirectory : trimmed;
  }

  static Future<File> createBackup(
    AppDatabase db, {
    DateTime? now,
    String? directory,
  }) async {
    final dir = Directory(resolveDirectory(directory));
    await dir.create(recursive: true);
    final stamp = _timestamp(now ?? DateTime.now());
    var file = File(p.join(dir.path, '$_prefix$stamp$_extension'));
    var suffix = 1;
    while (await file.exists()) {
      file = File(p.join(dir.path, '$_prefix${stamp}_$suffix$_extension'));
      suffix++;
    }
    final escaped = file.path.replaceAll("'", "''");
    await db.customStatement("VACUUM INTO '$escaped'");
    return file;
  }

  /// Copias disponibles, de la más reciente a la más antigua.
  static Future<List<File>> listBackups({String? directory}) async {
    final dir = Directory(resolveDirectory(directory));
    if (!await dir.exists()) return const [];
    // Solo nombres con el formato money_box_yyyyMMdd_HHmmss[_n].sqlite.
    // También se aceptan las copias antiguas money_storage_* para que sigan
    // visibles y se puedan restaurar tras el cambio de nombre.
    final pattern = RegExp(
      r'^(?:money_box|money_storage)_\d{8}_\d{6}(_\d+)?\.sqlite$',
    );
    final files = await dir
        .list()
        .where((entity) =>
            entity is File && pattern.hasMatch(p.basename(entity.path)))
        .cast<File>()
        .toList();
    // Ordenamos por la marca de tiempo, no por el nombre completo, para que
    // las copias antiguas (prefijo money_storage_) queden en su sitio real.
    files.sort((a, b) => _sortKey(b).compareTo(_sortKey(a)));
    return files;
  }

  static String _sortKey(File file) {
    final name = p.basename(file.path);
    if (name.startsWith(_prefix)) return name.substring(_prefix.length);
    if (name.startsWith(_legacyPrefix)) {
      return name.substring(_legacyPrefix.length);
    }
    return name;
  }

  static Future<void> deleteBackup(File file) async {
    if (await file.exists()) await file.delete();
  }

  /// Sustituye la base de datos actual por una copia. La conexión existente
  /// debe haberse cerrado antes de llamar a este método.
  static Future<void> replaceDatabaseWithBackup(String backupPath) async {
    final dbFile = File(DatabasePaths.databaseFile);
    await dbFile.parent.create(recursive: true);
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      final file = File('${dbFile.path}$suffix');
      if (await file.exists()) await file.delete();
    }
    await File(backupPath).copy(dbFile.path);
  }

  static String describe(File file) {
    final name = p.basenameWithoutExtension(file.path);
    final raw = name.startsWith(_prefix)
        ? name.substring(_prefix.length)
        : name.startsWith(_legacyPrefix)
            ? name.substring(_legacyPrefix.length)
            : name;
    // Formato: yyyyMMdd_HHmmss (con posible sufijo _1, _2...)
    final match = RegExp(r'^(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})').firstMatch(raw);
    if (match == null) return name;
    final date = DateTime(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      int.parse(match.group(4)!),
      int.parse(match.group(5)!),
      int.parse(match.group(6)!),
    );
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)}/${date.year} ${two(date.hour)}:${two(date.minute)}:${two(date.second)}';
  }

  static String _timestamp(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}${two(date.month)}${two(date.day)}_'
        '${two(date.hour)}${two(date.minute)}${two(date.second)}';
  }
}
