import "package:motoya/config/runtime.dart" show standaloneDemo;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/onboarding/phone_auth_service.dart';
import 'package:motoya/features/onboarding/phone_screen.dart';

/// Refuses to send, like Firebase after too many attempts.
class _Blocked implements PhoneAuthService {
  @override
  Future<void> sendCode(String phoneDigits, {VoidCallback? onAutoVerified}) =>
      Future.error(
        const PhoneAuthFailure('Hiciste muchos intentos. Espera unos minutos'),
      );

  @override
  Future<bool> verifyCode(String phoneDigits, String code) async => false;

  @override
  Future<void> signOut() async {}
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('a failed SMS shows why and keeps the number editable', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [phoneAuthServiceProvider.overrideWithValue(_Blocked())],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const PhoneScreen()),
            ],
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, '965479649');
    await tester.tap(
      find.text(standaloneDemo ? 'Continuar en demo' : 'Enviar código por SMS'),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Hiciste muchos intentos. Espera unos minutos'),
      findsOneWidget,
    );
    expect(
      find.text(standaloneDemo ? 'Continuar en demo' : 'Enviar código por SMS'),
      findsOneWidget,
    );
    expect(find.text('Código de 6 dígitos enviado por SMS'), findsNothing);
  });
}
