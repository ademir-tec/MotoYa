import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/features/onboarding/onboarding_controller.dart';
import 'package:motoya/main.dart';
import 'package:motoya/features/places/routing_service.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('validateAlias (RN-75)', () {
    test(
      'accepts a normal alias',
      () => expect(validateAlias('Juan de Huamanga'), isNull),
    );
    test('rejects too short', () => expect(validateAlias('Jo'), isNotNull));
    test('rejects too long', () => expect(validateAlias('a' * 21), isNotNull));
    test(
      'rejects phone numbers',
      () => expect(validateAlias('Ana 965 479 649'), isNotNull),
    );
    test('rejects links', () => expect(validateAlias('ana.com'), isNotNull));
  });

  test('isValidPeruMobile', () {
    expect(isValidPeruMobile('965479649'), isTrue);
    expect(isValidPeruMobile('865479649'), isFalse);
    expect(isValidPeruMobile('96547964'), isFalse);
  });

  testWidgets('welcome screen leads to mode selection', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routingServiceProvider.overrideWithValue(EstimatedRoutingService()),
        ],
        child: const MotoYaApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tu moto, al precio que acuerdes'), findsOneWidget);
    await tester.tap(find.text('Empezar'));
    await tester.pumpAndSettle();

    expect(find.text('Quiero viajar'), findsOneWidget);
    expect(find.text('Continuar como pasajero'), findsOneWidget);
    await tester.tap(find.text('Quiero trabajar como conductor'));
    await tester.pumpAndSettle();
    expect(find.text('Continuar como conductor'), findsOneWidget);
  });
}
