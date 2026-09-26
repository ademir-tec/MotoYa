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
      expect(found.place!.name, 'Jirón Asamblea 250');
      expect(found.place!.detail, 'Tu ubicación · Cercado');
      expect(found.place!.point, _inHuamanga);
    });

    test('without an address it still reads as the passenger spot', () async {
      final found = await locateCurrentPlace(
        _FakeLocation((point: _inHuamanga, problem: null)),
        FallbackGeocodingService(_BrokenGeocoding()),
      );
      expect(found.place!.name, 'Tu ubicación');
      expect(found.place!.detail, startsWith('A unos'));
    });

    test('a position outside the service area is refused', () async {
      final found = await locateCurrentPlace(
        _FakeLocation((point: const GeoPoint(-12.05, -77.04), problem: null)),
        _FakeGeocoding(),
      );
      expect(found.place, isNull);
      expect(found.point, isNotNull);
      expect(found.error, 'Tu ubicación está fuera de la zona de MotoYa');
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

    await container.read(passengerHomeProvider.notifier).locateOnStart();
    final state = container.read(passengerHomeProvider);
    expect(state.pickup.name, 'Jirón Asamblea 250');
    expect(state.showMyLocation, isTrue);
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
