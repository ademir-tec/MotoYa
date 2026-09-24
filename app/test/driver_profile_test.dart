import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/driver/driver_profile.dart';
import 'package:motoya/features/driver/driver_profile_screen.dart';
import 'package:motoya/features/passenger/passenger_home_controller.dart';
import 'package:motoya/features/ride/driver_summary.dart';

void main() {
  group('what is missing for the next rank (RN-54)', () {
    test('trips only', () {
      final next = nextRankFor(
        DriverRank.bronze,
        const DriverStats(trips: 85, rating: 4.7, cancelPercent: 8),
      )!;
      expect(next.next, DriverRank.silver);
      expect(next.missing, 'Te faltan 15 viajes para Plata');
      expect(next.progress, closeTo(0.85, 1e-9));
    });

    test('several requirements, like the example in the document', () {
      final next = nextRankFor(
        DriverRank.bronze,
        const DriverStats(trips: 60, rating: 4.5, cancelPercent: 12),
      )!;
      expect(
        next.missing,
        'Te faltan 40 viajes, subir tu calificación de 4.5 a 4.6 y bajar '
        'tus cancelaciones de 12% a 10% para Plata',
      );
    });

    test('rating only reads in singular', () {
      final next = nextRankFor(
        DriverRank.silver,
        const DriverStats(trips: 400, rating: 4.7, cancelPercent: 3),
      )!;
      expect(
        next.missing,
        'Te falta subir tu calificación de 4.7 a 4.8 para Oro',
      );
    });

    test('Oro is the top', () {
      expect(
        nextRankFor(
          DriverRank.gold,
          const DriverStats(trips: 500, rating: 4.9, cancelPercent: 1),
        ),
        isNull,
      );
    });
  });

  testWidgets('the driver profile fits a phone and adds up earnings', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(driverEarningsProvider.notifier)
      ..add(8.2, PaymentMethod.yape)
      ..add(5.0, PaymentMethod.cash);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const DriverProfileScreen(),
        ),
      ),
    );
    expect(find.text('Luis Gómez'), findsOneWidget);
    expect(find.text('Te faltan 15 viajes para Plata'), findsOneWidget);
    expect(find.text('S/ 13.20'), findsOneWidget);
    expect(find.text('2 viajes'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Modificar y enviar a revisión'),
      200,
    );
    await tester.scrollUntilVisible(
      find.text('Lleva casco para el pasajero'),
      200,
    );
    await tester.scrollUntilVisible(find.text('Cerrar sesión'), 200);
  });
}
