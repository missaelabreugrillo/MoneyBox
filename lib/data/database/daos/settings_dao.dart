import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'settings_dao.g.dart';

@DriftAccessor(tables: [Settings])
class SettingsDao extends DatabaseAccessor<AppDatabase> with _$SettingsDaoMixin {
  SettingsDao(super.db);

  Stream<Map<String, String>> watchAll() {
    return select(settings).watch().map(
          (rows) => {for (final row in rows) row.key: row.value},
        );
  }

  Future<Map<String, String>> getAll() async {
    final rows = await select(settings).get();
    return {for (final row in rows) row.key: row.value};
  }

  Future<void> setValue(String key, String value) {
    return into(settings).insertOnConflictUpdate(
      SettingsCompanion(key: Value(key), value: Value(value)),
    );
  }

  Future<void> setValues(Map<String, String> values) async {
    await batch((batch) {
      for (final entry in values.entries) {
        batch.insert(
          settings,
          SettingsCompanion(key: Value(entry.key), value: Value(entry.value)),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }
}
