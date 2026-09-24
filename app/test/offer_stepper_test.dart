import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/fare/offer_stepper.dart';

void main() {
  testWidgets('the passenger can type a price within the bounds', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    double? typed;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: OfferStepper(
            offer: 10,
            recommended: 10,
            isNight: false,
            onChange: (_) {},
            onSet: (v) => typed = v,
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    expect(find.text('¿Cuánto ofreces?'), findsOneWidget);
    expect(find.text('Entre S/ 7.00 y S/ 20.00'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '5');
    await tester.tap(find.text('Listo'));
    await tester.pump();
    expect(find.text('Elige entre S/ 7.00 y S/ 20.00'), findsOneWidget);
    expect(typed, isNull);

    await tester.enterText(find.byType(TextField), '8,30');
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(typed, 8.3);
    expect(find.text('¿Cuánto ofreces?'), findsNothing);
  });
}
