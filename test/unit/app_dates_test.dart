import 'package:flutter_test/flutter_test.dart';
import 'package:money_box/core/utils/app_dates.dart';
import 'package:money_box/domain/models/enums.dart';

void main() {
  group('addMonthsClamped', () {
    test('ajusta al último día del mes destino cuando el día no existe', () {
      expect(addMonthsClamped(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
      expect(addMonthsClamped(DateTime(2028, 1, 31), 1), DateTime(2028, 2, 29));
      expect(addMonthsClamped(DateTime(2026, 3, 31), -1), DateTime(2026, 2, 28));
      expect(addMonthsClamped(DateTime(2026, 5, 31), 1), DateTime(2026, 6, 30));
    });

    test('cruza años y conserva el día cuando existe', () {
      expect(addMonthsClamped(DateTime(2026, 12, 15), 1), DateTime(2027, 1, 15));
      expect(addMonthsClamped(DateTime(2026, 1, 15), -1), DateTime(2025, 12, 15));
      expect(addMonthsClamped(DateTime(2026, 12, 31), 12), DateTime(2027, 12, 31));
      expect(addMonthsClamped(DateTime(2026, 2, 28), 12), DateTime(2027, 2, 28));
    });
  });

  group('addRecurrence', () {
    test('semanal suma 7 días', () {
      expect(
        addRecurrence(DateTime(2026, 3, 28), RecurrenceFrequency.weekly),
        DateTime(2026, 4, 4),
      );
      expect(
        addRecurrence(DateTime(2026, 12, 29), RecurrenceFrequency.weekly),
        DateTime(2027, 1, 5),
      );
    });

    test('mensual y anual usan addMonthsClamped', () {
      expect(
        addRecurrence(DateTime(2026, 1, 31), RecurrenceFrequency.monthly),
        DateTime(2026, 2, 28),
      );
      expect(
        addRecurrence(DateTime(2028, 2, 29), RecurrenceFrequency.yearly),
        DateTime(2029, 2, 28),
      );
    });
  });

  group('shiftMonth / monthKeyDate', () {
    test('desplaza meses cruzando años', () {
      expect(shiftMonth((year: 2026, month: 1), -1), (year: 2025, month: 12));
      expect(shiftMonth((year: 2026, month: 12), 1), (year: 2027, month: 1));
      expect(shiftMonth((year: 2026, month: 6), -17), (year: 2025, month: 1));
      expect(shiftMonth((year: 2026, month: 3), 0), (year: 2026, month: 3));
    });

    test('monthKeyDate devuelve el primer día del mes', () {
      expect(monthKeyDate((year: 2026, month: 7)), DateTime(2026, 7, 1));
    });

    test('monthKeyOf ignora el día y la hora', () {
      expect(monthKeyOf(DateTime(2026, 7, 31, 23, 59)), (year: 2026, month: 7));
    });
  });

  group('formatos en español', () {
    test('formatMonthYear capitaliza el mes', () {
      expect(formatMonthYear((year: 2026, month: 12)), 'Diciembre 2026');
      expect(formatMonthYear((year: 2026, month: 1)), 'Enero 2026');
      expect(formatMonthYearOf(DateTime(2025, 8, 20)), 'Agosto 2025');
    });

    test('formatDate y formatDateLong', () {
      expect(formatDate(DateTime(2026, 12, 28)), '28 dic 2026');
      expect(formatDate(DateTime(2026, 3, 5)), '5 mar 2026');
      expect(formatDateLong(DateTime(2026, 12, 28)), '28 de diciembre de 2026');
      expect(formatDateLong(DateTime(2026, 1, 1)), '1 de enero de 2026');
    });

    test('monthName y capitalize', () {
      expect(monthName(1), 'enero');
      expect(monthName(12), 'diciembre');
      expect(monthName(13), 'enero');
      expect(monthName(0), 'diciembre');
      expect(capitalize('hola'), 'Hola');
      expect(capitalize(''), '');
    });
  });

  group('daysInMonth / dateOnly', () {
    test('días de cada mes incluyendo bisiestos', () {
      expect(daysInMonth(2026, 1), 31);
      expect(daysInMonth(2026, 2), 28);
      expect(daysInMonth(2028, 2), 29);
      expect(daysInMonth(2026, 4), 30);
      expect(daysInMonth(2026, 12), 31);
    });

    test('dateOnly elimina la hora', () {
      expect(dateOnly(DateTime(2026, 5, 10, 18, 45, 30)), DateTime(2026, 5, 10));
    });
  });
}
