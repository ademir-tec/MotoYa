/// "3:15 p. m.", the way clocks read in Peru.
String formatClock(DateTime time) {
  final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${time.hour < 12 ? 'a. m.' : 'p. m.'}';
}

const _months = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'set',
  'oct',
  'nov',
  'dic',
];

/// "23 set · 3:15 p. m." Peru writes "setiembre".
String formatDayTime(DateTime time) =>
    '${time.day} ${_months[time.month - 1]} · ${formatClock(time)}';

/// "987 654 321": a Peruvian mobile in groups of three.
String formatPhone(String digits) => digits.length == 9
    ? '${digits.substring(0, 3)} ${digits.substring(3, 6)} ${digits.substring(6)}'
    : digits;

const _monthNames = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'setiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// "15/01/2027", the way documents print their dates.
String formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

/// "17 de octubre", for dates people plan around.
String formatDayMonth(DateTime date) =>
    '${date.day} de ${_monthNames[date.month - 1]}';
