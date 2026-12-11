import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/core/local_store.dart';
import 'package:motoya/features/account/passenger_record.dart';
import 'package:motoya/features/account/trip_history.dart';
import 'package:motoya/features/passenger/passenger_home_controller.dart';

void main() {
  final now = DateTime(2026, 10, 10);
  Timestamp ts(DateTime d) => Timestamp.fromDate(d);

  final trip = {
    'createdAt': ts(DateTime(2026, 10, 9, 18)),
    'pickup': {'name': 'Avenida Mariscal Cáceres 869'},
    'destination': {'name': 'Jirón Bellido 541 · Cercado'},
    'driverName': 'Luis Alberto Gómez Quispe',
    'plate': '5520-4C',
    'price': 4.5,
    'payment': 'yape',
  };

  test('"Mis viajes" from the server, with the driver\'s first name only', () {
    final done = tripRecordFrom({
      ...trip,
      'status': 'finished',
      'total': 5.0,
      'passengerStars': 5,
    })!;
    expect(done.outcome, TripOutcome.completed);
    expect(done.driverName, 'Luis');
    expect(done.amount, 5.0);
    expect(done.payment, PaymentMethod.yape);
    expect(done.stars, 5);
    expect(done.destinationName, 'Jirón Bellido 541 · Cercado');

    TripOutcome? outcome(Map<String, dynamic> extra) =>
        tripRecordFrom({...trip, ...extra})?.outcome;
    expect(
      outcome({'status': 'cancelled', 'cancelledBy': 'no_show'}),
      TripOutcome.noShow,
    );
    expect(
      outcome({
        'status': 'cancelled',
        'cancelledBy': 'passenger',
        'arrivedAt': ts(now),
      }),
      TripOutcome.cancelledLate,
    );
    expect(
      outcome({'status': 'cancelled', 'cancelledBy': 'driver'}),
      TripOutcome.cancelled,
    );
    // A trip still going on is not in the history yet.
    expect(tripRecordFrom({...trip, 'status': 'in_progress'}), isNull);
    expect(
      tripRecordFrom({
        ...trip,
        'status': 'cancelled',
        'cancelledBy': 'no_show',
      })!.amount,
      0,
    );
  });

  test('the warnings still active and the account status (RN-35)', () {
    final standing = standingFrom(
      warnings: [
        {'kind': 'warning', 'expiresAt': ts(DateTime(2026, 12, 1))},
        {'kind': 'warning', 'expiresAt': ts(DateTime(2026, 11, 5))},
        // Erased already.
        {'kind': 'warning', 'expiresAt': ts(DateTime(2026, 9, 1))},
      ],
      suspended: false,
      now: now,
    );
    expect(standing.activeWarnings, 2);
    expect(standing.nextExpiry, DateTime(2026, 11, 5));
    expect(
      standingFrom(warnings: const [], suspended: true, now: now).suspended,
      isTrue,
    );
  });

  test('in the demo the history stays on the phone until signing out', () {
    final store = MemoryStore();
    final container = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    final record = TripRecord(
      at: DateTime(2026, 10, 9, 18),
      pickupName: 'Plaza Mayor',
      destinationName: 'Casa',
      driverName: 'Edwin',
      plate: '1395-8B',
      amount: 5,
      payment: PaymentMethod.cash,
      outcome: TripOutcome.completed,
    );
    container.read(tripHistoryProvider.notifier)
      ..add(record)
      ..rateLatest(4);

    // Another start of the app reads it back.
    final again = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
    addTearDown(again.dispose);
    final kept = again.read(tripHistoryProvider).single;
    expect(kept.destinationName, 'Casa');
    expect(kept.stars, 4);
    expect(kept.at, DateTime(2026, 10, 9, 18));

    again.read(tripHistoryProvider.notifier).clear();
    final after = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
    addTearDown(after.dispose);
    expect(after.read(tripHistoryProvider), isEmpty);
  });
}
