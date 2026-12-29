import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../../domain/models/enums.dart';
import 'daos/accounts_dao.dart';
import 'daos/admin_dao.dart';
import 'daos/budgets_dao.dart';
import 'daos/categories_dao.dart';
import 'daos/goals_dao.dart';
import 'daos/recurring_dao.dart';
import 'daos/settings_dao.dart';
import 'daos/transactions_dao.dart';
import 'seed_data.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// Base de datos SQLite de MoneyBox.
///
/// Drift genera a partir de esta clase el código (`app_database.g.dart`) con
/// las tablas tipadas y los getters de los DAOs (`accountsDao`, etc.).
@DriftDatabase(
  tables: [
    Accounts,
    Categories,
    Transactions,
    Budgets,
    SavingsGoals,
    GoalContributions,
    RecurringRules,
    Settings,
    AdminProfiles,
  ],
  daos: [
    AccountsDao,
    CategoriesDao,
    TransactionsDao,
    BudgetsDao,
    GoalsDao,
    RecurringDao,
    SettingsDao,
    AdminDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Constructor usado en tests (por ejemplo con `NativeDatabase.memory()`).
  AppDatabase(super.e);

  /// Abre (o crea) la base de datos en [path]. El trabajo pesado de SQLite se
  /// ejecuta en un isolate aparte para que la interfaz no se congele.
  factory AppDatabase.open(String path) {
    return AppDatabase(NativeDatabase.createInBackground(File(path)));
  }

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (migrator) async {
          await migrator.createAll();
          await seedDefaults(this);
        },
        onUpgrade: (migrator, from, to) async {
          // v2: perfil del administrador (nombre, foto y PIN opcional).
          if (from < 2) {
            await migrator.createTable(adminProfiles);
            await adminDao.ensureProfile();
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
