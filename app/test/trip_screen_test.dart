import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/passenger/huamanga_map.dart';
import 'package:motoya/features/trip/trip_controller.dart';
import 'package:motoya/features/trip/trip_screen.dart';
import 'package:motoya/features/trip/trip_service.dart';

import 'trip_test.dart' show sampleTrip;

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    debugReplaceMapWithPlaceholder = true;
  });

  testWidgets('live trip: PIN, boarding, SOS and review on a phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        tripServiceProvider.overrideWith((ref) {
          final service = FakeTripService(timeScale: 30);
          ref.onDispose(service.cancel);
          return service;
        }),
      ],
    );
    addTearDown(container.dispose);
    container.read(tripProvider.notifier).start(sampleTrip);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light(), home: const TripScreen()),
      ),
    );
    expect(find.text('Edwin llega en 4 min'), findsOneWidget);
    expect(find.text('4821'), findsOneWidget);
    expect(find.text('Cancelar viaje'), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    expect(find.text('Edwin llegó'), findsOneWidget);
    await tester.tap(find.text('Ya subí: Edwin ingresa el PIN'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('En viaje'), findsOneWidget);
    expect(find.text('4821'), findsNothing);

    final service = container.read(tripServiceProvider) as FakeTripService;
    service.debugSimulateStop();
    await tester.pump();
    expect(find.text('¿Todo bien?'), findsOneWidget);
    await tester.tap(find.text('Necesito ayuda'));
    await tester.pump();
    expect(find.text('¿Todo bien?'), findsNothing);
    expect(find.text('Emergencia'), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pump();

    await tester.tap(find.text('SOS'));
    await tester.pump();
    expect(find.text('Emergencia'), findsOneWidget);
    expect(find.text('105'), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pump();
    expect(find.text('Emergencia'), findsNothing);

    await tester.pump(const Duration(seconds: 21));
    expect(find.text('¡Llegaste!'), findsOneWidget);
    expect(find.text('UNSCH'), findsOneWidget);
    expect(find.text('S/ 7.20'), findsNWidgets(2));
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('5 estrellas'));
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });

  testWidgets('cancelling with the driver waiting warns, never charges', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        tripServiceProvider.overrideWith((ref) {
          final service = FakeTripService(timeScale: 30);
          ref.onDispose(service.cancel);
          return service;
        }),
      ],
    );
    addTearDown(container.dispose);
    container.read(tripProvider.notifier).start(sampleTrip);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light(), home: const TripScreen()),
      ),
    );
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('Edwin llegó'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Cancelar viaje'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Cancelar viaje'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('recibes una advertencia'), findsOneWidget);
    expect(find.textContaining('S/ 3.00'), findsNothing);
    expect(find.text('Cancelar y recibir advertencia'), findsOneWidget);

    // Stop the simulated trip so no timer outlives the test.
    await tester.pumpWidget(const SizedBox());
    container.read(tripServiceProvider).cancel();
  });
}
