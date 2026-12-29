import 'package:drift/drift.dart';

import '../../../domain/exceptions.dart';
import '../../../domain/models/enums.dart';
import '../app_database.dart';
import '../tables.dart';

part 'accounts_dao.g.dart';

@DriftAccessor(tables: [Accounts, Transactions, RecurringRules])
class AccountsDao extends DatabaseAccessor<AppDatabase> with _$AccountsDaoMixin {
  AccountsDao(super.db);

  Stream<List<Account>> watchAll() {
    return (select(accounts)..orderBy([(t) => OrderingTerm.asc(t.name)])).watch();
  }

  Future<List<Account>> getAll() {
    return (select(accounts)..orderBy([(t) => OrderingTerm.asc(t.name)])).get();
  }

  Future<int> createAccount({
    required String name,
    required AccountType type,
    required int initialBalanceCents,
    required int colorValue,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('El nombre de la cuenta es obligatorio.');
    }
    return into(accounts).insert(
      AccountsCompanion.insert(
        name: trimmed,
        type: type,
        initialBalanceCents: Value(initialBalanceCents),
        colorValue: Value(colorValue),
      ),
    );
  }

  Future<void> updateAccount({
    required int id,
    required String name,
    required AccountType type,
    required int initialBalanceCents,
    required int colorValue,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('El nombre de la cuenta es obligatorio.');
    }
    await (update(accounts)..where((t) => t.id.equals(id))).write(
      AccountsCompanion(
        name: Value(trimmed),
        type: Value(type),
        initialBalanceCents: Value(initialBalanceCents),
        colorValue: Value(colorValue),
      ),
    );
  }

  Future<void> setActive(int id, bool isActive) {
    return (update(accounts)..where((t) => t.id.equals(id)))
        .write(AccountsCompanion(isActive: Value(isActive)));
  }

  /// Una cuenta está en uso si tiene movimientos (como origen o destino) o
  /// reglas recurrentes asociadas.
  Future<bool> isInUse(int id) async {
    final usedInTransactions = await (select(transactions)
          ..where((t) => t.accountId.equals(id) | t.toAccountId.equals(id))
          ..limit(1))
        .get();
    if (usedInTransactions.isNotEmpty) return true;
    final usedInRules = await (select(recurringRules)
          ..where((t) => t.accountId.equals(id))
          ..limit(1))
        .get();
    return usedInRules.isNotEmpty;
  }

  Future<void> deleteAccount(int id) async {
    if (await isInUse(id)) throw const AccountInUseException();
    await (delete(accounts)..where((t) => t.id.equals(id))).go();
  }
}
