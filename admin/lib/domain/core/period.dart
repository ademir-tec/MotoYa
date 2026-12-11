enum PeriodKind {
  day('Día'),
  week('Semana'),
  month('Mes'),
  year('Año');

  const PeriodKind(this.label);
  final String label;
}

/// A stretch of time to look at the numbers: one day, a week starting on
/// Monday, a month or a year.
class Period {
  const Period._(this.kind, this.start);

  /// The one that includes [now].
  factory Period.current(PeriodKind kind, {DateTime? now}) {
    final n = now ?? DateTime.now();
    return Period._(kind, switch (kind) {
      PeriodKind.day => DateTime(n.year, n.month, n.day),
      PeriodKind.week => DateTime(n.year, n.month, n.day - (n.weekday - 1)),
      PeriodKind.month => DateTime(n.year, n.month),
      PeriodKind.year => DateTime(n.year),
    });
  }

  final PeriodKind kind;
  final DateTime start;

  /// The first moment after the period.
  DateTime get end => _shift(1);

  Period get previous => Period._(kind, _shift(-1));
  Period get next => Period._(kind, _shift(1));

  bool get isCurrent =>
      !DateTime.now().isBefore(start) && DateTime.now().isBefore(end);

  DateTime _shift(int n) => switch (kind) {
    PeriodKind.day => DateTime(start.year, start.month, start.day + n),
    PeriodKind.week => DateTime(start.year, start.month, start.day + 7 * n),
    PeriodKind.month => DateTime(start.year, start.month + n),
    PeriodKind.year => DateTime(start.year + n),
  };

  /// Which bar [moment] falls in, or -1 outside the period.
  int bucketOf(DateTime moment) {
    if (moment.isBefore(start) || !moment.isBefore(end)) return -1;
    return switch (kind) {
      PeriodKind.day => moment.hour,
      PeriodKind.week || PeriodKind.month => DateTime(
        moment.year,
        moment.month,
        moment.day,
      ).difference(start).inDays,
      PeriodKind.year => moment.month - 1,
    };
  }

  @override
  bool operator ==(Object other) =>
      other is Period && other.kind == kind && other.start == start;

  @override
  int get hashCode => Object.hash(kind, start);
}
