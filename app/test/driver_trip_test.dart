import 'dart:math' as math;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/driver/driver_request_service.dart';
import 'package:motoya/features/driver/driver_trip_controller.dart';
import 'package:motoya/features/driver/driver_trip_service.dart';
import 'package:motoya/features/driver/route_guide.dart';
import 'package:motoya/features/driver/wallet.dart';
import 'package:motoya/features/passenger/passenger_home_controller.dart';
import 'package:motoya/features/places/place.dart';
import 'package:motoya/features/places/routing_service.dart';

// An L-shaped street: 200 m north, then 150 m east.
const _a = GeoPoint(-13.1600, -74.2250);
const _b = GeoPoint(-13.1582, -74.2250);
const _c = GeoPoint(-13.1582, -74.2236);

const _lRoute = RouteResult(
  points: [_a, _b, _c],
  distanceKm: 0.35,
  minutes: 2,
  steps: [
    RouteStep(
      maneuver: Maneuver.depart,
      text: 'Sal por Jirón Bellido',
      at: _a,
      meters: 200,
    ),
    RouteStep(
      maneuver: Maneuver.right,
      text: 'Gira a la derecha en Jirón Cusco',
      at: _b,
      meters: 150,
    ),
    RouteStep(
      maneuver: Maneuver.arrive,
      text: 'Llegaste al punto',
      at: _c,
      meters: 0,
    ),
  ],
);

