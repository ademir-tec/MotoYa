import 'dart:async';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/driver/driver_home_controller.dart';
import 'package:motoya/features/driver/driver_presence.dart';
import 'package:motoya/features/driver/driver_home_screen.dart';
import 'package:motoya/features/driver/driver_request_service.dart';
import 'package:motoya/features/driver/wallet.dart';
import 'package:motoya/features/passenger/huamanga_map.dart';
import 'package:motoya/features/places/location_service.dart';
import 'package:motoya/features/places/place.dart';

/// The phone's GPS, as the test decides.
class _FakeLocation implements LocationService {
  _FakeLocation({this.granted = true, this.problem});

  bool granted;
  final LocationProblem? problem;
  var asked = 0;

  @override
  Future<LocationResult> current() async {
    asked++;
    if (problem != null) return (point: null, problem: problem);
    granted = true;
    return (point: fakeDriverPosition, problem: null);
  }

  @override
  Future<bool> isGranted() async => granted;

  @override
  Future<GeoPoint?> lastKnown() async => null;

  @override
  Future<void> openSettings(LocationProblem problem) async {}
}

class _NoMoves implements LocationTracker {
  @override
  Stream<GeoPoint> track() => const Stream.empty();
}

class _ControlledTracking implements LocationTracker {
  final points = StreamController<GeoPoint>(sync: true);
  @override
  Stream<GeoPoint> track() => points.stream;
}

