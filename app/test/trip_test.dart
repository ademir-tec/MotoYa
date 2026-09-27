import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/fare/fare_rules.dart';
import 'package:motoya/features/passenger/passenger_home_controller.dart';
import 'package:motoya/features/places/place.dart';
import 'package:motoya/features/ride/driver_summary.dart';
import 'package:motoya/features/ride/offer_service.dart';
import 'package:motoya/features/ride/ride_search_controller.dart';
import 'package:motoya/features/trip/trip_controller.dart';
import 'package:motoya/features/trip/trip_links.dart';
import 'package:motoya/shared/format.dart';
import 'package:motoya/features/trip/trip_service.dart';

const _pickup = GeoPoint(-13.16055, -74.22567);
const _destination = GeoPoint(-13.14, -74.22);

const sampleTrip = TripStart(
  draft: RideDraft(
    pickupName: 'Plaza Mayor',
    destinationName: 'UNSCH',
    pickup: _pickup,
    destination: _destination,
    route: [_pickup, _destination],
    distanceKm: 3,
    minutes: 10,
    recommended: 7.2,
    offer: 7.2,
    payment: PaymentMethod.yape,
  ),
  offer: DriverOffer(
    driver: DriverSummary(
      id: 'd1',
      name: 'Edwin Huamaní',
      rank: DriverRank.gold,
      rating: 4.8,
      trips: 1210,
      motorbike: 'Yamaha FZ 2.0',
      color: 'Azul',
      plate: '1395-8B',
    ),
    price: 7.2,
    etaMinutes: 4,
  ),
  pin: '4821',
);

