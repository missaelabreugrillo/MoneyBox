import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/utils/database_paths.dart';
import '../../data/database/views.dart';
import '../models/enums.dart';

/// Exporta los movimientos a un archivo CSV compatible con Excel en español
/// (separador `;`, decimales con coma y codificación UTF-8 con BOM).
abstract final class CsvExporter {
  static const List<String> headers = [
    'Fecha',
    'Tipo',
    'Categoría',
    'Cuenta origen',
    'Cuenta destino',
    'Importe',
    'Nota',
  ];

  /// Carpeta donde se guardan los CSV: `Documentos\MoneyBox`.
  static String get exportsDirectory {
    final profile =
        Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    if (profile != null && profile.isNotEmpty) {
      return p.join(profile, 'Documents', 'MoneyBox');
    }
    return p.join(DatabasePaths.dataDirectory, 'exports');
  }

  static String typeLabel(TransactionType type) => switch (type) {
        TransactionType.income => 'Ingreso',
        TransactionType.expense => 'Gasto',
        TransactionType.transfer => 'Transferencia',
      };

  /// Construye el contenido CSV de la lista de movimientos.
  static String buildCsv(List<TransactionView> transactions) {
    final buffer = StringBuffer()..writeln(headers.join(';'));
    for (final view in transactions) {
      final tx = view.tx;
      final amount =
          (tx.amountCents / 100).toStringAsFixed(2).replaceAll('.', ',');
      final row = <String>[
        _formatDate(tx.date),
        typeLabel(tx.type),
        view.categoryName ?? '',
        view.accountName,
        view.isTransfer ? (view.toAccountName ?? '') : '',
        amount,
        tx.note,
      ];
      buffer.writeln(row.map(escapeField).join(';'));
    }
    return buffer.toString();
  }

  /// Escapa un campo según RFC 4180 y neutraliza fórmulas de hoja de cálculo.
  static String escapeField(String value) {
    var text = value.replaceAll('\r\n', ' ').replaceAll('\n', ' ').replaceAll('\r', ' ');
    if (RegExp(r'^[=+\-@\t]').hasMatch(text)) {
      text = "'$text";
    }
    if (text.contains(';') || text.contains('"')) {
      return '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }

  /// Escribe el CSV en un archivo nuevo dentro de [directory] y lo devuelve.
  static Future<File> exportToFile(
    List<TransactionView> transactions, {
    DateTime? now,
    String? directory,
  }) async {
    final date = now ?? DateTime.now();
    final dir = Directory(directory ?? exportsDirectory);
    await dir.create(recursive: true);
    final stamp = _timestamp(date);
    var file = File(p.join(dir.path, 'movimientos_$stamp.csv'));
    var suffix = 1;
    while (await file.exists()) {
      file = File(p.join(dir.path, 'movimientos_${stamp}_$suffix.csv'));
      suffix++;
    }
    await file.writeAsString(
      '\uFEFF${buildCsv(transactions)}',
      encoding: utf8,
      flush: true,
    );
    return file;
  }

  static String _formatDate(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)}/${date.year}';
  }

  static String _timestamp(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}${two(date.month)}${two(date.day)}_'
        '${two(date.hour)}${two(date.minute)}${two(date.second)}';
  }
}
