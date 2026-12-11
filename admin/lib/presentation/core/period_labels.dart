import 'package:intl/intl.dart';
import 'package:motoya_admin/domain/core/period.dart';

extension PeriodPresentation on Period {
  /// "Lunes 28 de septiembre", "22 – 28 sept", "Septiembre 2026", "2026".
  String get label {
    String cap(String s) => s[0].toUpperCase() + s.substring(1);
    return switch (kind) {
      PeriodKind.day => cap(DateFormat("EEEE d 'de' MMMM", 'es').format(start)),
      PeriodKind.week =>
        '${DateFormat('d MMM', 'es').format(start)} – '
            '${DateFormat('d MMM yyyy', 'es').format(end.subtract(const Duration(days: 1)))}',
      PeriodKind.month => cap(DateFormat('MMMM yyyy', 'es').format(start)),
      PeriodKind.year => '${start.year}',
    };
  }

  /// The bars of its chart: hours of a day, days of a week or month,
  /// months of a year.
  List<(DateTime, String)> get buckets {
    final out = <(DateTime, String)>[];
    var at = start;
    while (at.isBefore(end)) {
      switch (kind) {
        case PeriodKind.day:
          out.add((at, '${at.hour}h'));
          at = at.add(const Duration(hours: 1));
        case PeriodKind.week:
          out.add((at, DateFormat('E d', 'es').format(at)));
          at = DateTime(at.year, at.month, at.day + 1);
        case PeriodKind.month:
          out.add((at, '${at.day}'));
          at = DateTime(at.year, at.month, at.day + 1);
        case PeriodKind.year:
          out.add((at, DateFormat('MMM', 'es').format(at)));
          at = DateTime(at.year, at.month + 1);
      }
    }
    return out;
  }
}
