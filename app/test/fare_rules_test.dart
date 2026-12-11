import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/fare/fare_rules.dart';

/// A moment given in Lima time (UTC-5), whatever the computer's zone.
DateTime lima(int y, int m, int d, int h, [int min = 0]) =>
    DateTime.utc(y, m, d, h + 5, min);

void main() {
  final day = lima(2026, 9, 23, 15, 15);

  group('recommended fare', () {
    test('3.25 km by day is S/ 7.00 (km × S/ 2.14)', () {
      expect(FareRules.recommended(3.25, day), 7.0);
    });

    test('never goes below the S/ 3.00 minimum (RN-04)', () {
      expect(FareRules.recommended(0.5, day), 3.0);
    });

    test('adds S/ 2.00 at night (RN-60)', () {
      expect(FareRules.recommended(3.25, lima(2026, 9, 23, 23, 40)), 9.0);
    });

    test('always S/ 0.50 steps, easy to pay in coins (the owner)', () {
      // 1.8 km × 2.14 = S/ 3.85 → S/ 4.00; 2.6 km = S/ 5.56 → S/ 5.50.
      expect(FareRules.recommended(1.8, day), 4.0);
      expect(FareRules.recommended(2.6, day), 5.5);
      for (var km = 0.3; km < 20; km += 0.37) {
        final fare = FareRules.recommended(km, day);
        expect(fare * 2, (fare * 2).roundToDouble(), reason: '$km km');
        final b = FareRules.bounds(fare);
        expect(b.min * 2, (b.min * 2).roundToDouble(), reason: '$km km');
        expect(b.min, greaterThanOrEqualTo(fare * 0.7 - 1e-9));
      }
    });
  });

  group('night window 11:00 p. m. to 4:30 a. m.', () {
    test(
      '22:59 is day',
      () => expect(FareRules.isNight(lima(2026, 1, 1, 22, 59)), isFalse),
    );
    test(
      '23:00 is night',
      () => expect(FareRules.isNight(lima(2026, 1, 1, 23)), isTrue),
    );
    test(
      '04:29 is night',
      () => expect(FareRules.isNight(lima(2026, 1, 1, 4, 29)), isTrue),
    );
    test(
      '04:30 is day',
      () => expect(FareRules.isNight(lima(2026, 1, 1, 4, 30)), isFalse),
    );
  });

  test('offer bounds are 70% to 200% of the recommendation (RN-03)', () {
    final b = FareRules.bounds(10);
    expect(b.min, 7);
    expect(b.max, 20);
    // 70% of S/ 4.50 is S/ 3.15: the lowest round price above it.
    expect(FareRules.bounds(4.5).min, 3.5);
  });

  test('lower bound never goes below the minimum fare', () {
    expect(FareRules.bounds(3).min, 3);
  });

  test('formatSoles', () => expect(formatSoles(7.8), 'S/ 7.80'));

  group('price typed by hand', () {
    test('reads the usual ways of writing soles', () {
      expect(FareRules.parseTyped('8'), 8.0);
      expect(FareRules.parseTyped('8,5'), 8.5);
      expect(FareRules.parseTyped('S/ 8.50'), 8.5);
      expect(FareRules.parseTyped('8.46'), 8.5);
      expect(FareRules.parseTyped('ocho'), isNull);
      expect(FareRules.parseTyped(''), isNull);
    });

    test('allows any amount within 70% and 200% (RN-02, RN-03)', () {
      expect(FareRules.offerError(8.3, 10), isNull);
      expect(FareRules.offerError(6.9, 10), 'Elige entre S/ 7.00 y S/ 20.00');
      expect(FareRules.offerError(20.1, 10), isNotNull);
    });

    test('never below S/ 3.00 (RN-04)', () {
      expect(FareRules.offerError(2.9, 3.5), 'Elige entre S/ 3.00 y S/ 7.00');
    });
  });

  test('commission is S/ 0.333 per km, to the cent (RN-11)', () {
    expect(DriverRules.commission(0.8), 0.27);
    expect(DriverRules.commission(3.0), 1.0);
    expect(DriverRules.commission(3.2), 1.07);
    expect(DriverRules.commission(4.5), 1.5);
    expect(DriverRules.commission(12.0), 4.0);
  });

  test('a phone set to another time zone sees the same night fare', () {
    // 04:44 UTC is 11:44 p. m. in Lima.
    expect(FareRules.isNight(DateTime.utc(2026, 9, 29, 4, 44)), isTrue);
    expect(FareRules.isNight(DateTime.utc(2026, 9, 29, 15)), isFalse);
  });
}
