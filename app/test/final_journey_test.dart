import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/main.dart';
import 'package:motoya/composition/features/places/location_service.dart';
import 'package:motoya/composition/features/places/routing_service.dart';
import 'package:motoya/composition/features/ride/offer_service.dart';
import 'package:motoya/composition/features/trip/trip_service.dart';
import 'package:motoya/data/features/places/routing_service.dart';
import 'package:motoya/data/features/ride/offer_service.dart';
import 'package:motoya/data/features/trip/trip_service.dart';
import 'package:motoya/domain/features/places/location_service.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/passenger/huamanga_map.dart';

class _NoGps implements LocationService {
  @override
  Future<LocationResult> current() async =>
      (point: null, problem: LocationProblem.denied);
  @override
  Future<bool> isGranted() async => false;
  @override
  Future<GeoPoint?> lastKnown() async => null;
  @override
  Future<void> openSettings(LocationProblem problem) async {}
}

// Full Flutter screen/navigation journey. External services are explicit
// doubles; backend contracts have their own SDK/emulator E2E suite.
void main() {
  for (final width in [360.0, 412.0]) {
    testWidgets('passenger journey at width $width: destination to review', (
      tester,
    ) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      debugReplaceMapWithPlaceholder = true;
      tester.view.physicalSize = Size(width * 2.625, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      addTearDown(() => debugReplaceMapWithPlaceholder = false);
      final service = FakeTripService(timeScale: 120);
      final container = ProviderContainer(
        overrides: [
          locationServiceProvider.overrideWithValue(_NoGps()),
          routingServiceProvider.overrideWithValue(EstimatedRoutingService()),
          offerServiceProvider.overrideWithValue(FakeOfferService(speed: 10)),
          tripServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(service.cancel);
      Future<void> advance([int frames = 10]) async {
        for (var i = 0; i < frames; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MotoYaApp(initialLocation: '/pasajero'),
        ),
      );
      await advance();
      await tester.tap(find.text('¿A dónde vas?').first);
      await advance();
      final destination = find.text('Puerta 1 de la UNSCH');
      await tester.scrollUntilVisible(
        destination,
        180,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(destination);
      await advance();
      final search = find.textContaining('Buscar moto por');
      expect(search, findsOneWidget);
      await tester.tap(search);
      await advance();
      final accept = find.text('Aceptar a Edwin');
      await tester.ensureVisible(accept);
      await tester.tap(accept);
      await advance();
      expect(find.text('PIN del viaje'), findsOneWidget);
      await advance(15);
      final board = find.text('Ya subí: Edwin ingresa el PIN');
      await tester.ensureVisible(board);
      await tester.tap(board);
      await advance(90);
      expect(find.text('¡Llegaste!'), findsOneWidget);
      final stars = find.byTooltip('5 estrellas');
      await tester.ensureVisible(stars);
      await tester.tap(stars);
      await advance();
      await tester.ensureVisible(find.text('Enviar reseña'));
      await tester.tap(find.text('Enviar reseña'));
      await advance();
      expect(find.textContaining('Buscar moto por'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await advance();
    });
  }
}
