import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:money_box/data/database/app_database.dart';
import 'package:money_box/data/database/views.dart';
import 'package:money_box/domain/models/enums.dart';
import 'package:money_box/domain/services/csv_exporter.dart';
import 'package:path/path.dart' as p;

TransactionView _view({
  int id = 1,
  TransactionType type = TransactionType.expense,
  int amountCents = 1250,
  int? categoryId,
  String? categoryName,
  String accountName = 'Efectivo',
  String? toAccountName,
  DateTime? date,
  String note = '',
}) {
  final txDate = date ?? DateTime(2026, 3, 5);
  return TransactionView(
    tx: Transaction(
      id: id,
      type: type,
      amountCents: amountCents,
      accountId: 1,
      toAccountId: toAccountName == null ? null : 2,
      categoryId: categoryId,
      date: txDate,
      note: note,
      recurringRuleId: null,
      createdAt: txDate,
    ),
    accountName: accountName,
    accountColorValue: 0xFF0F766E,
    categoryName: categoryName,
    categoryIconIndex: categoryId == null ? null : 1,
    categoryColorValue: categoryId == null ? null : 0xFFEA580C,
    toAccountName: toAccountName,
    toAccountColorValue: toAccountName == null ? null : 0xFF2563EB,
  );
}

void main() {
  group('CsvExporter.buildCsv', () {
    test('incluye cabecera y una fila por movimiento con formato español', () {
      final csv = CsvExporter.buildCsv([
        _view(
          type: TransactionType.expense,
          amountCents: 123456,
          categoryId: 1,
          categoryName: 'Comida',
          date: DateTime(2026, 3, 5),
          note: 'Compra semanal',
        ),
        _view(
          id: 2,
          type: TransactionType.income,
          amountCents: 250000,
          categoryId: 2,
          categoryName: 'Salario',
          accountName: 'Banco',
          date: DateTime(2026, 1, 2),
          note: 'Nómina',
        ),
        _view(
          id: 3,
          type: TransactionType.transfer,
          amountCents: 50000,
          accountName: 'Banco',
          toAccountName: 'Ahorros',
          date: DateTime(2026, 12, 31),
        ),
      ]);

      final lines = const LineSplitter().convert(csv);
      expect(lines, [
        'Fecha;Tipo;Categoría;Cuenta origen;Cuenta destino;Importe;Nota',
        '05/03/2026;Gasto;Comida;Efectivo;;1234,56;Compra semanal',
        '02/01/2026;Ingreso;Salario;Banco;;2500,00;Nómina',
        '31/12/2026;Transferencia;;Banco;Ahorros;500,00;',
      ]);
    });

    test('escapa punto y coma, comillas y saltos de línea', () {
      expect(CsvExporter.escapeField('Hola; mundo'), '"Hola; mundo"');
      expect(CsvExporter.escapeField('Dijo "hola"'), '"Dijo ""hola"""');
      expect(CsvExporter.escapeField('línea 1\nlínea 2'), 'línea 1 línea 2');
      expect(CsvExporter.escapeField('a\r\nb'), 'a b');
      expect(CsvExporter.escapeField('normal'), 'normal');
      expect(CsvExporter.escapeField(''), '');
    });

    test('neutraliza fórmulas de hoja de cálculo', () {
      expect(CsvExporter.escapeField('=SUMA(A1:A2)'), "'=SUMA(A1:A2)");
      expect(CsvExporter.escapeField('+1+1'), "'+1+1");
      expect(CsvExporter.escapeField('-2'), "'-2");
      expect(CsvExporter.escapeField('@cmd'), "'@cmd");
      expect(CsvExporter.escapeField('=1+1;2'), '"\'=1+1;2"');
    });

    test('una celda con fórmula y comillas se protege y escapa', () {
      const value = '=HYPERLINK("http://x"; "clic")';
      final escaped = CsvExporter.escapeField(value);
      expect(escaped, '"\'=HYPERLINK(""http://x""; ""clic"")"');
    });

    test('sin movimientos solo devuelve la cabecera', () {
      expect(
        CsvExporter.buildCsv(const []),
        'Fecha;Tipo;Categoría;Cuenta origen;Cuenta destino;Importe;Nota\n',
      );
    });
  });

  group('CsvExporter.exportToFile', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('money_box_csv_');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('escribe un archivo nuevo con BOM UTF-8 y nombre con marca de tiempo', () async {
      final file = await CsvExporter.exportToFile(
        [
          _view(
            amountCents: 999,
            categoryId: 1,
            categoryName: 'Ocio',
            date: DateTime(2026, 3, 5),
          ),
        ],
        now: DateTime(2026, 3, 5, 14, 7, 9),
        directory: tempDir.path,
      );

      expect(p.basename(file.path), 'movimientos_20260305_140709.csv');
      expect(await file.exists(), isTrue);

      final bytes = await file.readAsBytes();
      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      final content = utf8.decode(bytes.sublist(3));
      expect(content, startsWith('Fecha;Tipo;Categoría;Cuenta origen;Cuenta destino;Importe;Nota'));
      expect(content, contains('05/03/2026;Gasto;Ocio;Efectivo;;9,99;'));
    });

    test('no sobrescribe archivos existentes con la misma marca de tiempo', () async {
      final now = DateTime(2026, 3, 5, 14, 7, 9);
      final first = await CsvExporter.exportToFile(const [], now: now, directory: tempDir.path);
      final second = await CsvExporter.exportToFile(const [], now: now, directory: tempDir.path);
      final third = await CsvExporter.exportToFile(const [], now: now, directory: tempDir.path);

      expect(p.basename(first.path), 'movimientos_20260305_140709.csv');
      expect(p.basename(second.path), 'movimientos_20260305_140709_1.csv');
      expect(p.basename(third.path), 'movimientos_20260305_140709_2.csv');
      expect(await first.exists(), isTrue);
      expect(await second.exists(), isTrue);
      expect(await third.exists(), isTrue);
    });

    test('crea la carpeta de destino si no existe', () async {
      final nested = p.join(tempDir.path, 'sub', 'carpeta');
      final file = await CsvExporter.exportToFile(
        const [],
        now: DateTime(2026, 3, 5),
        directory: nested,
      );
      expect(await file.exists(), isTrue);
      expect(p.dirname(file.path), nested);
    });
  });
}
