import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/ride/offer_service.dart';
import 'package:motoya/features/ride/ride_search_controller.dart';

import 'trip_test.dart' show sampleTrip;

RideDraft _femaleFirst() {
  final d = sampleTrip.draft;
  return RideDraft(
    pickupName: d.pickupName,
    destinationName: d.destinationName,
    pickup: d.pickup,
    destination: d.destination,
    route: d.route,
    distanceKm: d.distanceKm,
    minutes: d.minutes,
    recommended: d.recommended,
    offer: d.offer,
    payment: d.payment,
    preferFemale: true,
  );
}

void main() {
  test('"Prefiero conductora" sends the request to women first (RN-64)', () {
    fakeAsync((async) {
      final container = ProviderContainer(
        overrides: [
          offerServiceProvider.overrideWithValue(FakeOfferService(speed: 50)),
        ],
      );
      final search = container.read(rideSearchProvider.notifier);
      search.start(_femaleFirst());
      expect(container.read(rideSearchProvider).femaleFirst, isTrue);

      async.elapse(const Duration(seconds: 5));
      final s = container.read(rideSearchProvider);
      expect(s.offers.keys, ['d2']); // Rosa Quispe
      expect(s.offers['d2']!.driver.female, isTrue);

      // A woman answered, so the request does not open to everyone.
      async.elapse(const Duration(seconds: 20));
      expect(container.read(rideSearchProvider).femaleFallback, isFalse);
      expect(container.read(rideSearchProvider).offers.keys, ['d2']);
      container.dispose();
      async.flushTimers();
    });
  });

  test('with no woman nearby it goes to everyone after 20 s (RN-64)', () {
    fakeAsync((async) {
      final men = FakeOfferService.defaultDrivers
          .where((d) => !d.$1.female)
          .toList();
      final container = ProviderContainer(
        overrides: [
          offerServiceProvider.overrideWithValue(
            FakeOfferService(speed: 50, drivers: men),
          ),
        ],
      );
      container.read(rideSearchProvider.notifier).start(_femaleFirst());

      async.elapse(const Duration(seconds: 19));
      expect(container.read(rideSearchProvider).offers, isEmpty);

      async.elapse(const Duration(seconds: 2));
      final s = container.read(rideSearchProvider);
      expect(s.femaleFirst, isFalse);
      expect(s.femaleFallback, isTrue);
      expect(s.radiusIndex, 0, reason: 'same radius before widening');
      expect(s.offers, isNotEmpty);
      container.dispose();
      async.flushTimers();
    });
  });
}
