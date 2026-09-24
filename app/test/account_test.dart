import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/account/emergency_contacts.dart';
import 'package:motoya/features/account/trip_history.dart';
import 'package:motoya/features/onboarding/onboarding_controller.dart';
import 'package:motoya/features/passenger/huamanga_map.dart';
import 'package:motoya/features/account/account_service.dart';
import 'package:motoya/features/account/feedback_screen.dart';
import 'package:motoya/features/account/passenger_profile_screen.dart';
import 'package:motoya/features/passenger/passenger_home_controller.dart';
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

  group('passenger profile (Stitch screen 5)', () {
    setUp(() {
      GoogleFonts.config.allowRuntimeFetching = false;
      debugReplaceMapWithPlaceholder = true;
    });

    Future<ProviderContainer> openProfile(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2424);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      final container = ProviderContainer(
        overrides: [
          routingServiceProvider.overrideWithValue(EstimatedRoutingService()),
        ],
      );
      addTearDown(container.dispose);
      final router = GoRouter(
        initialLocation: '/pasajero',
        routes: [
          GoRoute(
            path: '/pasajero',
            builder: (_, _) => const PassengerHomeScreen(),
          ),
          GoRoute(
            path: '/pasajero/perfil',
            builder: (_, _) => const PassengerProfileScreen(),
          ),
          GoRoute(
            path: '/soporte',
            builder: (_, _) => const FeedbackScreen(kind: FeedbackKind.problem),
          ),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.tap(find.byTooltip('Mi perfil'));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('the avatar opens it with the passenger data', (tester) async {
      final container = await openProfile(tester);
      expect(find.text('MODO PASAJERO ACTIVO'), findsOneWidget);
      expect(find.text('Nuevo'), findsOneWidget);
      expect(find.text('Cambiar a modo conductor'), findsOneWidget);
      expect(container.read(onboardingProvider).alias, isEmpty);
      expect(find.text('Pasajero'), findsOneWidget);
    });

    testWidgets('changes the payment method and the female preference', (
      tester,
    ) async {
      final container = await openProfile(tester);
      await tester.scrollUntilVisible(find.text('Método preferido'), 200);
      await tester.ensureVisible(find.text('Método preferido'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Método preferido'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plin'));
      await tester.pumpAndSettle();
      expect(container.read(passengerHomeProvider).payment, PaymentMethod.plin);

      await tester.tap(find.text('Prefiero conductora'));
      await tester.pump();
      expect(container.read(passengerHomeProvider).preferFemale, isTrue);
    });

    testWidgets('"Contactar" opens the problem report (RF-P20)', (
      tester,
    ) async {
      await openProfile(tester);
      await tester.scrollUntilVisible(find.text('Contactar'), 200);
      await tester.ensureVisible(find.text('Contactar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contactar'));
      await tester.pumpAndSettle();
      expect(find.text('Reportar un problema'), findsOneWidget);
      expect(find.text('Objeto olvidado'), findsOneWidget);
    });
  });
}
