import 'package:drift/drift.dart';

import '../../../core/utils/app_dates.dart';
import '../../../domain/exceptions.dart';
import '../../../domain/models/enums.dart';
import '../app_database.dart';
import '../tables.dart';
import '../views.dart';

part 'transactions_dao.g.dart';

@DriftAccessor(tables: [Transactions, Accounts, Categories])
class TransactionsDao extends DatabaseAccessor<AppDatabase> with _$TransactionsDaoMixin {
  TransactionsDao(super.db);

  /// Todas las transacciones con los datos de cuenta y categoría ya resueltos.
  Stream<List<TransactionView>> watchAllViews() {
    final built = _buildViewsQuery();
    return built.query.watch().map((rows) => _mapRows(rows, built.toAccounts));
  }

  Future<List<TransactionView>> getAllViews() async {
    final built = _buildViewsQuery();
    final rows = await built.query.get();
    return _mapRows(rows, built.toAccounts);
  }

  ({
    JoinedSelectStatement<HasResultSet, dynamic> query,
    TableInfo<Accounts, Account> toAccounts,
  }) _buildViewsQuery() {
    final toAccounts = alias(accounts, 'to_accounts');
    final query = select(transactions).join([
      innerJoin(accounts, accounts.id.equalsExp(transactions.accountId)),
      leftOuterJoin(categories, categories.id.equalsExp(transactions.categoryId)),
      leftOuterJoin(toAccounts, toAccounts.id.equalsExp(transactions.toAccountId)),
    ]);
    query.orderBy([
      OrderingTerm.desc(transactions.date),
      OrderingTerm.desc(transactions.id),
    ]);
    return (query: query, toAccounts: toAccounts);
  }

  List<TransactionView> _mapRows(
    List<TypedResult> rows,
    TableInfo<Accounts, Account> toAccounts,
  ) {
    return rows.map((row) {
      final tx = row.readTable(transactions);
      final account = row.readTable(accounts);
      final category = row.readTableOrNull(categories);
      final toAccount = row.readTableOrNull(toAccounts);
      return TransactionView(
        tx: tx,
        accountName: account.name,
        accountColorValue: account.colorValue,
        categoryName: category?.name,
        categoryIconIndex: category?.iconIndex,
        categoryColorValue: category?.colorValue,
        toAccountName: toAccount?.name,
        toAccountColorValue: toAccount?.colorValue,
      );
    }).toList(growable: false);
  }

  void _validate({
    required TransactionType type,
    required int amountCents,
    required int accountId,
    int? toAccountId,
  }) {
    if (amountCents <= 0) {
      throw const ValidationException('El importe debe ser mayor que cero.');
    }
    if (type == TransactionType.transfer) {
      if (toAccountId == null) {
        throw const ValidationException('Selecciona una cuenta de destino.');
      }
      if (toAccountId == accountId) {
        throw const ValidationException(
          'La cuenta de origen y la de destino deben ser diferentes.',
        );
      }
    }
  }

  Future<int> createTransaction({
    required TransactionType type,
    required int amountCents,
    required int accountId,
    int? toAccountId,
    int? categoryId,
    required DateTime date,
    String note = '',
    int? recurringRuleId,
  }) async {
    _validate(type: type, amountCents: amountCents, accountId: accountId, toAccountId: toAccountId);
    return into(transactions).insert(
      TransactionsCompanion.insert(
        type: type,
        amountCents: amountCents,
        accountId: accountId,
        toAccountId: Value(type == TransactionType.transfer ? toAccountId : null),
        categoryId: Value(type == TransactionType.transfer ? null : categoryId),
        date: dateOnly(date),
        note: Value(note.trim()),
        recurringRuleId: Value(recurringRuleId),
      ),
    );
  }

  Future<void> updateTransaction({
    required int id,
    required TransactionType type,
    required int amountCents,
    required int accountId,
    int? toAccountId,
    int? categoryId,
    required DateTime date,
    required String note,
  }) async {
    _validate(type: type, amountCents: amountCents, accountId: accountId, toAccountId: toAccountId);
    final affected = await (update(transactions)..where((t) => t.id.equals(id))).write(
      TransactionsCompanion(
        type: Value(type),
        amountCents: Value(amountCents),
        accountId: Value(accountId),
        toAccountId: Value(type == TransactionType.transfer ? toAccountId : null),
        categoryId: Value(type == TransactionType.transfer ? null : categoryId),
        date: Value(dateOnly(date)),
        note: Value(note.trim()),
      ),
    );
    if (affected == 0) {
      throw const ValidationException('La transacción ya no existe.');
    }
  }

  Future<void> deleteTransaction(int id) async {
    await (delete(transactions)..where((t) => t.id.equals(id))).go();
  }
}
