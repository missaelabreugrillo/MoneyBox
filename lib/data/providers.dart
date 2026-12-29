import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/app_dates.dart';
import '../core/utils/database_paths.dart';
import '../core/utils/file_dialog.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/finance_models.dart';
import '../domain/services/backup_service.dart';
import '../domain/services/budget_calculator.dart';
import '../domain/services/dashboard_builder.dart';
import '../domain/services/finance_calculator.dart';
import '../domain/services/goal_calculator.dart';
import '../domain/services/report_builder.dart';
import 'database/app_database.dart';
import 'database/views.dart';

// ---------------------------------------------------------------------------
// Base de datos
// ---------------------------------------------------------------------------

/// Controla la instancia activa de la base de datos y permite crear copias de
/// seguridad o restaurarlas en caliente.
class DatabaseController extends Notifier<AppDatabase> {
  DatabaseController() : _provided = null;

  /// Usa una base de datos ya creada (la que abre `main()` o una en memoria
  /// para los tests).
  DatabaseController.withInstance(this._provided);

  final AppDatabase? _provided;
  AppDatabase? _current;

  @override
  AppDatabase build() {
    final db = _provided ?? AppDatabase.open(DatabasePaths.databaseFile);
    _current = db;
    ref.onDispose(() {
      _current?.close();
    });
    return db;
  }

  Future<File> createBackup() {
    final directory = ref.read(appSettingsProvider).backupDirectory;
    return BackupService.createBackup(state, directory: directory);
  }

  /// Restaura una copia de seguridad: cierra la conexión actual, sustituye el
  /// archivo de base de datos y abre una conexión nueva. Los providers que
  /// escuchan a la base de datos se reconstruyen solos.
  Future<void> restoreBackup(String backupPath) async {
    final old = state;
    await old.close();
    await BackupService.replaceDatabaseWithBackup(backupPath);
    final fresh = AppDatabase.open(DatabasePaths.databaseFile);
    _current = fresh;
    state = fresh;
    // El usuario ya está dentro de la aplicación: si la copia restaurada trae
    // un PIN, no le bloqueamos en mitad de la sesión.
    ref.read(sessionUnlockedProvider.notifier).unlock();
  }
}

final databaseProvider = NotifierProvider<DatabaseController, AppDatabase>(
  DatabaseController.new,
);

// ---------------------------------------------------------------------------
// Streams de la base de datos
// ---------------------------------------------------------------------------

final accountsProvider = StreamProvider<List<Account>>(
  (ref) => ref.watch(databaseProvider).accountsDao.watchAll(),
);

final categoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(databaseProvider).categoriesDao.watchAll(),
);

final transactionsProvider = StreamProvider<List<TransactionView>>(
  (ref) => ref.watch(databaseProvider).transactionsDao.watchAllViews(),
);

final budgetsProvider = StreamProvider<List<Budget>>(
  (ref) => ref.watch(databaseProvider).budgetsDao.watchAll(),
);

final goalsProvider = StreamProvider<List<SavingsGoal>>(
  (ref) => ref.watch(databaseProvider).goalsDao.watchGoals(),
);

final contributionsProvider = StreamProvider<List<GoalContribution>>(
  (ref) => ref.watch(databaseProvider).goalsDao.watchContributions(),
);

final recurringRulesProvider = StreamProvider<List<RecurringRule>>(
  (ref) => ref.watch(databaseProvider).recurringDao.watchAll(),
);

final settingsMapProvider = StreamProvider<Map<String, String>>(
  (ref) => ref.watch(databaseProvider).settingsDao.watchAll(),
);

/// Perfil del único administrador (nombre, foto y PIN opcional).
final adminProfileProvider = StreamProvider<AdminProfile?>(
  (ref) => ref.watch(databaseProvider).adminDao.watchProfile(),
);

/// Indica si la sesión actual está desbloqueada.
///
/// Empieza en `false` en cada arranque: si el administrador tiene PIN
/// configurado, la aplicación muestra la pantalla de bloqueo hasta que lo
/// introduce. Si no hay PIN, el bloqueo no se aplica.
class SessionUnlockedController extends Notifier<bool> {
  @override
  bool build() => false;

  void unlock() => state = true;

  void lock() => state = false;
}

final sessionUnlockedProvider =
    NotifierProvider<SessionUnlockedController, bool>(
  SessionUnlockedController.new,
);

/// Copia de seguridad disponible en disco junto a su tamaño.
class BackupEntry {
  const BackupEntry({required this.file, required this.sizeBytes});

  final File file;
  final int sizeBytes;
}

/// Selector nativo de carpetas. En la aplicación es `pickFolder`; las pruebas
/// lo sustituyen por uno falso para no abrir el diálogo de Windows.
final folderPickerProvider = Provider<FolderPicker>((ref) => pickFolder);

/// Carpeta efectiva donde se guardan las copias de seguridad: la personalizada
/// en Ajustes o la predeterminada.
final backupDirectoryProvider = Provider<String>((ref) {
  final configured = ref.watch(appSettingsProvider).backupDirectory;
  return BackupService.resolveDirectory(configured);
});

/// Lista de copias de seguridad existentes en la carpeta configurada, de la
/// más reciente a la más antigua. Se recalcula sola al cambiar la carpeta y
/// se puede invalidar con `ref.invalidate(backupsProvider)` para refrescarla
/// tras crear o eliminar una copia.
final backupsProvider = FutureProvider<List<BackupEntry>>((ref) async {
  final directory = ref.watch(backupDirectoryProvider);
  final files = await BackupService.listBackups(directory: directory);
  final entries = <BackupEntry>[];
  for (final file in files) {
    var size = 0;
    try {
      size = await file.length();
    } catch (_) {
      // Si el archivo desaparece entre medias se muestra con tamaño 0.
    }
    entries.add(BackupEntry(file: file, sizeBytes: size));
  }
  return entries;
});

