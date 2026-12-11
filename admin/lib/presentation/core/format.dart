import 'package:intl/intl.dart';
import 'package:motoya_admin/domain/core/format.dart';

final _date = DateFormat('d MMM yyyy', 'es');

final _dateTime = DateFormat('d MMM, HH:mm', 'es');

String date(Object? value) {
  final d = asDate(value);

  return d == null ? '—' : _date.format(d);
}

String dateTime(Object? value) {
  final d = asDate(value);

  return d == null ? '—' : _dateTime.format(d);
}
