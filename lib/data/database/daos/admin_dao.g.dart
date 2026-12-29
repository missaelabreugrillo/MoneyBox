// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'admin_dao.dart';

// ignore_for_file: type=lint
mixin _$AdminDaoMixin on DatabaseAccessor<AppDatabase> {
  $AdminProfilesTable get adminProfiles => attachedDatabase.adminProfiles;
  AdminDaoManager get managers => AdminDaoManager(this);
}

class AdminDaoManager {
  final _$AdminDaoMixin _db;
  AdminDaoManager(this._db);
  $$AdminProfilesTableTableManager get adminProfiles =>
      $$AdminProfilesTableTableManager(_db.attachedDatabase, _db.adminProfiles);
}