// ---------------------------------------------------------------------------
// Utilidades para combinar varios AsyncValue
// ---------------------------------------------------------------------------

AsyncValue<T> combineAsync2<A, B, T>(
  AsyncValue<A> first,
  AsyncValue<B> second,
  T Function(A, B) combine,
) {
  for (final value in <AsyncValue<dynamic>>[first, second]) {
    if (value.hasError) {
      return AsyncValue.error(value.error!, value.stackTrace ?? StackTrace.current);
    }
  }
  if (!first.hasValue || !second.hasValue) return const AsyncValue.loading();
  return AsyncValue.data(combine(first.requireValue, second.requireValue));
}

AsyncValue<T> combineAsync3<A, B, C, T>(
  AsyncValue<A> first,
  AsyncValue<B> second,
  AsyncValue<C> third,
  T Function(A, B, C) combine,
) {
  for (final value in <AsyncValue<dynamic>>[first, second, third]) {
    if (value.hasError) {
      return AsyncValue.error(value.error!, value.stackTrace ?? StackTrace.current);
    }
  }
  if (!first.hasValue || !second.hasValue || !third.hasValue) {
    return const AsyncValue.loading();
  }
  return AsyncValue.data(
    combine(first.requireValue, second.requireValue, third.requireValue),
  );
}

// ---------------------------------------------------------------------------
// Providers derivados (se recalculan solos cuando cambian los datos)
// ---------------------------------------------------------------------------

/// Ajustes de la aplicación (moneda, tema...). Siempre tiene un valor.
final appSettingsProvider = Provider<AppSettings>((ref) {
  final map = ref.watch(settingsMapProvider).value ?? const <String, String>{};
  return AppSettings.fromMap(map);
});

/// Cuentas con su saldo calculado.
final accountsWithBalanceProvider = Provider<AsyncValue<List<AccountWithBalance>>>(
  (ref) => combineAsync2(
    ref.watch(accountsProvider),
    ref.watch(transactionsProvider),
    FinanceCalculator.accountsWithBalance,
  ),
);

/// Suma de los saldos de todas las cuentas.
final totalBalanceProvider = Provider<AsyncValue<int>>((ref) {
  final accounts = ref.watch(accountsWithBalanceProvider);
  if (accounts.hasError) {
    return AsyncValue.error(
      accounts.error!,
      accounts.stackTrace ?? StackTrace.current,
    );
  }
  if (!accounts.hasValue) return const AsyncValue.loading();
  // Las cuentas desactivadas quedan fuera del patrimonio mostrado.
  final total = accounts.requireValue
      .where((item) => item.account.isActive)
      .fold<int>(0, (sum, item) => sum + item.balanceCents);
  return AsyncValue.data(total);
});

/// Datos completos del panel principal.
final dashboardProvider = Provider<AsyncValue<DashboardData>>((ref) {
  final accounts = ref.watch(accountsWithBalanceProvider);
  final transactions = ref.watch(transactionsProvider);
  final categories = ref.watch(categoriesProvider);
  final budgets = ref.watch(budgetsProvider);
  final goals = ref.watch(goalsProvider);
  final contributions = ref.watch(contributionsProvider);
  final rules = ref.watch(recurringRulesProvider);

  final inputs = <AsyncValue<dynamic>>[
    accounts,
    transactions,
    categories,
    budgets,
    goals,
    contributions,
    rules,
  ];
  for (final value in inputs) {
    if (value.hasError) {
      return AsyncValue.error(value.error!, value.stackTrace ?? StackTrace.current);
    }
  }
  if (inputs.any((value) => !value.hasValue)) return const AsyncValue.loading();

  return AsyncValue.data(
    buildDashboard(
      accounts: [for (final item in accounts.requireValue) item.account],
      transactions: transactions.requireValue,
      categories: categories.requireValue,
      budgets: budgets.requireValue,
      goals: goals.requireValue,
      contributions: contributions.requireValue,
      rules: rules.requireValue,
      now: DateTime.now(),
    ),
  );
});

/// Metas con su progreso.
final goalsProgressProvider = Provider<AsyncValue<List<GoalProgress>>>(
  (ref) => combineAsync2(
    ref.watch(goalsProvider),
    ref.watch(contributionsProvider),
    (goals, contributions) =>
        GoalCalculator.progress(goals: goals, contributions: contributions),
  ),
);

/// Presupuestos de un mes concreto con el gasto real de cada categoría.
final budgetStatusesProvider =
    Provider.family<AsyncValue<List<BudgetStatus>>, MonthKey>((ref, month) {
  return combineAsync3(
    ref.watch(budgetsProvider),
    ref.watch(categoriesProvider),
    ref.watch(transactionsProvider),
    (budgets, categories, transactions) => BudgetCalculator.statuses(
      budgets: budgets,
      categories: categories,
      transactions: transactions,
      month: month,
    ),
  );
});

/// Informe agregado de un rango de fechas.
final reportProvider =
    Provider.family<AsyncValue<ReportData>, ReportRange>((ref, range) {
  return ref.watch(transactionsProvider).whenData(
        (transactions) => buildReport(
          transactions: transactions,
          start: range.start,
          endExclusive: range.endExclusive,
        ),
      );
});
