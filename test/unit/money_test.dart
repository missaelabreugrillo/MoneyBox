import 'package:flutter_test/flutter_test.dart';
import 'package:money_box/core/utils/money.dart';

void main() {
  group('parseMoneyToCents', () {
    test('acepta enteros y decimales con punto o coma', () {
      expect(parseMoneyToCents('12'), 1200);
      expect(parseMoneyToCents('12.5'), 1250);
      expect(parseMoneyToCents('12.50'), 1250);
      expect(parseMoneyToCents('12,50'), 1250);
      expect(parseMoneyToCents('0,99'), 99);
      expect(parseMoneyToCents(' 100 '), 10000);
      expect(parseMoneyToCents('0'), 0);
    });

    test('acepta símbolos de moneda y separadores de miles', () {
      expect(parseMoneyToCents(r'$1,234.56'), 123456);
      expect(parseMoneyToCents('1.234,56'), 123456);
      expect(parseMoneyToCents('1,200'), 120000);
      expect(parseMoneyToCents('1.200'), 120000);
      expect(parseMoneyToCents('1.234.567'), 123456700);
      expect(parseMoneyToCents('1,234,567.8'), 123456780);
      expect(parseMoneyToCents('€ 1.234,5'), 123450);
      expect(parseMoneyToCents('S/ 25'), 2500);
    });

    test('un separador seguido de 3 dígitos se interpreta como miles', () {
      expect(parseMoneyToCents('1,999'), 199900);
      expect(parseMoneyToCents('2.500'), 250000);
    });

    test('redondea al céntimo cuando hay más de dos decimales', () {
      expect(parseMoneyToCents('1.234,567'), 123457);
      expect(parseMoneyToCents('1.234,564'), 123456);
      expect(parseMoneyToCents('1.234,5'), 123450);
    });

    test('rechaza textos que no son importes válidos', () {
      expect(parseMoneyToCents(''), isNull);
      expect(parseMoneyToCents('   '), isNull);
      expect(parseMoneyToCents('abc'), isNull);
      expect(parseMoneyToCents('-10'), isNull);
      expect(parseMoneyToCents('-0.01'), isNull);
      expect(parseMoneyToCents('12.3456'), isNull);
      expect(parseMoneyToCents('12.'), isNull);
      expect(parseMoneyToCents('.50'), isNull);
      expect(parseMoneyToCents('.'), isNull);
      expect(parseMoneyToCents('1,23,4'), isNull);
      expect(parseMoneyToCents('1.2.3'), isNull);
      expect(parseMoneyToCents('1..000'), isNull);
    });
  });

  group('centsToInput', () {
    test('convierte céntimos a texto editable con dos decimales', () {
      expect(centsToInput(1250), '12.50');
      expect(centsToInput(5), '0.05');
      expect(centsToInput(0), '0.00');
      expect(centsToInput(100000), '1000.00');
      expect(centsToInput(-1250), '-12.50');
    });

    test('es reversible con parseMoneyToCents', () {
      for (final cents in [0, 1, 99, 100, 1250, 123456, 9999999]) {
        expect(parseMoneyToCents(centsToInput(cents)), cents);
      }
    });
  });

  group('formatMoney', () {
    test('formatea en USD con dos decimales y separador de miles', () {
      expect(formatMoney(0), r'$0.00');
      expect(formatMoney(5), r'$0.05');
      expect(formatMoney(1250), r'$12.50');
      expect(formatMoney(123456), r'$1,234.56');
      expect(formatMoney(-1250), r'-$12.50');
    });

    test('muestra el signo + solo si se pide y el importe es positivo', () {
      expect(formatMoney(123456, showPlus: true), r'+$1,234.56');
      expect(formatMoney(0, showPlus: true), r'$0.00');
      expect(formatMoney(-500, showPlus: true), r'-$5.00');
    });

    test('usa el símbolo de la moneda elegida', () {
      expect(formatMoney(100, currencyCode: 'PEN'), contains('S/'));
      expect(formatMoney(100, currencyCode: 'GBP'), contains('£'));
      expect(formatMoney(100, currencyCode: 'BRL'), contains(r'R$'));
    });

    test('una moneda desconocida cae en USD', () {
      expect(formatMoney(100, currencyCode: 'XXX'), r'$1.00');
      expect(currencyByCode('XXX').code, 'USD');
    });
  });

  group('formatMoneyCompact', () {
    test('abrevia miles y millones', () {
      expect(formatMoneyCompact(0), r'$0');
      expect(formatMoneyCompact(12345), r'$123');
      expect(formatMoneyCompact(123456), r'$1.2k');
      expect(formatMoneyCompact(-50000), r'-$500');
      expect(formatMoneyCompact(12340000), r'$123k');
      expect(formatMoneyCompact(123456789), r'$1.2M');
      expect(formatMoneyCompact(-250000000), r'-$2.5M');
    });
  });
}
