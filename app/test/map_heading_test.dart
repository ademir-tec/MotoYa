import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/driver/driver_presence.dart';
import 'package:motoya/features/passenger/huamanga_map.dart';
import 'package:motoya/features/passenger/map_markers.dart';
import 'package:motoya/features/places/place.dart';

void main() {
  const plaza = GeoPoint(-13.1588, -74.2243);

  test('headingTo is a compass direction', () {
    expect(plaza.headingTo(const GeoPoint(-13.1488, -74.2243)), closeTo(0, 1));
    expect(plaza.headingTo(const GeoPoint(-13.1588, -74.2143)), closeTo(90, 1));
    expect(
      plaza.headingTo(const GeoPoint(-13.1688, -74.2243)),
      closeTo(180, 1),
    );
    expect(
      plaza.headingTo(const GeoPoint(-13.1588, -74.2343)),
      closeTo(270, 1),
    );
  });

  test('the motorbike only turns after really moving', () {
    final tracker = HeadingTracker();
    tracker.update(plaza);
    // About 11 m east.
    expect(tracker.update(const GeoPoint(-13.1588, -74.2242)), closeTo(90, 1));
    // GPS noise of 2 m north while waiting keeps it facing east.
    expect(tracker.update(const GeoPoint(-13.15878, -74.2242)), closeTo(90, 1));
    expect(tracker.known, isTrue);
  });

  test('before moving, the motorbike faces along the route street', () {
    const route = [
      GeoPoint(-13.1588, -74.2243),
      GeoPoint(-13.1588, -74.2233),
      GeoPoint(-13.1578, -74.2233),
    ];
    const map = HuamangaMap(
      pickup: plaza,
      route: route,
      mover: GeoPoint(-13.1588, -74.22329),
    );
    // At the corner, where the street turns north.
    expect(moverHeading(map, HeadingTracker()), closeTo(0, 1));
    // Far from the route, nothing to go by.
    const lost = HuamangaMap(
      pickup: plaza,
      route: route,
      mover: GeoPoint(-13.17, -74.21),
    );
    expect(moverHeading(lost, HeadingTracker(45)), 45);
  });

  test('online drivers carry the way they are going', () {
    final presence = LocalDriverPresence();
    addTearDown(presence.dispose);
    presence.publish('d1', plaza);
    presence.publish('d1', const GeoPoint(-13.1578, -74.2243));
    expect(presence.current.single.heading, closeTo(0, 1));
    presence.remove('d1');
    expect(presence.current, isEmpty);
  });
}
