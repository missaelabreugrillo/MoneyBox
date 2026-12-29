import 'package:drift/drift.dart';

import '../../domain/models/enums.dart';

/// Cuentas (efectivo, banco, tarjeta, ahorros...).
///
/// El saldo NO se guarda: se calcula como [initialBalanceCents] más la suma de
/// todas las transacciones que afectan a la cuenta. Así nunca queda descuadrado.
class Accounts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get type => textEnum<AccountType>()();
  IntColumn get initialBalanceCents =>
      integer().withDefault(const Constant(0))();
  IntColumn get colorValue => integer().withDefault(const Constant(0xFF0F766E))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Perfil del único administrador de la aplicación.
///
/// Solo existe una fila (id = 1). La foto se guarda como bytes de imagen y el
/// PIN opcional como hash con sal (nunca en claro); si [pinHash] es null la
/// aplicación se abre sin pedir código.
class AdminProfiles extends Table {
  IntColumn get id => integer()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  BlobColumn get photo => blob().nullable()();
  TextColumn get pinHash => text().nullable()();
  TextColumn get pinSalt => text().nullable()();
  IntColumn get pinIterations => integer().withDefault(const Constant(0))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Categorías de ingresos y gastos.
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  TextColumn get type => textEnum<TransactionType>()();
  IntColumn get iconIndex => integer().withDefault(const Constant(0))();
  IntColumn get colorValue => integer().withDefault(const Constant(0xFF0F766E))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

/// Movimientos: ingresos, gastos y transferencias entre cuentas.
///
/// [amountCents] siempre es positivo; el signo lo determina [type].
/// En una transferencia, [accountId] es la cuenta de origen (sale dinero) y
/// [toAccountId] la de destino (entra dinero).
@TableIndex(name: 'idx_transactions_date', columns: {#date})
@TableIndex(name: 'idx_transactions_account', columns: {#accountId})
@TableIndex(name: 'idx_transactions_category', columns: {#categoryId})
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get type => textEnum<TransactionType>()();
  IntColumn get amountCents => integer()();
  IntColumn get accountId => integer().references(Accounts, #id)();
  IntColumn get toAccountId => integer().nullable().references(Accounts, #id)();
  IntColumn get categoryId => integer().nullable().references(Categories, #id)();
  DateTimeColumn get date => dateTime()();
  TextColumn get note => text().withDefault(const Constant(''))();
  IntColumn get recurringRuleId => integer().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Presupuesto mensual por categoría de gasto.
class Budgets extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get categoryId => integer().references(Categories, #id)();
  IntColumn get year => integer()();
  IntColumn get month => integer()();
  IntColumn get limitCents => integer()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {categoryId, year, month},
      ];
}

/// Metas de ahorro.
class SavingsGoals extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  IntColumn get targetCents => integer()();
  DateTimeColumn get deadline => dateTime().nullable()();
  IntColumn get colorValue => integer().withDefault(const Constant(0xFF16A34A))();
  IntColumn get iconIndex => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Aportes realizados a una meta de ahorro.
@TableIndex(name: 'idx_contributions_goal', columns: {#goalId})
class GoalContributions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get goalId => integer().references(SavingsGoals, #id)();
  IntColumn get amountCents => integer()();
  DateTimeColumn get date => dateTime()();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Reglas de ingresos o gastos periódicos (alquiler, salario, suscripciones...).
class RecurringRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get description => text().withLength(min: 1, max: 80)();
  TextColumn get type => textEnum<TransactionType>()();
  IntColumn get amountCents => integer()();
  IntColumn get accountId => integer().references(Accounts, #id)();
  IntColumn get categoryId => integer().nullable().references(Categories, #id)();
  TextColumn get frequency => textEnum<RecurrenceFrequency>()();
  DateTimeColumn get nextDate => dateTime()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Ajustes de la aplicación (pares clave/valor).
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
