import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/passenger/passenger_home_controller.dart';
import 'package:motoya/features/places/place.dart';
import 'package:motoya/features/ride/offer_service.dart';
import 'package:motoya/features/ride/ride_search_controller.dart';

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
      controller().accept('d2');

      expect(state().status, SearchStatus.assigned);
      expect(state().accepted!.driver.id, 'd2');
      expect(state().pin, matches(RegExp(r'^\d{4}$')));
    },
  );
}
