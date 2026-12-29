import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_box/data/database/app_database.dart';
import 'package:money_box/data/database/daos/admin_dao.dart';
import 'package:money_box/domain/exceptions.dart';
import 'package:money_box/domain/models/enums.dart';
import 'package:money_box/domain/services/pin_hasher.dart';
import 'package:money_box/domain/services/recurring_processor.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  Future<Account> getAccount(int id) async {
    final all = await db.accountsDao.getAll();
    return all.firstWhere((account) => account.id == id);
  }

  Future<Category> categoryNamed(String name) async {
    final all = await db.categoriesDao.getAll();
    return all.firstWhere((category) => category.name == name);
  }

  group('datos iniciales', () {
    test('crea las categorías por defecto y la cuenta Efectivo', () async {
      final categories = await db.categoriesDao.getAll();
      final accounts = await db.accountsDao.getAll();

      expect(categories.where((c) => c.type == TransactionType.expense), hasLength(10));
      expect(categories.where((c) => c.type == TransactionType.income), hasLength(5));
      expect(categories.every((c) => c.isDefault), isTrue);
      expect(categories.map((c) => c.name), containsAll(['Comida', 'Salario', 'Educación']));

      expect(accounts, hasLength(1));
      expect(accounts.single.name, 'Efectivo');
      expect(accounts.single.type, AccountType.cash);
      expect(accounts.single.initialBalanceCents, 0);
      expect(accounts.single.isActive, isTrue);
    });
  });

  group('AccountsDao', () {
    test('crea una cuenta y recorta espacios del nombre', () async {
      final id = await db.accountsDao.createAccount(
        name: '  Banco Principal  ',
        type: AccountType.checking,
        initialBalanceCents: 150050,
        colorValue: 0xFF2563EB,
      );
      final account = await getAccount(id);

      expect(account.name, 'Banco Principal');
      expect(account.type, AccountType.checking);
      expect(account.initialBalanceCents, 150050);
      expect(account.colorValue, 0xFF2563EB);
      expect(account.isActive, isTrue);
    });

    test('rechaza nombres vacíos al crear o actualizar', () async {
      await expectLater(
        db.accountsDao.createAccount(
          name: '   ',
          type: AccountType.cash,
          initialBalanceCents: 0,
          colorValue: 0xFF000000,
        ),
        throwsA(isA<ValidationException>()),
      );

      final cash = (await db.accountsDao.getAll()).single;
      await expectLater(
        db.accountsDao.updateAccount(
          id: cash.id,
          name: '',
          type: AccountType.savings,
          initialBalanceCents: 100,
          colorValue: 0xFF111111,
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test('actualiza y activa/desactiva una cuenta', () async {
      final cash = (await db.accountsDao.getAll()).single;
      await db.accountsDao.updateAccount(
        id: cash.id,
        name: 'Billetera',
        type: AccountType.other,
        initialBalanceCents: -2500,
        colorValue: 0xFFDC2626,
      );
      await db.accountsDao.setActive(cash.id, false);

      final updated = await getAccount(cash.id);
      expect(updated.name, 'Billetera');
      expect(updated.type, AccountType.other);
      expect(updated.initialBalanceCents, -2500);
      expect(updated.isActive, isFalse);
    });

    test('elimina una cuenta sin uso', () async {
      final id = await db.accountsDao.createAccount(
        name: 'Temporal',
        type: AccountType.savings,
        initialBalanceCents: 0,
        colorValue: 0xFF000000,
      );
      await db.accountsDao.deleteAccount(id);
      expect(await db.accountsDao.getAll(), hasLength(1));
    });

    test('no elimina una cuenta con movimientos (origen o destino)', () async {
      final cash = (await db.accountsDao.getAll()).single;
      final savingsId = await db.accountsDao.createAccount(
        name: 'Ahorros',
        type: AccountType.savings,
        initialBalanceCents: 0,
        colorValue: 0xFF2563EB,
      );

      await db.transactionsDao.createTransaction(
        type: TransactionType.transfer,
        amountCents: 1000,
        accountId: cash.id,
        toAccountId: savingsId,
        date: DateTime(2026, 3, 1),
      );

      await expectLater(
        db.accountsDao.deleteAccount(cash.id),
        throwsA(isA<AccountInUseException>()),
      );
      await expectLater(
        db.accountsDao.deleteAccount(savingsId),
        throwsA(isA<AccountInUseException>()),
      );
      expect(await db.accountsDao.isInUse(cash.id), isTrue);
      expect(await db.accountsDao.isInUse(savingsId), isTrue);
    });

    test('no elimina una cuenta usada por una regla recurrente', () async {
      final cash = (await db.accountsDao.getAll()).single;
      await db.recurringDao.createRule(
        description: 'Alquiler',
        type: TransactionType.expense,
        amountCents: 50000,
        accountId: cash.id,
        frequency: RecurrenceFrequency.monthly,
        nextDate: DateTime(2026, 12, 1),
      );
      await expectLater(
        db.accountsDao.deleteAccount(cash.id),
        throwsA(isA<AccountInUseException>()),
      );
    });
  });

  group('CategoriesDao', () {
    test('crea categorías y evita duplicados del mismo tipo', () async {
      final id = await db.categoriesDao.createCategory(
        name: 'Mascotas',
        type: TransactionType.expense,
        iconIndex: 2,
        colorValue: 0xFF0F766E,
      );
      final created = (await db.categoriesDao.getAll()).firstWhere((c) => c.id == id);
      expect(created.name, 'Mascotas');
      expect(created.iconIndex, 2);
      expect(created.isDefault, isFalse);

      await expectLater(
        db.categoriesDao.createCategory(
          name: 'mascotas',
          type: TransactionType.expense,
          iconIndex: 0,
          colorValue: 0,
        ),
        throwsA(isA<ValidationException>()),
      );

      // Mismo nombre pero distinto tipo: permitido.
      final incomeId = await db.categoriesDao.createCategory(
        name: 'Mascotas',
        type: TransactionType.income,
        iconIndex: 0,
        colorValue: 0,
      );
      expect(incomeId, isNot(id));

      // Las categorías nuevas se añaden al final del listado.
      final all = await db.categoriesDao.getAll();
      expect(all.last.id, incomeId);
      expect(all[all.length - 2].id, id);
    });

    test('rechaza categorías de transferencia, vacías o demasiado largas', () async {
      await expectLater(
        db.categoriesDao.createCategory(
          name: 'Transferencias',
          type: TransactionType.transfer,
          iconIndex: 0,
          colorValue: 0,
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        db.categoriesDao.createCategory(
          name: '  ',
          type: TransactionType.expense,
          iconIndex: 0,
          colorValue: 0,
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        db.categoriesDao.createCategory(
          name: 'a' * 41,
          type: TransactionType.expense,
          iconIndex: 0,
          colorValue: 0,
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test('actualiza nombre, icono y color', () async {
      final comida = await categoryNamed('Comida');
      await db.categoriesDao.updateCategory(
        id: comida.id,
        name: 'Alimentación',
        iconIndex: 5,
        colorValue: 0xFF16A34A,
      );
      final updated = await categoryNamed('Alimentación');
      expect(updated.id, comida.id);
      expect(updated.iconIndex, 5);
      expect(updated.colorValue, 0xFF16A34A);
      expect(updated.type, TransactionType.expense);
      // Al personalizarla deja de marcarse como predeterminada.
      expect(updated.isDefault, isFalse);
    });

    test('al eliminar una categoría conserva los movimientos sin categoría', () async {
      final cash = (await db.accountsDao.getAll()).single;
      final comida = await categoryNamed('Comida');
      final ocio = await categoryNamed('Ocio');

      await db.transactionsDao.createTransaction(
        type: TransactionType.expense,
        amountCents: 5000,
        accountId: cash.id,
        categoryId: comida.id,
        date: DateTime(2026, 3, 1),
      );
      await db.budgetsDao.setBudget(
        categoryId: comida.id,
        year: 2026,
        month: 3,
        limitCents: 20000,
      );
      await db.recurringDao.createRule(
        description: 'Comida semanal',
        type: TransactionType.expense,
        amountCents: 5000,
        accountId: cash.id,
        categoryId: comida.id,
        frequency: RecurrenceFrequency.weekly,
        nextDate: DateTime(2026, 12, 1),
      );

      await db.categoriesDao.deleteCategory(comida.id);

      final views = await db.transactionsDao.getAllViews();
      expect(views.single.tx.categoryId, isNull);
      expect(views.single.categoryName, isNull);
      expect(views.single.tx.amountCents, 5000);
      expect(await db.budgetsDao.getForMonth(2026, 3), isEmpty);
      final rules = await db.recurringDao.watchAll().first;
      expect(rules.single.categoryId, isNull);
      expect((await db.categoriesDao.getAll()).any((c) => c.id == ocio.id), isTrue);
    });
  });

  group('TransactionsDao', () {
    late int cashId;
    late int savingsId;
    late Category comida;
    late Category salario;

    setUp(() async {
      cashId = (await db.accountsDao.getAll()).single.id;
      savingsId = await db.accountsDao.createAccount(
        name: 'Ahorros',
        type: AccountType.savings,
        initialBalanceCents: 0,
        colorValue: 0xFF2563EB,
      );
      comida = await categoryNamed('Comida');
      salario = await categoryNamed('Salario');
    });

    test('crea ingreso, gasto y transferencia y los devuelve con nombres', () async {
      await db.transactionsDao.createTransaction(
        type: TransactionType.income,
        amountCents: 300000,
        accountId: cashId,
        categoryId: salario.id,
        date: DateTime(2026, 3, 1),
        note: '  Nómina marzo  ',
      );
      await db.transactionsDao.createTransaction(
        type: TransactionType.expense,
        amountCents: 4500,
        accountId: cashId,
        categoryId: comida.id,
        date: DateTime(2026, 3, 2, 15, 30),
        note: 'Café',
      );
      await db.transactionsDao.createTransaction(
        type: TransactionType.transfer,
        amountCents: 100000,
        accountId: cashId,
        toAccountId: savingsId,
        categoryId: comida.id, // se ignora en transferencias
        date: DateTime(2026, 3, 3),
      );

      final views = await db.transactionsDao.getAllViews();
      expect(views, hasLength(3));
      // Orden: fecha descendente.
      expect(views.map((view) => view.tx.date), [
        DateTime(2026, 3, 3),
        DateTime(2026, 3, 2),
        DateTime(2026, 3, 1),
      ]);

      final income = views[2];
      expect(income.isIncome, isTrue);
      expect(income.accountName, 'Efectivo');
      expect(income.categoryName, 'Salario');
      expect(income.tx.note, 'Nómina marzo');
      expect(income.tx.categoryId, salario.id);

      final expense = views[1];
      expect(expense.isExpense, isTrue);
      expect(expense.categoryName, 'Comida');
      expect(expense.tx.note, 'Café');
      expect(expense.tx.categoryId, comida.id);
      expect(expense.tx.date, DateTime(2026, 3, 2));

      final transfer = views[0];
      expect(transfer.isTransfer, isTrue);
      expect(transfer.accountName, 'Efectivo');
      expect(transfer.toAccountName, 'Ahorros');
      expect(transfer.tx.categoryId, isNull);
      expect(transfer.categoryName, isNull);
      expect(transfer.tx.toAccountId, savingsId);
    });

    test('valida importe y datos de transferencia', () async {
      final date = DateTime(2026, 3, 1);
      await expectLater(
        db.transactionsDao.createTransaction(
          type: TransactionType.expense,
          amountCents: 0,
          accountId: cashId,
          date: date,
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        db.transactionsDao.createTransaction(
          type: TransactionType.income,
          amountCents: -100,
          accountId: cashId,
          date: date,
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        db.transactionsDao.createTransaction(
          type: TransactionType.transfer,
          amountCents: 100,
          accountId: cashId,
          date: date,
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        db.transactionsDao.createTransaction(
          type: TransactionType.transfer,
          amountCents: 100,
          accountId: cashId,
          toAccountId: cashId,
          date: date,
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(await db.transactionsDao.getAllViews(), isEmpty);
    });

    test('actualiza un movimiento y limpia campos que no aplican al tipo', () async {
      final id = await db.transactionsDao.createTransaction(
        type: TransactionType.expense,
        amountCents: 4500,
        accountId: cashId,
        categoryId: comida.id,
        date: DateTime(2026, 3, 2),
        note: 'Café',
      );

      await db.transactionsDao.updateTransaction(
        id: id,
        type: TransactionType.transfer,
        amountCents: 9900,
        accountId: cashId,
        toAccountId: savingsId,
        categoryId: comida.id,
        date: DateTime(2026, 3, 5),
        note: ' Ahorro ',
      );

      final updated = (await db.transactionsDao.getAllViews()).single;
      expect(updated.tx.type, TransactionType.transfer);
      expect(updated.tx.amountCents, 9900);
      expect(updated.tx.toAccountId, savingsId);
      expect(updated.tx.categoryId, isNull);
      expect(updated.tx.date, DateTime(2026, 3, 5));
      expect(updated.tx.note, 'Ahorro');

      await db.transactionsDao.updateTransaction(
        id: id,
        type: TransactionType.income,
        amountCents: 12000,
        accountId: savingsId,
        toAccountId: cashId,
        categoryId: salario.id,
        date: DateTime(2026, 3, 6),
        note: '',
      );
      final updated2 = (await db.transactionsDao.getAllViews()).single;
      expect(updated2.tx.type, TransactionType.income);
      expect(updated2.tx.toAccountId, isNull);
      expect(updated2.tx.categoryId, salario.id);
      expect(updated2.accountName, 'Ahorros');
    });

    test('actualizar un movimiento inexistente lanza ValidationException', () async {
      await expectLater(
        db.transactionsDao.updateTransaction(
          id: 9999,
          type: TransactionType.expense,
          amountCents: 100,
          accountId: cashId,
          date: DateTime(2026, 3, 1),
          note: '',
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test('elimina un movimiento', () async {
      final id = await db.transactionsDao.createTransaction(
        type: TransactionType.expense,
        amountCents: 1000,
        accountId: cashId,
        date: DateTime(2026, 3, 1),
      );
      await db.transactionsDao.deleteTransaction(id);
      expect(await db.transactionsDao.getAllViews(), isEmpty);
    });
  });

  group('BudgetsDao', () {
    late int comidaId;
    late int transporteId;

    setUp(() async {
      comidaId = (await categoryNamed('Comida')).id;
      transporteId = (await categoryNamed('Transporte')).id;
    });

    test('crea o actualiza el presupuesto de una categoría en un mes', () async {
      await db.budgetsDao.setBudget(
        categoryId: comidaId,
        year: 2026,
        month: 3,
        limitCents: 50000,
      );
      await db.budgetsDao.setBudget(
        categoryId: comidaId,
        year: 2026,
        month: 3,
        limitCents: 65000,
      );

      final march = await db.budgetsDao.getForMonth(2026, 3);
      expect(march, hasLength(1));
      expect(march.single.limitCents, 65000);
      expect(march.single.categoryId, comidaId);
    });

    test('rechaza límites no positivos', () async {
      await expectLater(
        db.budgetsDao.setBudget(
          categoryId: comidaId,
          year: 2026,
          month: 3,
          limitCents: 0,
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(await db.budgetsDao.getForMonth(2026, 3), isEmpty);
    });

    test('copia los presupuestos de un mes a otro sin duplicar', () async {
      await db.budgetsDao.setBudget(
        categoryId: comidaId,
        year: 2026,
        month: 3,
        limitCents: 50000,
      );
      await db.budgetsDao.setBudget(
        categoryId: transporteId,
        year: 2026,
        month: 3,
        limitCents: 20000,
      );
      await db.budgetsDao.setBudget(
        categoryId: comidaId,
        year: 2026,
        month: 4,
        limitCents: 1000,
      );

      final copied = await db.budgetsDao.copyBudgets(
        fromYear: 2026,
        fromMonth: 3,
        toYear: 2026,
        toMonth: 4,
      );
      expect(copied, 2);

      final april = await db.budgetsDao.getForMonth(2026, 4);
      expect(april, hasLength(2));
      expect(
        april.firstWhere((b) => b.categoryId == comidaId).limitCents,
        50000,
      );
      expect(
        april.firstWhere((b) => b.categoryId == transporteId).limitCents,
        20000,
      );

      // Copiar otra vez actualiza los existentes sin crear filas nuevas.
      await db.budgetsDao.copyBudgets(
        fromYear: 2026,
        fromMonth: 3,
        toYear: 2026,
        toMonth: 4,
      );
      expect(await db.budgetsDao.getForMonth(2026, 4), hasLength(2));
    });

    test('copiar desde un mes vacío devuelve 0', () async {
      final copied = await db.budgetsDao.copyBudgets(
        fromYear: 2025,
        fromMonth: 1,
        toYear: 2026,
        toMonth: 3,
      );
      expect(copied, 0);
      expect(await db.budgetsDao.getForMonth(2026, 3), isEmpty);
    });

    test('elimina un presupuesto', () async {
      await db.budgetsDao.setBudget(
        categoryId: comidaId,
        year: 2026,
        month: 3,
        limitCents: 50000,
      );
      final budget = (await db.budgetsDao.getForMonth(2026, 3)).single;
      await db.budgetsDao.deleteBudget(budget.id);
      expect(await db.budgetsDao.getForMonth(2026, 3), isEmpty);
    });
  });

  group('GoalsDao', () {
    test('crea, actualiza y elimina metas con sus aportes', () async {
      final goalId = await db.goalsDao.createGoal(
        name: '  Viaje a Japón  ',
        targetCents: 300000,
        deadline: DateTime(2026, 12, 31, 18),
        colorValue: 0xFF2563EB,
        iconIndex: 4,
      );

      var goals = await db.goalsDao.watchGoals().first;
      expect(goals, hasLength(1));
      expect(goals.single.name, 'Viaje a Japón');
      expect(goals.single.targetCents, 300000);
      expect(goals.single.deadline, DateTime(2026, 12, 31));
      expect(goals.single.colorValue, 0xFF2563EB);
      expect(goals.single.iconIndex, 4);

      await db.goalsDao.updateGoal(
        id: goalId,
        name: 'Japón 2027',
        targetCents: 350000,
        deadline: null,
        colorValue: 0xFF16A34A,
        iconIndex: 1,
      );
      goals = await db.goalsDao.watchGoals().first;
      expect(goals.single.name, 'Japón 2027');
      expect(goals.single.targetCents, 350000);
      expect(goals.single.deadline, isNull);

      await db.goalsDao.addContribution(
        goalId: goalId,
        amountCents: 50000,
        date: DateTime(2026, 3, 1, 9),
        note: ' Primer aporte ',
      );
      await db.goalsDao.addContribution(
        goalId: goalId,
        amountCents: 25000,
        date: DateTime(2026, 4, 1),
      );
      final contributions = await db.goalsDao.watchContributions().first;
      expect(contributions, hasLength(2));
      expect(contributions.first.date, DateTime(2026, 4, 1));
      expect(contributions.last.note, 'Primer aporte');

      await db.goalsDao.deleteContribution(contributions.first.id);
      expect(await db.goalsDao.watchContributions().first, hasLength(1));

      await db.goalsDao.deleteGoal(goalId);
      expect(await db.goalsDao.watchGoals().first, isEmpty);
      expect(await db.goalsDao.watchContributions().first, isEmpty);
    });

    test('valida nombre, objetivo y aportes', () async {
      await expectLater(
        db.goalsDao.createGoal(
          name: '   ',
          targetCents: 1000,
          colorValue: 0,
          iconIndex: 0,
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        db.goalsDao.createGoal(
          name: 'Meta',
          targetCents: 0,
          colorValue: 0,
          iconIndex: 0,
        ),
        throwsA(isA<ValidationException>()),
      );

      final goalId = await db.goalsDao.createGoal(
        name: 'Meta',
        targetCents: 1000,
        colorValue: 0,
        iconIndex: 0,
      );
      await expectLater(
        db.goalsDao.addContribution(
          goalId: goalId,
          amountCents: 0,
          date: DateTime(2026, 3, 1),
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        db.goalsDao.updateGoal(
          id: 9999,
          name: 'Otra',
          targetCents: 1000,
          colorValue: 0,
          iconIndex: 0,
        ),
        throwsA(isA<ValidationException>()),
      );
    });
  });

  group('RecurringDao y RecurringProcessor', () {
    late int cashId;
    late int comidaId;

    setUp(() async {
      cashId = (await db.accountsDao.getAll()).single.id;
      comidaId = (await categoryNamed('Comida')).id;
    });

    Future<int> createMonthlyRule({
      required DateTime nextDate,
      bool active = true,
      String note = '',
      String description = 'Alquiler',
    }) async {
      final id = await db.recurringDao.createRule(
        description: description,
        type: TransactionType.expense,
        amountCents: 50000,
        accountId: cashId,
        categoryId: comidaId,
        frequency: RecurrenceFrequency.monthly,
        nextDate: nextDate,
        note: note,
      );
      if (!active) await db.recurringDao.setActive(id, false);
      return id;
    }

    test('valida los datos de la regla', () async {
      await expectLater(
        db.recurringDao.createRule(
          description: ' ',
          type: TransactionType.expense,
          amountCents: 100,
          accountId: cashId,
          frequency: RecurrenceFrequency.monthly,
          nextDate: DateTime(2026, 1, 1),
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        db.recurringDao.createRule(
          description: 'Transferencia',
          type: TransactionType.transfer,
          amountCents: 100,
          accountId: cashId,
          frequency: RecurrenceFrequency.monthly,
          nextDate: DateTime(2026, 1, 1),
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        db.recurringDao.createRule(
          description: 'Cero',
          type: TransactionType.expense,
          amountCents: 0,
          accountId: cashId,
          frequency: RecurrenceFrequency.monthly,
          nextDate: DateTime(2026, 1, 1),
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test('genera un movimiento por cada fecha vencida y avanza nextDate', () async {
      final ruleId = await createMonthlyRule(nextDate: DateTime(2026, 1, 31));

      final generated = await RecurringProcessor(db).processDue(DateTime(2026, 4, 15));
      expect(generated, 3);

      final views = await db.transactionsDao.getAllViews();
      expect(views.map((view) => view.tx.date).toList().reversed, [
        DateTime(2026, 1, 31),
        DateTime(2026, 2, 28),
        DateTime(2026, 3, 28),
      ]);
      for (final view in views) {
        expect(view.tx.type, TransactionType.expense);
        expect(view.tx.amountCents, 50000);
        expect(view.tx.accountId, cashId);
        expect(view.tx.categoryId, comidaId);
        expect(view.tx.recurringRuleId, ruleId);
        expect(view.tx.note, 'Alquiler');
      }

      final rule = (await db.recurringDao.watchAll().first).single;
      expect(rule.nextDate, DateTime(2026, 4, 28));

      // Volver a procesar el mismo día no duplica nada.
      expect(await RecurringProcessor(db).processDue(DateTime(2026, 4, 15)), 0);
      expect(await db.transactionsDao.getAllViews(), hasLength(3));

      // Al llegar la siguiente fecha se genera un único movimiento más.
      expect(await RecurringProcessor(db).processDue(DateTime(2026, 4, 28)), 1);
      expect(await db.transactionsDao.getAllViews(), hasLength(4));
    });

    test('usa la nota de la regla si existe', () async {
      await createMonthlyRule(
        nextDate: DateTime(2026, 3, 1),
        note: 'Pago mensual',
      );
      await RecurringProcessor(db).processDue(DateTime(2026, 3, 1));
      final view = (await db.transactionsDao.getAllViews()).single;
      expect(view.tx.note, 'Pago mensual');
    });

    test('ignora reglas pausadas', () async {
      await createMonthlyRule(nextDate: DateTime(2026, 1, 1), active: false);
      final generated = await RecurringProcessor(db).processDue(DateTime(2026, 12, 31));
      expect(generated, 0);
      expect(await db.transactionsDao.getAllViews(), isEmpty);
    });

    test('genera ingresos recurrentes correctamente', () async {
      final salario = await categoryNamed('Salario');
      await db.recurringDao.createRule(
        description: 'Nómina',
        type: TransactionType.income,
        amountCents: 250000,
        accountId: cashId,
        categoryId: salario.id,
        frequency: RecurrenceFrequency.weekly,
        nextDate: DateTime(2026, 3, 1),
      );
      await db.recurringDao.createRule(
        description: 'Bono anual',
        type: TransactionType.income,
        amountCents: 100000,
        accountId: cashId,
        categoryId: salario.id,
        frequency: RecurrenceFrequency.yearly,
        nextDate: DateTime(2026, 3, 10),
        note: 'Bono',
      );

      final generated = await RecurringProcessor(db).processDue(DateTime(2026, 3, 15));
      expect(generated, 4); // 1, 8 y 15 de marzo + bono del 10

      final views = await db.transactionsDao.getAllViews();
      expect(views.where((v) => v.tx.amountCents == 250000), hasLength(3));
      expect(views.where((v) => v.tx.amountCents == 100000), hasLength(1));
      expect(views.every((v) => v.isIncome), isTrue);

      final rules = await db.recurringDao.watchAll().first;
      final nomina = rules.firstWhere((r) => r.description == 'Nómina');
      final bono = rules.firstWhere((r) => r.description == 'Bono anual');
      expect(nomina.nextDate, DateTime(2026, 3, 22));
      expect(bono.nextDate, DateTime(2027, 3, 10));
    });

    test('limita a 120 movimientos por regla si hay muchas fechas vencidas', () async {
      await db.recurringDao.createRule(
        description: 'Semanal antigua',
        type: TransactionType.expense,
        amountCents: 100,
        accountId: cashId,
        frequency: RecurrenceFrequency.weekly,
        nextDate: DateTime(2020, 1, 6),
      );

      final generated = await RecurringProcessor(db).processDue(DateTime(2026, 12, 31));
      expect(generated, RecurringProcessor.maxOccurrencesPerRule);
      final rule = (await db.recurringDao.watchAll().first).single;
      expect(rule.nextDate.isBefore(DateTime(2026, 12, 31)), isTrue);
      expect(await db.transactionsDao.getAllViews(), hasLength(120));
    });

    test('eliminar una regla conserva los movimientos generados', () async {
      final ruleId = await createMonthlyRule(nextDate: DateTime(2026, 3, 1));
      await RecurringProcessor(db).processDue(DateTime(2026, 3, 1));

      await db.recurringDao.deleteRule(ruleId);
      expect(await db.recurringDao.watchAll().first, isEmpty);

      final views = await db.transactionsDao.getAllViews();
      expect(views, hasLength(1));
      expect(views.single.tx.recurringRuleId, isNull);
      expect(views.single.tx.note, 'Alquiler');
    });

    test('al desactivar y reactivar una regla se respeta su estado', () async {
      final ruleId = await createMonthlyRule(nextDate: DateTime(2026, 3, 1));
      await db.recurringDao.setActive(ruleId, false);
      expect(await db.recurringDao.getActiveDue(DateTime(2026, 12, 31)), isEmpty);
      await db.recurringDao.setActive(ruleId, true);
      expect(await db.recurringDao.getActiveDue(DateTime(2026, 12, 31)), hasLength(1));
    });
  });

  group('SettingsDao', () {
    test('guarda y devuelve pares clave/valor', () async {
      expect(await db.settingsDao.getAll(), isEmpty);

      await db.settingsDao.setValue('currency', 'EUR');
      expect(await db.settingsDao.getAll(), {'currency': 'EUR'});

      await db.settingsDao.setValue('currency', 'MXN');
      expect(await db.settingsDao.watchAll().first, {'currency': 'MXN'});

      await db.settingsDao.setValues({'theme_mode': 'dark', 'currency': 'USD'});
      expect(await db.settingsDao.getAll(), {
        'currency': 'USD',
        'theme_mode': 'dark',
      });
    });
  });

  group('AdminDao', () {
    test('crea el perfil por defecto sin foto ni PIN', () async {
      final profile = await db.adminDao.getProfile();

      expect(profile, isNotNull);
      expect(profile!.id, AdminDao.adminId);
      expect(profile.name, AdminDao.defaultName);
      expect(profile.photo, isNull);
      expect(profile.pinHash, isNull);
      expect(profile.pinSalt, isNull);
      expect(profile.pinIterations, 0);
      expect(await db.adminDao.verifyPin('123456'), isFalse);
    });

    test('actualiza nombre y foto, recorta espacios y valida el nombre', () async {
      final photo = Uint8List.fromList([1, 2, 3, 4]);

      await db.adminDao.updateProfile(name: '  María López  ', photo: photo);
      var profile = await db.adminDao.getProfile();
      expect(profile!.name, 'María López');
      expect(profile.photo, equals(photo));

      // Quitar la foto.
      await db.adminDao.updateProfile(name: 'María López', photo: null);
      profile = await db.adminDao.getProfile();
      expect(profile!.photo, isNull);
      expect(profile.name, 'María López');

      await expectLater(
        db.adminDao.updateProfile(name: '   ', photo: null),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'message',
            'El nombre es obligatorio.',
          ),
        ),
      );
      await expectLater(
        db.adminDao.updateProfile(name: 'a' * 61, photo: null),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'message',
            'El nombre no puede superar los 60 caracteres.',
          ),
        ),
      );
      // El perfil anterior no se modificó con los intentos fallidos.
      expect((await db.adminDao.getProfile())!.name, 'María López');
    });

    test('activa, verifica, cambia y desactiva el PIN', () async {
      for (final invalid in ['12345', '1234567', 'abcdef', '12 456', '']) {
        await expectLater(
          db.adminDao.setPin(invalid),
          throwsA(isA<ValidationException>()),
          reason: 'PIN inválido: "$invalid"',
        );
      }
      expect((await db.adminDao.getProfile())!.pinHash, isNull);

      await db.adminDao.setPin('123456');
      var profile = await db.adminDao.getProfile();
      expect(profile!.pinHash, isNotNull);
      expect(profile.pinSalt, isNotNull);
      expect(profile.pinIterations, PinHasher.iterations);
      // El PIN no se guarda en claro.
      expect(profile.pinHash, isNot('123456'));
      expect(profile.pinSalt, isNot('123456'));

      expect(await db.adminDao.verifyPin('123456'), isTrue);
      expect(await db.adminDao.verifyPin('654321'), isFalse);
      expect(await db.adminDao.verifyPin('12345'), isFalse);
      expect(await db.adminDao.verifyPin('abcdef'), isFalse);

      // Cambiar el PIN genera una sal nueva y deja de valer el anterior.
      final oldSalt = profile.pinSalt;
      await db.adminDao.setPin('654321');
      profile = await db.adminDao.getProfile();
      expect(profile!.pinSalt, isNot(oldSalt));
      expect(await db.adminDao.verifyPin('123456'), isFalse);
      expect(await db.adminDao.verifyPin('654321'), isTrue);

      // El perfil (nombre y foto) se conserva al activar o quitar el PIN.
      await db.adminDao.updateProfile(name: 'Ana', photo: null);
      await db.adminDao.clearPin();
      profile = await db.adminDao.getProfile();
      expect(profile!.name, 'Ana');
      expect(profile.pinHash, isNull);
      expect(profile.pinSalt, isNull);
      expect(profile.pinIterations, 0);
      expect(await db.adminDao.verifyPin('654321'), isFalse);
    });

    test('ensureProfile vuelve a crear el perfil si falta, sin tocar otros datos', () async {
      await (db.delete(db.adminProfiles)..where((t) => t.id.equals(AdminDao.adminId))).go();
      expect(await db.adminDao.getProfile(), isNull);

      await db.adminDao.ensureProfile();
      final profile = await db.adminDao.getProfile();
      expect(profile!.name, AdminDao.defaultName);
      expect(await db.accountsDao.getAll(), hasLength(1));
      expect(db.adminDao.watchProfile(), emits(isNotNull));
    });
  });
}
