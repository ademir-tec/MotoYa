import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/trip/trip_controller.dart';
import 'package:motoya/features/trip/trip_end_views.dart';

import 'trip_test.dart' show sampleTrip;

void main() {
  testWidgets('the review is picked from ready-made messages, never typed', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    (int, String)? sent;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: TripFinishedView(
            state: const TripState(
              phase: TripPhase.finished,
              trip: sampleTrip,
              total: 7.2,
            ),
            onReview: (stars, comment) => sent = (stars, comment),
            onSkip: () {},
          ),
        ),
      ),
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(FilterChip), findsNothing);

    // Five stars: praise to pick from.
    await tester.tap(find.byTooltip('5 estrellas'));
    await tester.pump();
    expect(find.text('¿Qué te gustó? (opcional)'), findsOneWidget);
    await tester.ensureVisible(find.text('Me dio casco'));
    await tester.tap(find.text('Me dio casco'));
    await tester.tap(find.text('Manejó con cuidado'));
    await tester.pump();

    // Two stars: what to improve; the praise is dropped.
    await tester.tap(find.byTooltip('2 estrellas'));
    await tester.pump();
    expect(find.text('Me dio casco'), findsNothing);
    await tester.ensureVisible(find.text('Llegó tarde'));
    await tester.tap(find.text('Llegó tarde'));
    await tester.pump();
    await tester.ensureVisible(find.text('Enviar reseña'));
    await tester.tap(find.text('Enviar reseña'));
    expect(sent, (2, 'Llegó tarde'));

    // Back to five: the picked messages go in the order shown.
    await tester.tap(find.byTooltip('5 estrellas'));
    await tester.pump();
    await tester.ensureVisible(find.text('Me dio casco'));
    await tester.tap(find.text('Me dio casco'));
    await tester.tap(find.text('Manejó con cuidado'));
    await tester.pump();
    await tester.ensureVisible(find.text('Enviar reseña'));
    await tester.tap(find.text('Enviar reseña'));
    expect(sent, (5, 'Manejó con cuidado. Me dio casco'));
  });
}
