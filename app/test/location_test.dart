import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/passenger/passenger_home_controller.dart';
import 'package:motoya/features/places/current_place.dart';
import 'package:motoya/features/places/geocoding_service.dart';
import 'package:motoya/features/places/location_service.dart';
import 'package:motoya/features/places/place.dart';
import 'package:motoya/features/places/routing_service.dart';

class _FakeLocation implements LocationService {
  _FakeLocation(this.result);

  final LocationResult result;

  @override
  Future<LocationResult> current() async => result;

  @override
  Future<bool> isGranted() async => result.point != null;

  @override
  Future<GeoPoint?> lastKnown() async => last;

  /// What the phone remembers from before, if anything.
  GeoPoint? last;

  @override
  Future<void> openSettings(LocationProblem problem) async {}
}

class _FakeGeocoding implements GeocodingService {
  @override
  Future<Place> reverse(GeoPoint point) async =>
      Place('map:x', 'Jirón Asamblea 250', 'Cercado', point);
}

class _BrokenGeocoding implements GeocodingService {
  @override
  Future<Place> reverse(GeoPoint point) => Future.error(Exception('offline'));
}

const _inHuamanga = GeoPoint(-13.158, -74.223);

void main() {
  group('pickup from GPS (RF-P03)', () {
    test('a position in Huamanga becomes the pickup address', () async {
      final found = await locateCurrentPlace(
        _FakeLocation((point: _inHuamanga, problem: null)),
        _FakeGeocoding(),
      );
      // The street, never "Tu ubicación": the driver has to read it.
      expect(found.place!.name, 'Jirón Asamblea 250');
      expect(found.place!.detail, 'Cercado');
      expect(found.place!.point, _inHuamanga);
    });

    test(
      'without an address it says how far the closest known place is',
      () async {
        final found = await locateCurrentPlace(
          _FakeLocation((point: _inHuamanga, problem: null)),
          FallbackGeocodingService(_BrokenGeocoding()),
        );
        expect(found.place!.name, startsWith('A unos'));
        expect(found.place!.name, endsWith('Parque de la Magdalena'));
      },
    );

    test('a position outside the service area is refused', () async {
      final found = await locateCurrentPlace(
        _FakeLocation((point: const GeoPoint(-12.05, -77.04), problem: null)),
        _FakeGeocoding(),
      );
      expect(found.place, isNull);
      expect(found.point, isNotNull);
      expect(found.error, 'Estás fuera de Huamanga: $outsideServiceArea');
    });

    test('a denied permission explains what to do', () async {
      final found = await locateCurrentPlace(
        _FakeLocation((point: null, problem: LocationProblem.deniedForever)),
        _FakeGeocoding(),
      );
      expect(found.problem, LocationProblem.deniedForever);
      expect(found.error, contains('Ajustes'));
    });
  });

  test('on opening, the home uses the GPS position as pickup', () async {
    final container = ProviderContainer(
      overrides: [
        locationServiceProvider.overrideWithValue(
          _FakeLocation((point: _inHuamanga, problem: null)),
        ),
        geocodingServiceProvider.overrideWithValue(_FakeGeocoding()),
        routingServiceProvider.overrideWithValue(EstimatedRoutingService()),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(passengerHomeProvider.notifier);
    await controller.locateOnStart();
    // The pin goes where the GPS says; no search until its street arrives,
    // because the driver has to read it.
    await controller.setDestination(huamangaPlaces[1]);
    var s = container.read(passengerHomeProvider);
    if (s.locatingPickup) expect(s.canSearch, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    s = container.read(passengerHomeProvider);
    expect(s.locatingPickup, isFalse);
    expect(s.pickup.name, 'Jirón Asamblea 250');
    expect(s.pickup.point, _inHuamanga);
    expect(s.canSearch, isTrue);
  });

  test('the last known position gives a pin at once; the fresh fix only '
      'moves it when it is more than 30 m off', () async {
    Future<GeoPoint> pickupAfterStart(GeoPoint remembered) async {
      final gps = _FakeLocation((point: _inHuamanga, problem: null))
        ..last = remembered;
      final container = ProviderContainer(
        overrides: [
          locationServiceProvider.overrideWithValue(gps),
          geocodingServiceProvider.overrideWithValue(_FakeGeocoding()),
          routingServiceProvider.overrideWithValue(EstimatedRoutingService()),
        ],
      );
      addTearDown(container.dispose);
      await container.read(passengerHomeProvider.notifier).locateOnStart();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return container.read(passengerHomeProvider).pickup.point;
    }

    // 10 m from the fresh fix: the first pin stays.
    const near = GeoPoint(-13.15809, -74.22300);
    expect(await pickupAfterStart(near), near);
    // 500 m away (the phone moved since): the fresh fix wins.
    expect(
      await pickupAfterStart(const GeoPoint(-13.1625, -74.2230)),
      _inHuamanga,
    );
  });

  test('a destination under 100 m from the pickup gets no fare', () async {
    final container = ProviderContainer(
      overrides: [
        routingServiceProvider.overrideWithValue(EstimatedRoutingService()),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(passengerHomeProvider.notifier);
    final plaza = huamangaPlaces.first;

    await controller.setDestination(
      Place('saved-1', 'Casa', 'Casa · Portal', plaza.point.offsetKm(0.05, 0)),
    );
    var s = container.read(passengerHomeProvider);
    expect(s.tooClose, isTrue);
    expect(s.route, isNull);
    expect(s.canSearch, isFalse);

    await controller.setDestination(huamangaPlaces[1]);
    s = container.read(passengerHomeProvider);
    expect(s.tooClose, isFalse);
    expect(s.canSearch, isTrue);
  });

  test('a pickup chosen meanwhile is not replaced by the GPS', () async {
    final container = ProviderContainer(
      overrides: [
        locationServiceProvider.overrideWithValue(
          _FakeLocation((point: _inHuamanga, problem: null)),
        ),
        geocodingServiceProvider.overrideWithValue(_FakeGeocoding()),
        routingServiceProvider.overrideWithValue(EstimatedRoutingService()),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(passengerHomeProvider.notifier);

    final locating = controller.locateOnStart();
    await controller.setPickup(huamangaPlaces[2]);
    await locating;
    expect(container.read(passengerHomeProvider).pickup, huamangaPlaces[2]);
  });
}
