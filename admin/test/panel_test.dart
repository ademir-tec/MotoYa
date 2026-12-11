import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:motoya_admin/core/format.dart';
import 'package:motoya_admin/core/period.dart';
import 'package:motoya_admin/core/session.dart';
import 'package:motoya_admin/features/shell.dart';
import 'package:motoya_admin/features/team_screen.dart';
import 'package:motoya_admin/features/topups_screen.dart';
import 'package:motoya_admin/shared/account_actions.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  List<String> menu(Role role) => [
    for (final s in sections)
      if (s.visible(role)) s.label,
  ];

  test('each role sees only the sections it uses (3.4)', () {
    expect(menu(Role.agent), [
      'Tablero',
      'Conductores',
      'Recargas',
      'Pasajeros',
      'SOS y reclamos',
      'Reseñas',
      'Tarifas',
    ]);
    expect(menu(Role.admin), contains('Sugerencias'));
    expect(menu(Role.owner), contains('Sugerencias'));
    expect(menu(Role.admin), contains('Equipo'));
    expect(menu(Role.admin), isNot(contains('Finanzas')));
    expect(menu(Role.owner), containsAll(['Finanzas', 'Equipo', 'Historial']));
    // The accountant sees money, not people.
    expect(menu(Role.accountant), ['Tablero', 'Finanzas']);
  });

  test('top-ups paid inside the app say so', () {
    expect(
      topUpMedium({'method': 'yape', 'via': 'mercadopago'}),
      'Yape (Mercado Pago)',
    );
    expect(topUpMedium({'method': 'plin'}), 'Plin');
    expect(topUpMedium({'method': 'yape'}), 'Yape');
  });

  test('who creates which accounts (10.1)', () {
    expect(TeamScreen.creatableBy(Role.owner), [
      Role.agent,
      Role.admin,
      Role.accountant,
    ]);
    expect(TeamScreen.creatableBy(Role.admin), [Role.agent]);
    expect(TeamScreen.creatableBy(Role.agent), isEmpty);
  });

  test('suspension lengths offered follow each role limit', () {
    expect(AccountStatusButton.daysFor(Role.agent), [1, 3]);
    expect(AccountStatusButton.daysFor(Role.admin).last, 30);
    // Only the owner offers a permanent suspension (null).
    expect(AccountStatusButton.daysFor(Role.owner).last, isNull);
  });

  test('money and waiting times read like the app', () {
    expect(soles(7.8), 'S/ 7.80');
    expect(soles(null), 'S/ 0.00');
    expect(soles(-0.8), '− S/ 0.80');
    final now = DateTime(2026, 9, 29, 12);
    expect(
      ago(now.subtract(const Duration(minutes: 5)), now: now),
      'hace 5 min',
    );
    expect(ago(now.subtract(const Duration(hours: 3)), now: now), 'hace 3 h');
    expect(ago(null), '—');
  });

  group('Period', () {
    final monday = DateTime(2026, 9, 28, 17, 30);

    test('a week starts on Monday and has 7 days', () {
      final week = Period.current(PeriodKind.week, now: DateTime(2026, 10, 1));
      expect(week.start, DateTime(2026, 9, 28));
      expect(week.end, DateTime(2026, 10, 5));
      expect(week.buckets, hasLength(7));
    });

    test('bars: 24 hours, days of the month, 12 months', () {
      expect(
        Period.current(PeriodKind.day, now: monday).buckets,
        hasLength(24),
      );
      expect(
        Period.current(PeriodKind.month, now: monday).buckets,
        hasLength(30),
      );
      expect(
        Period.current(PeriodKind.year, now: monday).buckets,
        hasLength(12),
      );
    });

    test('each moment falls in its bar', () {
      final month = Period.current(PeriodKind.month, now: monday);
      expect(month.bucketOf(monday), 27);
      expect(month.bucketOf(DateTime(2026, 10, 1)), -1);
      expect(Period.current(PeriodKind.year, now: monday).bucketOf(monday), 8);
    });

    test('moving back and forth', () {
      final month = Period.current(PeriodKind.month, now: monday);
      expect(month.previous.start, DateTime(2026, 8));
      expect(month.previous.next, month);
    });
  });
}
