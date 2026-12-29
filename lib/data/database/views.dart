import '../../domain/models/enums.dart';
import 'app_database.dart';

/// Una transacción junto con los datos "legibles" de las tablas relacionadas
/// (nombre de la cuenta, categoría, cuenta destino...). Es lo que consumen la
/// interfaz y los cálculos.
class TransactionView {
  const TransactionView({
    required this.tx,
    required this.accountName,
    required this.accountColorValue,
    this.categoryName,
    this.categoryIconIndex,
    this.categoryColorValue,
    this.toAccountName,
    this.toAccountColorValue,
  });

  final Transaction tx;
  final String accountName;
  final int accountColorValue;
  final String? categoryName;
  final int? categoryIconIndex;
  final int? categoryColorValue;
  final String? toAccountName;
  final int? toAccountColorValue;

  bool get isIncome => tx.type == TransactionType.income;
  bool get isExpense => tx.type == TransactionType.expense;
  bool get isTransfer => tx.type == TransactionType.transfer;
}
