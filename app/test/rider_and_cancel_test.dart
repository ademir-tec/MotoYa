import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/passenger/huamanga_map.dart';
import 'package:motoya/features/passenger/passenger_home_controller.dart';
import 'package:motoya/features/passenger/passenger_home_screen.dart';
import 'package:motoya/features/places/routing_service.dart';
import 'package:motoya/features/ride/offer_service.dart';
import 'package:motoya/features/ride/ride_search_controller.dart';
import 'package:motoya/features/ride/ride_search_screen.dart';
import 'package:motoya/features/trip/trip_links.dart';
import 'package:motoya/features/trip/trip_service.dart';

import 'trip_test.dart' show sampleTrip;

/// Records the reason the passenger gave when cancelling.
class _RecordingOffers extends FakeOfferService {
  _RecordingOffers() : super(speed: 50);

  String? reason;

  @override
  void cancel({String? reason}) {
    if (reason != null) this.reason = reason;
    super.cancel(reason: reason);
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    debugReplaceMapWithPlaceholder = true;
  });

  group('ride for someone else (RN-65)', () {
    test('needs a name and a mobile that is not the passenger\'s', () {
      expect(validateRider('Ana', '987654321'), isNull);
      expect(validateRider('A', '987654321'), contains('nombre'));
      expect(validateRider('Ana', '12345'), contains('9 dígitos'));
      expect(
        validateRider('Ana', '987654321', ownPhone: '987654321'),
        contains('tu número'),
      );
    });

    test('the PIN goes straight to the rider\'s WhatsApp', () {
      final trip = TripStart(
        draft: RideDraft(
          pickupName: sampleTrip.draft.pickupName,
          destinationName: sampleTrip.draft.destinationName,
          pickup: sampleTrip.draft.pickup,
          destination: sampleTrip.draft.destination,
          route: sampleTrip.draft.route,
          distanceKm: 3,
          minutes: 10,
          recommended: 7.2,
          offer: 7.2,
          payment: PaymentMethod.cash,
          rider: const OtherRider(name: 'Ana Quispe', phone: '987654321'),
        ),
        offer: sampleTrip.offer,
        pin: '4821',
      );
      final message = riderShareMessage(trip);
      expect(message, startsWith('Hola Ana,'));
      expect(message, contains('PIN: 4821'));
      expect(message, contains('Placa 1395-8B'));

      final uri = whatsAppUri(message, phone: '987654321');
      expect(uri.toString(), startsWith('https://wa.me/51987654321?text='));
      expect(whatsAppUri('hola').path, '/');
    });

    testWidgets('the home collects who rides', (tester) async {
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
      await tester.scrollUntilVisible(
        find.text('¿Es para otra persona?'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('¿Es para otra persona?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('¿Es para otra persona?'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Ana');
      await tester.enterText(
        find.widgetWithText(TextField, 'Celular'),
        '987654321',
      );
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();

      expect(find.text('Viaja Ana'), findsOneWidget);
      await tester.tap(find.byTooltip('Es para mí'));
      await tester.pump();
      expect(find.text('¿Es para otra persona?'), findsOneWidget);
    });
  });

  testWidgets('cancelling a search asks why (RF-P12)', (tester) async {
    // The search spinner never stops, so pumpAndSettle would time out.
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    final offers = _RecordingOffers();
    final container = ProviderContainer(
      overrides: [offerServiceProvider.overrideWithValue(offers)],
    );
    addTearDown(container.dispose);
    container.read(rideSearchProvider.notifier).start(sampleTrip.draft);

    final router = GoRouter(
      initialLocation: '/pasajero/buscando',
      routes: [
        GoRoute(path: '/pasajero', builder: (_, _) => const Text('inicio')),
        GoRoute(
          path: '/pasajero/buscando',
          builder: (_, _) => const RideSearchScreen(),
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

    await tester.tap(find.byTooltip('Cancelar búsqueda'));
    await settle();
    expect(find.text('¿Por qué cancelas la búsqueda?'), findsOneWidget);
    final confirm = find.widgetWithText(FilledButton, 'Cancelar búsqueda');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

    await tester.tap(find.text('Seguir buscando'));
    await settle();
    expect(container.read(rideSearchProvider).status, SearchStatus.searching);

    await tester.tap(find.byTooltip('Cancelar búsqueda'));
    await settle();
    await tester.tap(find.text('Los precios son muy altos'));
    await tester.pump();
    await tester.tap(confirm);
    await settle();

    expect(offers.reason, 'Los precios son muy altos');
    expect(container.read(rideSearchProvider).status, SearchStatus.idle);
    expect(find.text('inicio'), findsOneWidget);
  });
}