void main() {
  group('in-app navigation (RF-C12)', () {
    final guide = RouteGuide(_lRoute);

    test('shows the next turn and how far it is', () {
      final next = guide.next(_a)!;
      expect(next.step.text, 'Gira a la derecha en Jirón Cusco');
      expect(next.meters, closeTo(200, 5));
      expect(guide.metersLeft(_a), closeTo(350, 8));
    });

    test('after the turn, the arrival is next', () {
      final halfway = _b.lerpTo(_c, 0.5);
      final next = guide.next(halfway)!;
      expect(next.step.maneuver, Maneuver.arrive);
      expect(next.meters, closeTo(75, 5));
    });

    test('knows when the driver leaves the route', () {
      expect(guide.metersOffRoute(_a), lessThan(1));
      final aside = _a.offsetKm(0.3, math.pi); // 300 m west
      expect(guide.metersOffRoute(aside), closeTo(300, 10));
    });

    test('the line behind the driver disappears as they ride', () {
      expect(guide.ahead(_a).length, 3);
      final halfway = _b.lerpTo(_c, 0.5);
      final ahead = guide.ahead(halfway);
      expect(ahead.length, 2);
      expect(ahead.first.distanceKmTo(halfway) * 1000, lessThan(1));
      expect(ahead.last, _c);
    });

    test('distances read like a navigator', () {
      expect(formatMeters(7), '10 m');
      expect(formatMeters(84), '80 m');
      expect(formatMeters(430), '450 m');
      expect(formatMeters(1430), '1.4 km');
    });

    test('OSRM maneuvers are phrased in Spanish', () {
      expect(
        osrmInstruction(Maneuver.right, 'Jirón Cusco'),
        'Gira a la derecha en Jirón Cusco',
      );
      expect(osrmInstruction(Maneuver.straight, ''), 'Sigue recto');
      expect(
        osrmInstruction(Maneuver.roundabout, 'Av. Cusco', exit: 2),
        'En la rotonda, toma la salida 2 por Av. Cusco',
      );
    });
  });

  group('the driver trip', () {
    late ProviderContainer container;
    late FakeDriverTripService service;

    DriverTripController trip() => container.read(driverTripProvider.notifier);
    DriverTripState state() => container.read(driverTripProvider);

    final request = IncomingRequest(
      id: 'r1',
      passengerName: 'Ana',
      passengerRating: 4.9,
      pickupName: 'Plaza Mayor',
      destinationName: 'Mercado',
      pickup: _b,
      destination: _c,
      route: const [_b, _c],
      distanceKm: 3.2,
      minutes: 12,
      offer: 7.7,
      payment: PaymentMethod.yape,
      kmToPickup: 0.2,
      minutesToPickup: 1,
    );

    void run(
      void Function(FakeAsync async) body, {
      FakeWalletService? wallet,
      DriverPositionFeed? feed,
      FakeDriverTripService? using,
    }) {
      fakeAsync((async) {
        service =
            using ??
            FakeDriverTripService(random: math.Random(1), wallet: wallet);
        container = ProviderContainer(
          overrides: [
            driverTripServiceProvider.overrideWithValue(service),
            driverPositionFeedProvider.overrideWithValue(
              feed ?? SimulatedDrive(timeScale: 100),
            ),
            routingServiceProvider.overrideWithValue(EstimatedRoutingService()),
          ],
        );
        trip().start(DriverTripStart(request: request, price: 8.2), _a);
        async.flushMicrotasks();
        body(async);
        container.dispose();
        async.flushTimers();
      });
    }

    test('"Llegué" only works within 100 m of the pickup (RN-31)', () {
      run((async) {
        expect(state().phase, DriverTripPhase.toPickup);
        expect(state().canArrive, isFalse);
        trip().arrived();
        async.flushMicrotasks();
        expect(state().phase, DriverTripPhase.toPickup);

        async.elapse(const Duration(seconds: 2));
        expect(state().canArrive, isTrue);
        trip().arrived();
        async.flushMicrotasks();
        expect(state().phase, DriverTripPhase.waiting);
        expect(state().messages.last.text, 'Ya llegué');
      });
    });

    test('the PIN starts the trip; 3 wrong tries lock it (RN-62)', () {
      run((async) {
        async.elapse(const Duration(seconds: 2));
        trip().arrived();
        async.flushMicrotasks();

        trip().enterPin('0000');
        async.flushMicrotasks();
        expect(state().pinTriesLeft, 2);
        trip().enterPin(service.debugPin);
        async.flushMicrotasks();
        expect(state().phase, DriverTripPhase.onTrip);
      });
      run((async) {
        async.elapse(const Duration(seconds: 2));
        trip().arrived();
        async.flushMicrotasks();
        for (var i = 0; i < 3; i++) {
          trip().enterPin('0000');
          async.flushMicrotasks();
        }
        expect(state().pinLocked, isTrue);
        trip().enterPin(service.debugPin);
        async.flushMicrotasks();
        expect(state().phase, DriverTripPhase.waiting);
      });
    });

    test('"No se presentó" after 3 minutes, only at the pickup (RN-35)', () {
      run((async) {
        async.elapse(const Duration(seconds: 2));
        trip().arrived();
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 17)); // 170 s at ×10
        expect(state().noShowReady, isFalse);
        expect(state().surcharge, 0);
        async.elapse(const Duration(seconds: 2));
        expect(state().noShowReady, isTrue);
        trip().noShow();
        async.flushMicrotasks();
        expect(state().phase, DriverTripPhase.noShow);
      });
    });

    test('60 m away from the pickup, "No se presentó" stays off', () {
      run((async) {
        async.elapse(const Duration(seconds: 1));
        expect(state().canArrive, isTrue);
        trip().arrived();
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 19)); // 190 s at ×10
        expect(state().atPickup, isFalse);
        expect(state().noShowReady, isFalse);
        trip().noShow();
        async.flushMicrotasks();
        expect(state().phase, DriverTripPhase.waiting);
      }, feed: _StopsShort());
    });

    test('finishing shows what to collect and the waived commission', () {
      run((async) {
        async.elapse(const Duration(seconds: 2));
        trip().arrived();
        async.flushMicrotasks();
        trip().enterPin(service.debugPin);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        expect(state().nearDestination, isTrue);
        trip().finish();
        async.flushMicrotasks();
        final c = state().closing!;
        expect(state().phase, DriverTripPhase.finished);
        expect(c.total, 8.2);
        expect(c.commission, 0);
        expect(c.commissionWaived, 1.07);
      });
    });

    test('after the launch month the commission leaves the balance', () {
      final wallet = FakeWalletService(
        start: const DriverAccount(balance: 10, launchEndsAt: null),
      );
      run((async) {
        async.elapse(const Duration(seconds: 2));
        trip().arrived();
        async.flushMicrotasks();
        trip().enterPin(service.debugPin);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        trip().finish();
        async.flushMicrotasks();
        final c = state().closing!;
        expect(c.commission, 1.07); // 3.2 km
        expect(c.commissionWaived, 0);
        expect(wallet.current.balance, closeTo(8.93, 1e-9));
        expect(wallet.current.movements.first.detail, 'Viaje a Mercado');
      }, wallet: wallet);
    });

    test('a double tap on "Terminar viaje" finishes and charges once', () {
      final wallet = FakeWalletService(
        start: const DriverAccount(balance: 10, launchEndsAt: null),
      );
      final counting = _Counting(wallet);
      run((async) {
        async.elapse(const Duration(seconds: 2));
        trip()
          ..arrived()
          ..arrived();
        async.flushMicrotasks();
        trip().enterPin(counting.debugPin);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        trip()
          ..finish()
          ..finish()
          ..finish();
        async.flushMicrotasks();
        expect(counting.arrivals, 1);
        expect(counting.finishes, 1);
        expect(state().phase, DriverTripPhase.finished);
        expect(wallet.current.balance, closeTo(8.93, 1e-9));
      }, using: counting);
    });

    test('what the server refuses reaches the driver in its words', () {
      final refusing = _Counting(null)..refuseArrival = true;
      run((async) {
        async.elapse(const Duration(seconds: 2));
        trip().arrived();
        async.flushMicrotasks();
        expect(state().phase, DriverTripPhase.toPickup);
        expect(state().notice, 'Todavía estás a 350 m del punto de recojo');
        trip().clearNotice();
        expect(state().notice, isNull);
        // Tried again once the server agrees.
        refusing.refuseArrival = false;
        trip().arrived();
        async.flushMicrotasks();
        expect(state().phase, DriverTripPhase.waiting);
      }, using: refusing);
    });
  });
}

/// Parks 60 m from the pickup: close enough for "Llegué" (100 m), too
/// far for "No se presentó" (30 m).
class _StopsShort implements DriverPositionFeed {
  @override
  Stream<GeoPoint> follow(List<GeoPoint> path) =>
      Stream.value(path.last.offsetKm(0.06, 0));
}

/// Counts what reaches the server, and can refuse "Llegué" like it does.
class _Counting extends FakeDriverTripService {
  _Counting(FakeWalletService? wallet)
    : super(random: math.Random(1), wallet: wallet);

  var arrivals = 0;
  var finishes = 0;
  var refuseArrival = false;

  @override
  Future<bool> markArrived(GeoPoint position) async {
    if (refuseArrival) {
      throw const DriverTripFailure(
        'Todavía estás a 350 m del punto de recojo',
      );
    }
    arrivals++;
    return super.markArrived(position);
  }

  @override
  Future<TripClosing> finishTrip(GeoPoint position) {
    finishes++;
    return super.finishTrip(position);
  }
}
