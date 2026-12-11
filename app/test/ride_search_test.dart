import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/passenger/passenger_home_controller.dart';
import 'package:motoya/features/places/place.dart';
import 'package:motoya/features/ride/offer_service.dart';
import 'package:motoya/features/ride/ride_search_controller.dart';

/// Keeps what the passenger's phone sends to the server.
class _RecordingOffers extends FakeOfferService {
  _RecordingOffers() : super(speed: 50);

  RideRequest? sent;
  var requests = 0;

  @override
  Stream<DriverOffer> request(RideRequest request) {
    sent = request;
    requests++;
    return super.request(request);
  }
}

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [
        offerServiceProvider.overrideWithValue(FakeOfferService(speed: 50)),
      ],
    );
  });
  tearDown(() => container.dispose());

  RideSearchController controller() =>
      container.read(rideSearchProvider.notifier);
  RideSearchState state() => container.read(rideSearchProvider);

  const draft = RideDraft(
    pickupName: 'Plaza Mayor',
    destinationName: 'UNSCH',
    pickup: GeoPoint(-13.16055, -74.22567),
    destination: GeoPoint(-13.14, -74.22),
    route: [GeoPoint(-13.16055, -74.22567), GeoPoint(-13.14, -74.22)],
    distanceKm: 4.2,
    minutes: 15,
    recommended: 10,
    offer: 10,
    payment: PaymentMethod.yape,
  );

  test('drivers get the exact address, never "Casa"', () {
    final offers = _RecordingOffers();
    final c = ProviderContainer(
      overrides: [offerServiceProvider.overrideWithValue(offers)],
    );
    addTearDown(c.dispose);
    c
        .read(rideSearchProvider.notifier)
        .start(
          RideDraft(
            pickupName: draft.pickupName,
            destinationName: 'Casa',
            destinationAddress: 'Jirón Bellido 541 · Cercado',
            pickup: draft.pickup,
            destination: draft.destination,
            route: draft.route,
            distanceKm: draft.distanceKm,
            minutes: draft.minutes,
            recommended: draft.recommended,
            offer: draft.offer,
            payment: draft.payment,
          ),
        );
    expect(offers.sent!.pickupName, 'Plaza Mayor');
    expect(offers.sent!.destinationName, 'Jirón Bellido 541 · Cercado');
    // The passenger's own screens keep "Casa".
    expect(c.read(rideSearchProvider).draft!.destinationName, 'Casa');
    c.read(rideSearchProvider.notifier).cancel();
  });

  test('a double tap on "Buscar moto" asks once', () {
    final offers = _RecordingOffers();
    final c = ProviderContainer(
      overrides: [offerServiceProvider.overrideWithValue(offers)],
    );
    addTearDown(c.dispose);
    c.read(rideSearchProvider.notifier)
      ..start(draft)
      ..start(draft);
    expect(offers.requests, 1);
    c.read(rideSearchProvider.notifier).cancel();
  });

  Future<void> waitForOffers() =>
      Future.delayed(const Duration(milliseconds: 400));

  test(
    'drivers who accept the price come first, gold before others (RN-68)',
    () async {
      controller().start(draft);
      await waitForOffers();

      expect(state().acceptedOffers.map((o) => o.driver.id), ['d1', 'd3']);
      expect(state().counterOffers.map((o) => o.driver.id), ['d2', 'd4']);
      expect(state().counterOffers.first.price, 11);
    },
  );

  test(
    'raising the offer turns counter-offers into acceptances (RN-07)',
    () async {
      controller().start(draft);
      await waitForOffers();

      controller().changeOffer(0.5);
      controller().changeOffer(0.5);
      expect(state().offerChanged, isTrue);
      controller().resendOffer();

      expect(
        state().acceptedOffers.map((o) => o.driver.id),
        containsAll(['d1', 'd2', 'd3']),
      );
      expect(state().counterOffers.map((o) => o.driver.id), ['d4']);
    },
  );

  test('rejected drivers do not come back', () async {
    controller().start(draft);
    await waitForOffers();
    controller().reject('d4');
    controller().resendOffer();
    expect(state().offers.containsKey('d4'), isFalse);
  });

  test(
    'accepting assigns the driver and creates a 4-digit PIN (RN-62)',
    () async {
      controller().start(draft);
      await waitForOffers();
      await controller().accept('d2');

      expect(state().status, SearchStatus.assigned);
      expect(state().accepted!.driver.id, 'd2');
      expect(state().pin, matches(RegExp(r'^\d{4}$')));
    },
  );
}
