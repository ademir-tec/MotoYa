import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/passenger/huamanga_map.dart';
import 'package:motoya/features/passenger/passenger_home_screen.dart';
import 'package:motoya/features/places/routing_service.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    debugReplaceMapWithPlaceholder = true;
  });

  testWidgets('bottom sheet is laid out below the map on a phone', (
    tester,
  ) async {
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
    await tester.pumpAndSettle();

    final screen = tester.getSize(find.byType(Scaffold));
    final pickup = find.text('Punto de recojo');
    final search = find.text('Buscar moto');
    expect(pickup, findsOneWidget);
    expect(search, findsOneWidget);
    expect(tester.getRect(search).bottom, lessThanOrEqualTo(screen.height));
    expect(tester.getRect(pickup).top, greaterThan(screen.height * 0.4));
  });
}