/// With the default time scale (1 s = 30 s) the driver needs 8 s to arrive
/// (4 min), and the 10-minute trip lasts 20 s.
void main() {
  late ProviderContainer container;
  late FakeTripService service;

  TripController controller() => container.read(tripProvider.notifier);
  TripState state() => container.read(tripProvider);

  void run(void Function(FakeAsync async) body) {
    fakeAsync((async) {
      service = FakeTripService(timeScale: 30);
      container = ProviderContainer(
        overrides: [tripServiceProvider.overrideWithValue(service)],
      );
      controller().start(sampleTrip);
      body(async);
      container.dispose();
      service.cancel();
      async.flushTimers();
    });
  }

  test('the driver comes, arrives and says so in the chat', () {
    run((async) {
      expect(state().phase, TripPhase.enRoute);
      async.elapse(const Duration(seconds: 4));
      expect(state().driverPosition, isNotNull);
      expect(state().minutesLeft, lessThanOrEqualTo(2));

      async.elapse(const Duration(seconds: 5));
      expect(state().phase, TripPhase.waiting);
      expect(state().driverPosition, _pickup);
      expect(
        state().messages.map((m) => m.text),
        containsAll(['En camino', 'Estoy cerca', 'Ya llegué']),
      );
      expect(state().unreadMessages, 3);
    });
  });

  test('boarding starts the trip and it finishes at the agreed fare', () {
    run((async) {
      async.elapse(const Duration(seconds: 9));
      controller().boarded();
      expect(state().boarded, isTrue);

      async.elapse(const Duration(seconds: 2));
      expect(state().phase, TripPhase.onTrip);

      async.elapse(const Duration(seconds: 21));
      expect(state().phase, TripPhase.finished);
      expect(state().total, 7.2);
      expect(state().surcharge, 0);
    });
  });

  test('after 5 free minutes the wait costs S/ 0.50 per minute', () {
    run((async) {
      async.elapse(const Duration(seconds: 9));
      // Six minutes and some seconds of waiting at ×30.
      async.elapse(const Duration(seconds: 12));
      expect(state().freeWaitLeft, Duration.zero);
      expect(state().surcharge, 0.5);

      controller().boarded();
      async.elapse(const Duration(seconds: 23));
      expect(state().phase, TripPhase.finished);
      expect(state().total, closeTo(7.7, 1e-9));
    });
  });

  test('the driver may leave if nobody shows up', () {
    run((async) {
      async.elapse(const Duration(seconds: 9));
      async.elapse(const Duration(seconds: 21));
      expect(state().phase, TripPhase.noShow);
    });
  });

  test('cancelling never costs money, even after "Llegué" (RN-34)', () {
    run((async) {
      controller().cancel();
      expect(state().phase, TripPhase.none);

      controller().start(sampleTrip);
      async.elapse(const Duration(seconds: 9));
      expect(state().phase, TripPhase.waiting);
      controller().cancel();
      expect(state().phase, TripPhase.none);
    });
  });

  test('"¿Todo bien?" sends the SOS by itself after 60 s', () {
    run((async) {
      async.elapse(const Duration(seconds: 9));
      controller().boarded();
      async.elapse(const Duration(seconds: 3));
      service.debugSimulateStop();
      async.flushMicrotasks();
      expect(state().safetyCheckSecondsLeft, safetyCheckSeconds);

      async.elapse(const Duration(seconds: 30));
      expect(state().safetyCheckSecondsLeft, 30);
      expect(state().sosSent, isFalse);

      async.elapse(const Duration(seconds: 30));
      expect(state().safetyCheckSecondsLeft, isNull);
      expect(state().sosSent, isTrue);
      expect(state().sosAutomatic, isTrue);
      expect(state().sosPanelOpen, isTrue);
    });
  });

  test('answering "Estoy bien" closes the check and the trip goes on', () {
    run((async) {
      async.elapse(const Duration(seconds: 9));
      controller().boarded();
      async.elapse(const Duration(seconds: 3));
      service.debugSimulateStop();
      async.flushMicrotasks();
      final stoppedAt = state().progress;
      async.elapse(const Duration(seconds: 5));
      expect(state().progress, stoppedAt);

      controller().answerSafetyCheck(fine: true);
      expect(state().safetyCheckSecondsLeft, isNull);
      async.elapse(const Duration(seconds: 2));
      expect(state().progress, greaterThan(stoppedAt));
      expect(state().sosSent, isFalse);
    });
  });

  test('the driver answers chat messages', () {
    run((async) {
      controller().sendMessage('  Ya salgo ');
      expect(state().messages.last.text, 'Ya salgo');
      controller().markChatRead();
      async.elapse(const Duration(milliseconds: 1500));
      expect(
        state().messages.map((m) => m.text),
        contains('Ok, aquí te espero'),
      );
      expect(state().unreadMessages, greaterThanOrEqualTo(1));
    });
  });

  test('wait surcharge counts only full minutes after the free five', () {
    expect(WaitRules.surcharge(const Duration(minutes: 5)), 0);
    expect(WaitRules.surcharge(const Duration(minutes: 5, seconds: 59)), 0);
    expect(WaitRules.surcharge(const Duration(minutes: 6)), 0.5);
    expect(WaitRules.surcharge(const Duration(minutes: 8, seconds: 10)), 1.5);
  });

  test('pointAlong follows the path by distance', () {
    const a = GeoPoint(0, 0), b = GeoPoint(0, 1), c = GeoPoint(0, 3);
    expect(pointAlong([a, b, c], 0), a);
    expect(pointAlong([a, b, c], 1), c);
    expect(pointAlong([a, b, c], 0.5).lng, closeTo(1.5, 1e-6));
  });

  test('WhatsApp message names the driver, plate and route', () {
    final message = tripShareMessage(sampleTrip, DateTime(2026, 9, 23, 15, 5));
    expect(message, contains('Edwin Huamaní'));
    expect(message, contains('Placa 1395-8B'));
    expect(message, contains('De Plaza Mayor a UNSCH'));
    expect(message, contains('3:05 p. m.'));
    expect(message, isNot(contains('4821')));
    expect(formatClock(DateTime(2026, 1, 1, 0, 30)), '12:30 a. m.');
  });
}
