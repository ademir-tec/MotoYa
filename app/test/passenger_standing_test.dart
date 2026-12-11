import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/account/passenger_standing.dart';
import 'package:motoya/features/account/trip_history.dart';
import 'package:motoya/features/passenger/passenger_home_controller.dart';
import 'package:motoya/features/passenger/passenger_home_screen.dart';
import 'package:motoya/features/trip/trip_controller.dart';
import 'package:motoya/features/trip/trip_service.dart';

import 'trip_test.dart' show sampleTrip;

final _now = DateTime(2026, 9, 26);

TripRecord _trip(TripOutcome outcome, {required int daysAgo}) => TripRecord(
  at: _now.subtract(Duration(days: daysAgo)),
  pickupName: 'Plaza Mayor',
  destinationName: 'UNSCH',
  driverName: 'Luis',
  plate: '5520-4C',
  amount: 0,
  payment: PaymentMethod.cash,
  outcome: outcome,
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('warnings (RN-35 to RN-37)', () {
    test('no-shows and late cancellations are warnings; money never', () {
      final standing = PassengerStanding.fromTrips([
        _trip(TripOutcome.noShow, daysAgo: 10),
        _trip(TripOutcome.cancelledLate, daysAgo: 3),
        _trip(TripOutcome.cancelled, daysAgo: 1),
        _trip(TripOutcome.completed, daysAgo: 1),
      ], _now);
      expect(standing.activeWarnings, 2);
      expect(standing.suspended, isFalse);
      expect(warningMessage(standing), startsWith('Advertencia 2 de 2'));
      expect(warningMessage(standing), contains('No se te cobra nada'));
    });

    test('each warning is erased after 90 days', () {
      final standing = PassengerStanding.fromTrips([
        _trip(TripOutcome.noShow, daysAgo: 95),
        _trip(TripOutcome.noShow, daysAgo: 40),
      ], _now);
      expect(standing.activeWarnings, 1);
      expect(standing.nextExpiry, _now.add(const Duration(days: 50)));
      expect(warningSummary(standing), startsWith('Tienes 1 advertencia'));
    });

    test('three warnings spread over more than 90 days do not suspend', () {
      final standing = PassengerStanding.fromTrips([
        _trip(TripOutcome.noShow, daysAgo: 200),
        _trip(TripOutcome.noShow, daysAgo: 100),
        _trip(TripOutcome.noShow, daysAgo: 5),
      ], _now);
      expect(standing.suspended, isFalse);
      expect(standing.activeWarnings, 1);
    });

    test('three in 90 days suspend, and it lasts after they expire', () {
      final standing = PassengerStanding.fromTrips([
        _trip(TripOutcome.noShow, daysAgo: 300),
        _trip(TripOutcome.cancelledLate, daysAgo: 280),
        _trip(TripOutcome.noShow, daysAgo: 250),
      ], _now);
      expect(standing.activeWarnings, 0);
      expect(standing.suspended, isTrue);
      expect(warningMessage(standing), contains('suspendida'));
    });
  });

  test('cancelling after "Llegué" is recorded as a warning', () {
    fakeAsync((async) {
      final service = FakeTripService(timeScale: 30);
      final container = ProviderContainer(
        overrides: [tripServiceProvider.overrideWithValue(service)],
      );
      final trip = container.read(tripProvider.notifier)..start(sampleTrip);
      async.elapse(const Duration(seconds: 9));
      expect(container.read(tripProvider).phase, TripPhase.waiting);
      trip.cancel();
      async.flushMicrotasks();
      final record = container.read(tripHistoryProvider).single;
      expect(record.outcome, TripOutcome.cancelledLate);
      expect(record.amount, 0);
      expect(container.read(passengerStandingProvider).activeWarnings, 1);
      container.dispose();
      async.flushTimers();
    });
  });

  testWidgets('a suspended passenger cannot ask for rides', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [passengerStandingProvider.overrideWith(_Suspended.new)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const PassengerHomeScreen(),
        ),
      ),
    );
    expect(find.text('Tu cuenta está suspendida'), findsOneWidget);
    expect(find.text('Escribir a soporte'), findsOneWidget);
  });
}

/// The server says the account is suspended.
class _Suspended extends PassengerStandingController {
  @override
  PassengerStanding build() =>
      const PassengerStanding(activeWarnings: 3, suspended: true);
}
