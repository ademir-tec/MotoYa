import 'package:motoya_admin/domain/panel_data.dart';

/// Prices as the app shows them: "S/ 7.80", and "− S/ 0.80" for money

/// that leaves a balance.

String soles(num? value) {
  final v = value ?? 0;

  final text = 'S/ ${v.abs().toStringAsFixed(2)}';

  return v < 0 && text != 'S/ 0.00' ? '− $text' : text;
}

DateTime? asDate(Object? value) => switch (value) {
  PanelInstant t => t.toDate(),

  DateTime d => d,

  _ => null,
};

/// "hace 5 min", for queues where waiting time matters.

String ago(Object? value, {DateTime? now}) {
  final d = asDate(value);

  if (d == null) return '—';

  final diff = (now ?? DateTime.now()).difference(d);

  if (diff.inMinutes < 1) return 'ahora';

  if (diff.inMinutes < 60) return 'hace ${diff.inMinutes} min';

  if (diff.inHours < 24) return 'hace ${diff.inHours} h';

  return 'hace ${diff.inDays} d';
}
