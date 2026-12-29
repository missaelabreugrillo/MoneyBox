import 'package:intl/intl.dart';

/// Moneda soportada por la aplicación.
class CurrencyOption {
  const CurrencyOption(this.code, this.symbol, this.locale, this.name);

  final String code;
  final String symbol;
  final String locale;
  final String name;
}

const List<CurrencyOption> kCurrencies = [
  CurrencyOption('USD', r'$', 'en_US', 'Dólar estadounidense'),
  CurrencyOption('EUR', '€', 'es_ES', 'Euro'),
  CurrencyOption('MXN', r'$', 'es_MX', 'Peso mexicano'),
  CurrencyOption('COP', r'$', 'es_CO', 'Peso colombiano'),
  CurrencyOption('ARS', r'$', 'es_AR', 'Peso argentino'),
  CurrencyOption('CLP', r'$', 'es_CL', 'Peso chileno'),
  CurrencyOption('PEN', 'S/', 'es_PE', 'Sol peruano'),
  CurrencyOption('GBP', '£', 'en_GB', 'Libra esterlina'),
  CurrencyOption('BRL', r'R$', 'pt_BR', 'Real brasileño'),
];

CurrencyOption currencyByCode(String code) => kCurrencies.firstWhere(
  (currency) => currency.code == code,
  orElse: () => kCurrencies.first,
);

final Map<String, NumberFormat> _numberFormats = {};

NumberFormat _formatter(CurrencyOption currency) => _numberFormats.putIfAbsent(
  currency.code,
  () => NumberFormat.currency(
    locale: currency.locale,
    symbol: currency.symbol,
    decimalDigits: 2,
  ),
);

/// Formatea una cantidad de céntimos como dinero: `formatMoney(123456)` ->
/// `$1,234.56`.
///
/// Todos los importes se guardan como enteros de céntimos para evitar errores
/// de redondeo de los números en coma flotante.
String formatMoney(int cents, {String currencyCode = 'USD', bool showPlus = false}) {
  final currency = currencyByCode(currencyCode);
  final text = _formatter(currency).format(cents / 100);
  if (showPlus && cents > 0) return '+$text';
  return text;
}

/// Versión corta para ejes de gráficos: `$1.2k`, `-$350`, `$2.5M`.
String formatMoneyCompact(int cents, {String currencyCode = 'USD'}) {
  final currency = currencyByCode(currencyCode);
  final value = cents / 100;
  final abs = value.abs();
  final sign = value < 0 ? '-' : '';
  String body;
  if (abs >= 1000000) {
    body = '${(abs / 1000000).toStringAsFixed(1)}M';
  } else if (abs >= 1000) {
    body = '${(abs / 1000).toStringAsFixed(abs >= 10000 ? 0 : 1)}k';
  } else {
    body = abs.toStringAsFixed(0);
  }
  return '$sign${currency.symbol}$body';
}

/// Convierte lo que el usuario escribe en un campo de importe a céntimos.
///
/// Acepta formatos como `1234.56`, `1234,56`, `$1,234.56`, `1.234,56` o
/// `1,200`. Devuelve `null` si el texto no es un importe válido.
/// Un separador seguido de exactamente 3 dígitos se interpreta como separador
/// de miles (así `1,200` son 1200 dólares y no 1.20).
int? parseMoneyToCents(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  if (text.contains('-')) return null;
  text = text.replaceAll(RegExp(r'[^0-9.,]'), '');
  if (text.isEmpty) return null;

  final hasDot = text.contains('.');
  final hasComma = text.contains(',');
  String integerPart;
  String fractionPart = '';

  if (hasDot && hasComma) {
    final lastDot = text.lastIndexOf('.');
    final lastComma = text.lastIndexOf(',');
    final decimalIndex = lastDot > lastComma ? lastDot : lastComma;
    integerPart = text.substring(0, decimalIndex).replaceAll(RegExp(r'[.,]'), '');
    fractionPart = text.substring(decimalIndex + 1);
    if (!RegExp(r'^\d+$').hasMatch(fractionPart)) return null;
  } else if (hasDot || hasComma) {
    final separator = hasDot ? '.' : ',';
    final parts = text.split(separator);
    if (parts.length > 2) {
      // Varios separadores: agrupación de miles (1.234.567).
      if (parts.any((part) => part.isEmpty)) return null;
      if (parts.last.length != 3) return null;
      integerPart = parts.join();
    } else {
      final before = parts[0];
      final after = parts[1];
      if (before.isEmpty || after.isEmpty) return null;
      if (after.length == 3) {
        integerPart = before + after; // 1,200 -> 1200
      } else if (after.length <= 2) {
        integerPart = before;
        fractionPart = after;
      } else {
        return null;
      }
    }
  } else {
    integerPart = text;
  }

  if (!RegExp(r'^\d+$').hasMatch(integerPart)) return null;
  if (fractionPart.isNotEmpty && !RegExp(r'^\d+$').hasMatch(fractionPart)) {
    return null;
  }

  final whole = int.tryParse(integerPart);
  if (whole == null) return null;

  if (fractionPart.length > 2) {
    // Más de 2 decimales: redondeo al céntimo más cercano.
    final roundUp = int.parse(fractionPart[2]) >= 5;
    final fraction = int.parse(fractionPart.substring(0, 2));
    return whole * 100 + fraction + (roundUp ? 1 : 0);
  }

  final fraction = fractionPart.isEmpty
      ? 0
      : int.parse(fractionPart.padRight(2, '0'));
  return whole * 100 + fraction;
}

/// Convierte céntimos a un texto editable (sin símbolo de moneda): 1250 ->
/// "12.50".
String centsToInput(int cents) => (cents / 100).toStringAsFixed(2);
