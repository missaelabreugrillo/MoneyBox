import 'package:drift/drift.dart';

import '../../core/constants/catalog.dart';
import '../../domain/models/enums.dart';
import 'app_database.dart';
import 'daos/admin_dao.dart';

/// Datos iniciales que se insertan la primera vez que se crea la base de datos:
/// un catálogo de categorías habituales y una cuenta "Efectivo" a cero.
Future<void> seedDefaults(AppDatabase db) async {
  const expenseCategories = [
    ('Comida', 'restaurant', 0xFFEA580C),
    ('Supermercado', 'cart', 0xFF16A34A),
    ('Transporte', 'car', 0xFF2563EB),
    ('Vivienda', 'home', 0xFF4F46E5),
    ('Servicios', 'bolt', 0xFFD97706),
    ('Salud', 'health', 0xFFDC2626),
    ('Ocio', 'movie', 0xFFDB2777),
    ('Educación', 'school', 0xFF0891B2),
    ('Ropa', 'clothes', 0xFF7C3AED),
    ('Otros gastos', 'more', 0xFF475569),
  ];

  const incomeCategories = [
    ('Salario', 'work', 0xFF16A34A),
    ('Freelance', 'laptop', 0xFF2563EB),
    ('Inversiones', 'invest', 0xFF0F766E),
    ('Regalos', 'gift', 0xFFDB2777),
    ('Otros ingresos', 'money', 0xFF475569),
  ];

  var order = 0;
  for (final (name, iconKey, color) in expenseCategories) {
    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            name: name,
            type: TransactionType.expense,
            iconIndex: Value(iconIndexFor(iconKey)),
            colorValue: Value(color),
            isDefault: const Value(true),
            sortOrder: Value(order++),
          ),
        );
  }
  for (final (name, iconKey, color) in incomeCategories) {
    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            name: name,
            type: TransactionType.income,
            iconIndex: Value(iconIndexFor(iconKey)),
            colorValue: Value(color),
            isDefault: const Value(true),
            sortOrder: Value(order++),
          ),
        );
  }

  await db.into(db.accounts).insert(
        AccountsCompanion.insert(
          name: 'Efectivo',
          type: AccountType.cash,
          colorValue: const Value(0xFF0F766E),
        ),
      );

  // Perfil del único administrador, sin PIN (se puede activar en Ajustes).
  await db.into(db.adminProfiles).insert(
        AdminProfilesCompanion.insert(
          id: Value(AdminDao.adminId),
          name: AdminDao.defaultName,
        ),
      );
}
