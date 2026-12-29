import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_box/core/utils/database_paths.dart';
import 'package:money_box/data/database/app_database.dart';
import 'package:money_box/data/providers.dart';
import 'package:money_box/domain/models/app_settings.dart';
import 'package:money_box/domain/models/enums.dart';
import 'package:money_box/domain/services/backup_service.dart';
import 'package:path/path.dart' as p;

void main() {
  late AppDatabase db;
  late Directory tempDir;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    tempDir = await Directory.systemTemp.createTemp('money_box_backup_');
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  group('BackupService', () {
    test('crea una copia con VACUUM INTO que contiene los datos reales', () async {
      await db.accountsDao.createAccount(
        name: 'Banco',
        type: AccountType.checking,
        initialBalanceCents: 50000,
        colorValue: 0xFF2563EB,
      );

      final file = await BackupService.createBackup(
        db,
        now: DateTime(2026, 3, 15, 10, 30, 5),
        directory: tempDir.path,
      );

      expect(p.basename(file.path), 'money_box_20260315_103005.sqlite');
      expect(await file.exists(), isTrue);
      expect(await file.length(), greaterThan(0));

      // La copia es una base SQLite completa y consultable.
      final restored = AppDatabase.open(file.path);
      try {
        final accounts = await restored.accountsDao.getAll();
        expect(accounts.map((a) => a.name), containsAll(['Efectivo', 'Banco']));
        final categories = await restored.categoriesDao.getAll();
        expect(categories, hasLength(15));
      } finally {
        await restored.close();
      }
    });

    test('no sobrescribe copias con la misma marca de tiempo', () async {
      final now = DateTime(2026, 3, 15, 10, 30, 5);
      final first = await BackupService.createBackup(db, now: now, directory: tempDir.path);
      final second = await BackupService.createBackup(db, now: now, directory: tempDir.path);
      final third = await BackupService.createBackup(db, now: now, directory: tempDir.path);

      expect(p.basename(first.path), 'money_box_20260315_103005.sqlite');
      expect(p.basename(second.path), 'money_box_20260315_103005_1.sqlite');
      expect(p.basename(third.path), 'money_box_20260315_103005_2.sqlite');
    });

    test('lista las copias de la más reciente a la más antigua e ignora otros archivos', () async {
      final older = await BackupService.createBackup(
        db,
        now: DateTime(2026, 1, 2, 8, 0, 0),
        directory: tempDir.path,
      );
      final newer = await BackupService.createBackup(
        db,
        now: DateTime(2026, 3, 15, 10, 30, 5),
        directory: tempDir.path,
      );
      final suffixed = await BackupService.createBackup(
        db,
        now: DateTime(2026, 3, 15, 10, 30, 5),
        directory: tempDir.path,
      );
      await File(p.join(tempDir.path, 'notas.txt')).writeAsString('no es una copia');
      await File(p.join(tempDir.path, 'money_box_manual.sqlite')).writeAsString('x');
      await Directory(p.join(tempDir.path, 'money_box_carpeta.sqlite')).create();
      // Una copia de la versión anterior (MoneyStorage) debe seguir viéndose
      // y ordenarse por su fecha, no por su prefijo.
      await File(p.join(tempDir.path, 'money_storage_20250601_090000.sqlite'))
          .writeAsString('x');

      final backups = await BackupService.listBackups(directory: tempDir.path);
      expect(
        backups.map((file) => p.basename(file.path)),
        [
          'money_box_20260315_103005_1.sqlite',
          'money_box_20260315_103005.sqlite',
          'money_box_20260102_080000.sqlite',
          'money_storage_20250601_090000.sqlite',
        ],
      );
      final names = backups.map((file) => p.basename(file.path)).toSet();
      expect(names, {
        p.basename(older.path),
        p.basename(newer.path),
        p.basename(suffixed.path),
        'money_storage_20250601_090000.sqlite',
      });
    });

    test('listBackups devuelve lista vacía si la carpeta no existe', () async {
      final missing = p.join(tempDir.path, 'no_existe');
      expect(await BackupService.listBackups(directory: missing), isEmpty);
    });

    test('resolveDirectory usa la carpeta personalizada o la predeterminada', () {
      final custom = p.join(tempDir.path, 'mis_copias');
      expect(BackupService.resolveDirectory(custom), custom);
      expect(BackupService.resolveDirectory('  $custom  '), custom);
      expect(
        BackupService.resolveDirectory(null),
        DatabasePaths.backupsDirectory,
      );
      expect(
        BackupService.resolveDirectory('   '),
        DatabasePaths.backupsDirectory,
      );
    });

    test('crea y lista copias en una carpeta personalizada distinta', () async {
      final custom = Directory(p.join(tempDir.path, 'otra_carpeta'));
      // La carpeta aún no existe: createBackup debe crearla.
      final file = await BackupService.createBackup(db, directory: custom.path);
      expect(p.dirname(file.path), custom.path);
      expect(await file.exists(), isTrue);

      final listed = await BackupService.listBackups(directory: custom.path);
      expect(listed.map((f) => f.path), [file.path]);
      // La carpeta predeterminada de pruebas sigue vacía.
      expect(await BackupService.listBackups(directory: tempDir.path), isEmpty);
    });

    test('DatabaseController.createBackup usa la carpeta configurada en Ajustes', () async {
      final controllerDb = AppDatabase(NativeDatabase.memory());
      final custom = p.join(tempDir.path, 'configurada');
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWith(
            () => DatabaseController.withInstance(controllerDb),
          ),
          appSettingsProvider.overrideWithValue(
            AppSettings(backupDirectory: custom),
          ),
        ],
      );
      try {
        final file =
            await container.read(databaseProvider.notifier).createBackup();
        expect(p.dirname(file.path), custom);
        expect(await file.exists(), isTrue);
        expect(await BackupService.listBackups(directory: custom), hasLength(1));
        expect(await BackupService.listBackups(directory: tempDir.path), isEmpty);
      } finally {
        container.dispose();
      }
    });

    test('describe formatea la fecha y hora del nombre del archivo', () {
      expect(
        BackupService.describe(File(r'C:\backups\money_box_20260315_103005.sqlite')),
        '15/03/2026 10:30:05',
      );
      expect(
        BackupService.describe(File(r'C:\backups\money_box_20260315_103005_1.sqlite')),
        '15/03/2026 10:30:05',
      );
      // Las copias antiguas con el prefijo money_storage_ se describen igual.
      expect(
        BackupService.describe(File(r'C:\backups\money_storage_20250601_090000.sqlite')),
        '01/06/2025 09:00:00',
      );
      expect(
        BackupService.describe(File(r'C:\backups\personalizada.sqlite')),
        'personalizada',
      );
    });

    test('elimina una copia existente y no falla si ya no existe', () async {
      final file = await BackupService.createBackup(db, directory: tempDir.path);
      expect(await file.exists(), isTrue);
      await BackupService.deleteBackup(file);
      expect(await file.exists(), isFalse);
      await BackupService.deleteBackup(file); // no lanza
      expect(await BackupService.listBackups(directory: tempDir.path), isEmpty);
    });
  });
}
