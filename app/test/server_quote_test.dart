import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/composition/features/passenger/passenger_home_controller.dart';
import 'package:motoya/composition/features/places/routing_service.dart';
import 'package:motoya/data/features/places/server_routing_service.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/routing_service.dart';

class _Routing implements RoutingService {
  _Routing(this.result);
  final Future<RouteResult> Function() result;
  @override
  Future<RouteResult> route(GeoPoint from, GeoPoint to) => result();
}

void main() {
  final quote = ServerQuote(
    id: 'q1',
    recommended: 8,
    min: 6,
    max: 9,
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
  );
  final route = RouteResult(
    points: [huamangaPlaces[0].point, huamangaPlaces[1].point],
    distanceKm: 2.1,
    minutes: 7,
    quote: quote,
  );

  test(
    'server prices and configurable limits drive the passenger offer',
    () async {
      final container = ProviderContainer(
        overrides: [
          passengerRoutingServiceProvider.overrideWithValue(
            _Routing(() async => route),
          ),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(passengerHomeProvider.notifier);
      await controller.setDestination(huamangaPlaces[1]);
      expect(container.read(passengerHomeProvider).recommended, 8);
      controller.setOffer(9.5);
      expect(container.read(passengerHomeProvider).offer, 8);
      controller.setOffer(6);
      expect(container.read(passengerHomeProvider).offer, 6);
      expect(container.read(passengerHomeProvider).route!.quote!.id, 'q1');
    },
  );

  test('provider failure clears the old quote and disables search', () async {
    var fail = false;
    final container = ProviderContainer(
      overrides: [
        passengerRoutingServiceProvider.overrideWithValue(
          _Routing(() async {
            if (fail) throw StateError('provider down');
            return route;
          }),
        ),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(passengerHomeProvider.notifier);
    await controller.setDestination(huamangaPlaces[1]);
    expect(container.read(passengerHomeProvider).canSearch, true);
    fail = true;
    await controller.setDestination(huamangaPlaces[2]);
    final state = container.read(passengerHomeProvider);
    expect(state.canSearch, false);
    expect(state.route, isNull);
    expect(state.routeFailure, isNotNull);
    expect(state.loadingRoute, false);
  });

  test('polyline uses precision six instead of Google precision five', () {
    final points = decodePolyline6('??_c`|@_gayB');
    expect(points.first.lat, 0);
    expect(points.last.lat, 1);
    expect(points.last.lng, 2);
  });
  test('malformed or empty geometry is rejected', () {
    for (final input in ['', '?', '~~~~~~~', '\u0000']) {
      expect(() => decodePolyline6(input), throwsFormatException);
    }
  });
}
