/// Tipos de movimiento que puede tener una transacción.
enum TransactionType { income, expense, transfer }

/// Tipos de cuenta que el usuario puede crear.
enum AccountType { cash, checking, savings, creditCard, investment, other }

/// Periodicidad de una regla recurrente.
enum RecurrenceFrequency { weekly, monthly, yearly }
