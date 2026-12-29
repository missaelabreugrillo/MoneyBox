import 'dart:math' as math;

import '../../domain/models/enums.dart';

/// Clave que identifica un mes concreto (año + mes). Los records de Dart tienen
/// igualdad estructural, así que se pueden usar como argumento de providers.
typedef MonthKey = ({int year, int month});

const List<String> kMonthNames = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

const List<String> kMonthShortNames = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

/// Devuelve la fecha sin hora (medianoche local).
DateTime dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

/// Primer día del mes indicado.
DateTime monthStart(int year, int month) => DateTime(year, month, 1);

/// Número de días que tiene un mes.
int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// Suma [months] meses a [date]. Si el día no existe en el mes destino
/// (por ejemplo 31 de enero + 1 mes), se ajusta al último día de ese mes.
DateTime addMonthsClamped(DateTime date, int months) {
  final target = DateTime(date.year, date.month + months, 1);
  final day = math.min(date.day, daysInMonth(target.year, target.month));
  return DateTime(target.year, target.month, day);
}

/// Siguiente fecha de una regla recurrente.
DateTime addRecurrence(DateTime date, RecurrenceFrequency frequency) {
  return switch (frequency) {
    RecurrenceFrequency.weekly => DateTime(date.year, date.month, date.day + 7),
    RecurrenceFrequency.monthly => addMonthsClamped(date, 1),
    RecurrenceFrequency.yearly => addMonthsClamped(date, 12),
  };
}

MonthKey monthKeyOf(DateTime date) => (year: date.year, month: date.month);

/// Desplaza un mes [delta] posiciones (negativo para ir hacia atrás).
MonthKey shiftMonth(MonthKey key, int delta) {
  final date = DateTime(key.year, key.month + delta, 1);
  return (year: date.year, month: date.month);
}

DateTime monthKeyDate(MonthKey key) => DateTime(key.year, key.month, 1);

String monthName(int month) => kMonthNames[((month - 1) % 12 + 12) % 12];

String capitalize(String text) {
  if (text.isEmpty) return text;
  return '${text[0].toUpperCase()}${text.substring(1)}';
}

/// "Diciembre 2026"
String formatMonthYear(MonthKey key) =>
    capitalize('${monthName(key.month)} ${key.year}');

String formatMonthYearOf(DateTime date) => formatMonthYear(monthKeyOf(date));

/// "28 dic 2026"
String formatDate(DateTime date) =>
    '${date.day} ${kMonthShortNames[date.month - 1]} ${date.year}';

/// "28 de diciembre de 2026"
String formatDateLong(DateTime date) =>
    '${date.day} de ${monthName(date.month)} de ${date.year}';
