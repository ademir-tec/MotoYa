import 'package:cloud_firestore/cloud_firestore.dart' hide GeoPoint;
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/driver/firebase_driver_presence.dart';
import 'package:motoya/features/places/place.dart';

void main() {
  test('passengers see a point rounded to about 50 m (RN-57)', () {
    const exact = GeoPoint(-13.15883, -74.22437);
    final shown = approximate(exact);
    expect(shown.distanceKmTo(exact) * 1000, lessThan(40));
    // Nearby exact points fall on the same shown point.
    expect(approximate(const GeoPoint(-13.15881, -74.22439)), shown);
    expect(shown.lat * 2000, closeTo((shown.lat * 2000).roundToDouble(), 1e-6));
  });

  test('drivers not heard from in 3 minutes leave the map', () {
    final now = DateTime(2026, 9, 29, 10);
    Map<String, dynamic> point(int minutesAgo) => {
      'lat': -13.1590,
      'lng': -74.2245,
      'heading': 90,
      'at': Timestamp.fromDate(now.subtract(Duration(minutes: minutesAgo))),
    };
    final fresh = freshDrivers([
      point(1),
      point(5),
      {'lat': 0, 'lng': 0},
    ], now);
    expect(fresh, hasLength(1));
    expect(fresh.single.heading, 90);
  });
}
