import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/account/emergency_contacts.dart';
import 'package:motoya/features/account/trip_history.dart';
import 'package:motoya/features/onboarding/onboarding_controller.dart';
import 'package:motoya/features/passenger/huamanga_map.dart';
import 'package:motoya/features/passenger/passenger_home_screen.dart';
import 'package:motoya/features/places/routing_service.dart';
import 'package:motoya/features/trip/trip_controller.dart';
import 'package:motoya/features/trip/trip_service.dart';

import 'trip_test.dart' show sampleTrip;

void main() {
  group('emergency contacts (RF-P19)', () {
    late ProviderContainer container;
    setUp(() => container = ProviderContainer());
    tearDown(() => container.dispose());

    EmergencyContactsController contacts() =>
        container.read(emergencyContactsProvider.notifier);

    test('adds up to three valid contacts', () {
      expect(contacts().add('Mamá', '966 111 222'), isNull);
      expect(contacts().add('Papá', '966111223'), isNull);
      expect(contacts().add('Tía', '966111224'), isNull);
      expect(contacts().add('Primo', '966111225'), contains('hasta 3'));
      expect(
        container.read(emergencyContactsProvider).first.phone,
        '966111222',
      );
    });

    test('rejects bad numbers, duplicates and the own number', () {
      container.read(onboardingProvider.notifier).phoneVerified('987654321');
      expect(contacts().add('Mamá', '12345'), contains('9 dígitos'));
      expect(contacts().add('Yo', '987654321'), contains('no el tuyo'));
      expect(contacts().add('Mamá', '966111222'), isNull);
      expect(contacts().add('Otra', '966111222'), contains('ya está'));
      expect(contacts().add('A', '966111229'), contains('nombre'));
    });
  });

  test('a finished trip lands in "Mis viajes" with its rating', () {
    fakeAsync((async) {
      final service = FakeTripService(timeScale: 30);
      final container = ProviderContainer(
        overrides: [tripServiceProvider.overrideWithValue(service)],
      );
      final trip = container.read(tripProvider.notifier)..start(sampleTrip);
      async.elapse(const Duration(seconds: 9));
      trip.boarded();
      async.elapse(const Duration(seconds: 23));

      final history = container.read(tripHistoryProvider);
      expect(history, hasLength(1));
      expect(history.single.outcome, TripOutcome.completed);
      expect(history.single.amount, 7.2);

      trip.submitReview(stars: 5, comment: '');
      expect(container.read(tripHistoryProvider).single.stars, 5);
      container.dispose();
      service.cancel();
      async.flushTimers();
    });
  });

  test('a cancelled trip is recorded with its penalty', () {
    fakeAsync((async) {
      final service = FakeTripService(timeScale: 30);
      final container = ProviderContainer(
        overrides: [tripServiceProvider.overrideWithValue(service)],
      );
      final trip = container.read(tripProvider.notifier)..start(sampleTrip);
      async.elapse(const Duration(seconds: 9));
      trip.cancel();
      final record = container.read(tripHistoryProvider).single;
      expect(record.outcome, TripOutcome.cancelled);
      expect(record.amount, 3.0);
      container.dispose();
      async.flushTimers();
    });
  });

  testWidgets('the avatar opens the menu', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    debugReplaceMapWithPlaceholder = true;
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routingServiceProvider.overrideWithValue(EstimatedRoutingService()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const PassengerHomeScreen(),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Menú'));
    await tester.pumpAndSettle();

    expect(find.text('Mis viajes'), findsOneWidget);
    expect(find.text('Contactos de emergencia'), findsOneWidget);
    expect(find.text('Agrega hasta 3 para el SOS'), findsOneWidget);
    expect(find.text('Eliminar mi cuenta'), findsOneWidget);
  });
}
