import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/fare/fare_rules.dart';

void main() {
  final day = DateTime(2026, 9, 23, 15, 15);

  group('recommended fare', () {
    test('3.25 km by day is S/ 7.80 (km × S/ 2.40)', () {
      expect(FareRules.recommended(3.25, day), 7.8);
    });

    test('never goes below the S/ 3.00 minimum (RN-04)', () {
      expect(FareRules.recommended(0.5, day), 3.0);
    });

    test('adds S/ 2.00 at night (RN-60)', () {
      expect(FareRules.recommended(3.25, DateTime(2026, 9, 23, 23, 40)), 9.8);
    });
  });

  group('night window 11:00 p. m. to 4:30 a. m.', () {
    test(
      '22:59 is day',
      () => expect(FareRules.isNight(DateTime(2026, 1, 1, 22, 59)), isFalse),
    );
    test(
      '23:00 is night',
      () => expect(FareRules.isNight(DateTime(2026, 1, 1, 23)), isTrue),
    );
    test(
      '04:29 is night',
      () => expect(FareRules.isNight(DateTime(2026, 1, 1, 4, 29)), isTrue),
    );
    test(
      '04:30 is day',
      () => expect(FareRules.isNight(DateTime(2026, 1, 1, 4, 30)), isFalse),
    );
  });

  test('offer bounds are 70% to 200% of the recommendation (RN-03)', () {
    final b = FareRules.bounds(10);
    expect(b.min, 7);
    expect(b.max, 20);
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
      expect(FareRules.offerError(2.9, 3.4), 'Elige entre S/ 3.00 y S/ 6.80');
    });
  });

  test('commission is S/ 1.00 per started 3 km (section 4.3)', () {
    expect(DriverRules.commission(0.8), 1.0);
    expect(DriverRules.commission(3.0), 1.0);
    expect(DriverRules.commission(3.04), 1.0);
    expect(DriverRules.commission(3.1), 2.0);
    expect(DriverRules.commission(6.0), 2.0);
    expect(DriverRules.commission(6.1), 3.0);
    expect(DriverRules.commission(12.0), 4.0);
  });
}
