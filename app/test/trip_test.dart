import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/core/trip_notices.dart';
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

/// Keeps the notices the phone would show.
class _RecordingNotices implements TripNotices {
  final shown = <(String, String, String)>[];

  /// The fixed notice of the trip in progress; null when there is none.
  (String, String)? live;

  @override
  Future<void> show({
    required String tag,
    required String title,
    required String body,
  }) async => shown.add((tag, title, body));

  @override
  Future<void> ongoing({required String title, required String body}) async =>
      live = (title, body);

  @override
  Future<void> ended() async => live = null;

  @override
  Future<void> askPermission() async {}
}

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

  test('the phone is told when the motorbike arrives and when the trip '
      'ends', () {
    fakeAsync((async) {
      final notices = _RecordingNotices();
      final service = FakeTripService(timeScale: 30);
      final c = ProviderContainer(
        overrides: [
          tripServiceProvider.overrideWithValue(service),
          tripNoticesProvider.overrideWithValue(notices),
        ],
      );
      (String, String, String) only(String tag) =>
          notices.shown.singleWhere((n) => n.$1 == tag);

      c.read(tripProvider.notifier).start(sampleTrip);
      // The fixed notice keeps the phone following the trip.
      expect(notices.live?.$1, 'Edwin viene por ti');
      expect(
        notices.live?.$2,
        'Llega en 4 min · Yamaha FZ 2.0 · Placa 1395-8B',
      );
      async.elapse(const Duration(seconds: 1));
      // What the driver writes reaches the phone too.
      expect(only('trip-local-chat'), (
        'trip-local-chat',
        'Edwin',
        'En camino',
      ));

      async.elapse(const Duration(seconds: 8));
      // The server uses the same tags, so the phone shows each only once.
      final (_, title, body) = only('trip-local-arrived');
      expect(title, 'Edwin llegó');
      expect(body, contains('Plaza Mayor · Placa 1395-8B'));
      expect(body, contains('en 3 minutos puede irse'));
      expect(notices.live?.$1, 'Edwin te espera');
      // "Ya llegué" is automatic: the arrival notice already says it.
      expect(notices.shown.map((n) => n.$3), isNot(contains('Ya llegué')));

      c.read(tripProvider.notifier).boarded();
      async.elapse(const Duration(seconds: 2));
      expect(notices.live?.$1, 'En viaje a UNSCH');
      async.elapse(const Duration(seconds: 21));
      expect(c.read(tripProvider).phase, TripPhase.finished);
      expect(only('trip-local-finished').$2, '¡Llegaste!');
      expect(
        only('trip-local-finished').$3,
        startsWith('Paga S/ 7.20 por Yape a Edwin'),
      );
      // The trip is over: the fixed notice goes away.
      expect(notices.live, isNull);
      c.dispose();
      service.cancel();
      async.flushTimers();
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

  test('a passenger waiting at home hears that the driver left', () {
    fakeAsync((async) {
      final notices = _RecordingNotices();
      final service = FakeTripService(timeScale: 30);
      final c = ProviderContainer(
        overrides: [
          tripServiceProvider.overrideWithValue(service),
          tripNoticesProvider.overrideWithValue(notices),
        ],
      );
      c.read(tripProvider.notifier).start(sampleTrip);
      async.elapse(const Duration(seconds: 30));
      expect(c.read(tripProvider).phase, TripPhase.noShow);
      final left = notices.shown.singleWhere(
        (n) => n.$1 == 'trip-local-noshow',
      );
      expect(left.$2, 'Edwin canceló el viaje');
      expect(left.$3, contains('Te esperó 3 minutos y no saliste'));
      expect(notices.live, isNull);
      c.dispose();
      service.cancel();
      async.flushTimers();
    });
  });

  test('cancelling never costs money, even after "Llegué" (RN-34)', () {
    run((async) {
      controller().cancel();
      async.flushMicrotasks();
      expect(state().phase, TripPhase.none);

      controller().start(sampleTrip);
      async.elapse(const Duration(seconds: 9));
      expect(state().phase, TripPhase.waiting);
      // A double tap cancels once.
      controller()
        ..cancel()
        ..cancel();
      async.flushMicrotasks();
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
    // Only the driver's first name (the owner, 30 Sep 2026).
    expect(message, contains('Conductor: Edwin\n'));
    expect(message, isNot(contains('Huamaní')));
    expect(message, contains('Placa 1395-8B'));
    expect(message, contains('De Plaza Mayor a UNSCH'));
    expect(message, contains('3:05 p. m.'));
    expect(message, isNot(contains('4821')));
    // The route opens on Google Maps from any phone.
    expect(message, contains('https://www.google.com/maps/dir/?api=1'));
    expect(formatClock(DateTime(2026, 1, 1, 0, 30)), '12:30 a. m.');
  });
}
