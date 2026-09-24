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
}