void main() {
  late ProviderContainer container;
  DriverHomeController driver() => container.read(driverHomeProvider.notifier);
  DriverHomeState state() => container.read(driverHomeProvider);

  final launch = DriverAccount(
    balance: 0,
    launchEndsAt: DateTime.now().add(const Duration(days: 23)),
  );

  void run(
    void Function(FakeAsync async) body, {
    DriverAccount? account,
    LocationService? location,
    LocationTracker? tracker,
  }) {
    fakeAsync((async) {
      container = ProviderContainer(
        overrides: [
          locationServiceProvider.overrideWithValue(
            location ?? _FakeLocation(),
          ),
          locationTrackerProvider.overrideWithValue(tracker ?? _NoMoves()),
          driverRequestServiceProvider.overrideWithValue(
            FakeDriverRequestService(speed: 100),
          ),
          walletServiceProvider.overrideWithValue(
            FakeWalletService(start: account ?? launch),
          ),
        ],
      );
      body(async);
      container.dispose();
      async.flushTimers();
    });
  }

  test('turning location off disconnects and removes nearby presence', () {
    final tracker = _ControlledTracking();
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 60));
      final oldRequest = state().requests.first;
      driver().openCounter(oldRequest);
      tracker.points.addError(
        const LocationUnavailable(LocationProblem.serviceOff),
      );
      async.flushMicrotasks();
      expect(state().online, isFalse);
      expect(state().locationProblem, LocationProblem.serviceOff);
      expect(state().requests, isEmpty);
      expect(state().counterFor, isNull);
      expect(container.read(onlineDriversProvider), isEmpty);
      driver().accept(oldRequest);
      async.elapse(const Duration(seconds: 2));
      expect(state().answered, isNull);
      expect(state().outcome, isNull);
    }, tracker: tracker);
    tracker.points.close();
  });

  test('accept checks location again before sending the answer', () {
    final location = _FakeLocation();
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 60));
      final request = state().requests.first;
      location.granted = false;
      driver().accept(request);
      async.flushMicrotasks();
      expect(state().online, isFalse);
      expect(state().answered, isNull);
      expect(state().requests, isEmpty);
    }, location: location);
  });

  test('several requests stay open at once (RF-C07)', () {
    run((async) {
      expect(state().online, isFalse);
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      expect(state().requests.map((r) => r.passengerName), ['Ana', 'Carlos']);
    });
  });

  test('a request nobody answers disappears after 45 s', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 30));
      final first = state().requests.single;
      async.elapse(const Duration(milliseconds: 450));
      // Greyed out a moment, so the list does not jump under a finger.
      expect(state().closed, contains(first.id));
      driver().accept(first);
      expect(state().answered, isNull);
      async.elapse(DriverHomeController.closedFor);
      expect(state().requests.map((r) => r.id), isNot(contains(first.id)));
    });
  });

  test('counter-offers go up to +S/ 3.00 in steps of S/ 0.50 (RN-06)', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 30));
      final r = state().requests.single;
      driver().openCounter(r);
      expect(state().counter, r.offer + 0.5);
      driver().changeCounter(-0.5);
      expect(state().counter, r.offer + 0.5);
      for (var i = 0; i < 10; i++) {
        driver().changeCounter(0.5);
      }
      expect(state().counter, closeTo(r.offer + 3.0, 1e-9));
    });
  });

  test('accepting one request wins the ride; the others wait meanwhile', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 60));
      final [ana, carlos] = state().requests;
      driver().accept(ana);
      expect(state().sentPrice, ana.offer);
      expect(state().waitingAnswer, isTrue);
      // One pending answer at a time (RN-06).
      driver().accept(carlos);
      expect(state().answered, ana);
      async.elapse(const Duration(milliseconds: 40));
      expect(state().outcome, AnswerOutcome.chosen);
      expect(state().requests, [carlos]);
    });
  });

  test('a big counter-offer loses and the list goes on', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 30));
      final ana = state().requests.single;
      driver().openCounter(ana);
      for (var i = 0; i < 5; i++) {
        driver().changeCounter(0.5);
      }
      driver().sendCounter();
      expect(state().sentPrice, closeTo(ana.offer + 3.0, 1e-9));
      async.elapse(const Duration(milliseconds: 40));
      expect(state().answered, isNull);
      expect(state().notice, 'Ana eligió a otro conductor.');
      expect(state().requests.map((r) => r.passengerName), ['Carlos']);
    });
  });

  test('"Dejar pasar" removes only that request', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 60));
      final [ana, carlos] = state().requests;
      driver().skip(ana);
      expect(state().requests, [carlos]);
    });
  });

  test('going offline while waiting for an answer is safe', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 30));
      driver().accept(state().requests.single);
      driver().setOnline(false);
      async.elapse(const Duration(milliseconds: 100));
      expect(state().online, isFalse);
      expect(state().requests, isEmpty);
      expect(state().answered, isNull);
    });
  });

  test('no commission in the launch month; S/ 0.333 per km after it', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      expect(state().inLaunch, isTrue);
      expect(state().commissionFor(state().requests.first), 0);
    });
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      expect(state().inLaunch, isFalse);
      expect(state().lowBalance, isTrue);
      expect(state().commissionFor(state().requests.first), 1.07); // 3.2 km
    }, account: const DriverAccount(balance: 3, launchEndsAt: null));
  });

  test('requests the balance cannot cover are not shown (RN-12)', () {
    run((async) {
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 30));
      // Ana's 3.2 km trip costs S/ 1.07; the balance is S/ 1.00.
      expect(state().requests, isEmpty);
      expect(state().missedForBalance, 1);
      expect(state().needsTopUp, isTrue);
    }, account: const DriverAccount(balance: 1.0, launchEndsAt: null));
  });

  test('a confirmed top-up clears the notice', () {
    run((async) {
      final wallet = container.read(walletServiceProvider) as FakeWalletService;
      driver().setOnline(true);
      async.elapse(const Duration(milliseconds: 100));
      expect(state().needsTopUp, isTrue);
      wallet.requestTopUp(
        amount: 20,
        method: TopUpMethod.yape,
        operationCode: '123456',
        voucher: Uint8List(1),
      );
      async.elapse(const Duration(seconds: 1));
      expect(state().account.pendingTopUps, hasLength(1));
      async.elapse(wallet.reviewDelay);
      expect(state().account.balance, 21.0);
      expect(state().needsTopUp, isFalse);
    }, account: const DriverAccount(balance: 1.0, launchEndsAt: null));
  });

  test('going online asks for the location first (RF-C06)', () {
    final location = _FakeLocation(problem: LocationProblem.deniedForever);
    run((async) {
      driver().setOnline(true);
      async.flushMicrotasks();
      expect(location.asked, 1);
      expect(state().online, isFalse);
      expect(state().locationProblem, LocationProblem.deniedForever);
    }, location: location);
  });

  test('online drivers show on the passengers\' map; offline, they do not', () {
    run((async) {
      expect(container.read(onlineDriversProvider), isEmpty);
      driver().setOnline(true);
      async.flushMicrotasks();
      expect(state().position, fakeDriverPosition);
      expect(container.read(onlineDriversProvider).map((d) => d.at), [
        fakeDriverPosition,
      ]);
      driver().setOnline(false);
      async.flushMicrotasks();
      expect(container.read(onlineDriversProvider), isEmpty);
    });
  });

  testWidgets('the driver connects and sees the request card', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    debugReplaceMapWithPlaceholder = true;
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          locationServiceProvider.overrideWithValue(
            _FakeLocation(granted: false),
          ),
          locationTrackerProvider.overrideWithValue(_NoMoves()),
          driverRequestServiceProvider.overrideWithValue(
            FakeDriverRequestService(speed: 100),
          ),
          walletServiceProvider.overrideWithValue(
            FakeWalletService(start: launch),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const DriverHomeScreen(),
        ),
      ),
    );
    expect(find.textContaining('Mes de lanzamiento'), findsOneWidget);
    await tester.tap(find.byTooltip('Conectarme'));
    await tester.pumpAndSettle();
    // RF-C24: what the location is for, before Android asks.
    expect(find.text('Tu ubicación mientras estás en línea'), findsOneWidget);
    await tester.tap(find.text('Continuar'));
    await tester.pump();
    await tester.pump();
    expect(find.byTooltip('En línea'), findsOneWidget);
    expect(find.text('Esperando solicitudes'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    // Several requests at once, each with its price and commission.
    expect(find.text('2 solicitudes cerca'), findsOneWidget);
    expect(find.text('Aceptar S/ 7.70'), findsOneWidget);
    expect(find.text('Aceptar S/ 5.00'), findsOneWidget);
    expect(find.text('Comisión S/ 0.00 (lanzamiento)'), findsNWidgets(2));

    await tester.tap(find.text('Aceptar S/ 7.70'));
    await tester.pump();
    expect(find.textContaining('Esperando que Ana elija'), findsOneWidget);
    // Carlos waits until Ana decides.
    final carlos = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Aceptar S/ 5.00'),
    );
    expect(carlos.onPressed, isNull);

    // Leaving the screen stops the simulated service.
    await tester.pumpWidget(const SizedBox());
  });
}
