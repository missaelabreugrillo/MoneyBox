import 'package:material_ui/material_ui.dart';

import '../../domain/models/enums.dart';

/// Textos e iconos para los tipos de transacción.
extension TransactionTypeX on TransactionType {
  String get label => switch (this) {
    TransactionType.income => 'Ingreso',
    TransactionType.expense => 'Gasto',
    TransactionType.transfer => 'Transferencia',
  };

  IconData get icon => switch (this) {
    TransactionType.income => Icons.south_west_rounded,
    TransactionType.expense => Icons.north_east_rounded,
    TransactionType.transfer => Icons.swap_horiz_rounded,
  };
}

/// Textos e iconos para los tipos de cuenta.
extension AccountTypeX on AccountType {
  String get label => switch (this) {
    AccountType.cash => 'Efectivo',
    AccountType.checking => 'Cuenta bancaria',
    AccountType.savings => 'Ahorros',
    AccountType.creditCard => 'Tarjeta de crédito',
    AccountType.investment => 'Inversión',
    AccountType.other => 'Otra',
  };

  IconData get icon => switch (this) {
    AccountType.cash => Icons.payments_outlined,
    AccountType.checking => Icons.account_balance_outlined,
    AccountType.savings => Icons.savings_outlined,
    AccountType.creditCard => Icons.credit_card,
    AccountType.investment => Icons.trending_up_rounded,
    AccountType.other => Icons.account_balance_wallet_outlined,
  };
}

/// Textos para las periodicidades de reglas recurrentes.
extension RecurrenceFrequencyX on RecurrenceFrequency {
  String get label => switch (this) {
    RecurrenceFrequency.weekly => 'Semanal',
    RecurrenceFrequency.monthly => 'Mensual',
    RecurrenceFrequency.yearly => 'Anual',
  };

  String get everyLabel => switch (this) {
    RecurrenceFrequency.weekly => 'Cada semana',
    RecurrenceFrequency.monthly => 'Cada mes',
    RecurrenceFrequency.yearly => 'Cada año',
  };
}
