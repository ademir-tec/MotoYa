import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/places/place.dart';
import 'package:motoya/features/trip/route_follower.dart';

void main() {
  // An L-shaped street: 220 m east, then 220 m north.
  const corner = GeoPoint(-13.1600, -74.2230);
  const route = [
    GeoPoint(-13.1600, -74.2250),
    corner,
    GeoPoint(-13.1580, -74.2230),
  ];

  test('a point is projected onto the street it is on', () {
    final length = pathLengthKm(route);
    expect(length, closeTo(0.44, 0.01));
    // 10 m beside the second street, halfway up it.
    final on = projectOnPath(route, const GeoPoint(-13.1590, -74.22291));
    expect(on.offKm, lessThan(0.015));
    expect(on.alongKm, closeTo(length * 0.75, 0.01));
    expect(
      pointAtKm(route, route.first.distanceKmTo(corner)).distanceKmTo(corner),
      lessThan(0.001),
    );
  });

  test('the line behind the motorbike disappears as it rides', () {
    // Halfway up the second street: the first street is gone.
    final ahead = pathAhead(route, const GeoPoint(-13.1590, -74.22291));
    expect(ahead, hasLength(2));
    expect(
      ahead.first.distanceKmTo(const GeoPoint(-13.1590, -74.2230)),
      lessThan(0.002),
    );
    expect(ahead.last, route.last);
    expect(pathLengthKm(ahead), closeTo(pathLengthKm(route) / 4, 0.01));
    // Before the start, the whole route is still ahead.
    expect(pathAhead(route, route.first), hasLength(3));
  });

  test(
    'between updates the motorbike follows the street, not the diagonal',
    () {
      final follower = RouteFollower(steps: 10)..follow(route);
      follower.stepsTo(route.first);
      // Next update: already past the corner.
      final steps = follower.stepsTo(const GeoPoint(-13.1585, -74.2230));
      expect(steps, hasLength(10));
      // Some step goes through the corner: it did not cut across the block.
      final closest = steps
          .map((p) => p.distanceKmTo(corner))
          .reduce((a, b) => a < b ? a : b);
      expect(closest, lessThan(0.03));
      // Every step is on the street.
      for (final p in steps) {
        expect(projectOnPath(route, p).offKm, lessThan(0.001));
      }
    },
  );

  test('off the route, the motorbike goes to the real position', () {
    final follower = RouteFollower()..follow(route);
    const elsewhere = GeoPoint(-13.1650, -74.2300);
    expect(follower.stepsTo(elsewhere), [elsewhere]);
    expect(follower.kmLeft(elsewhere), isNull);
    expect(follower.kmLeft(route.first), closeTo(pathLengthKm(route), 0.001));
  });
}
