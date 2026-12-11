import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/config/runtime.dart';
import 'package:motoya/composition/features/onboarding/onboarding_controller.dart';
import 'package:motoya/composition/features/onboarding/phone_auth_service.dart';
import 'package:motoya/composition/features/onboarding/session_service.dart';
import 'package:motoya/domain/features/onboarding/phone_auth_service.dart';
import 'package:motoya/domain/features/onboarding/session_service.dart';
import 'package:motoya/domain/features/onboarding/onboarding_controller.dart';
import 'package:motoya/presentation/core/theme/app_theme.dart';
import 'package:motoya/presentation/features/onboarding/phone_screen.dart';

class _VerifiedPhone implements PhoneAuthService {
  _VerifiedPhone({this.automatic = true});
  final bool automatic;
  int sends = 0;
  @override
  Future<void> sendCode(String phone, {VoidCallback? onAutoVerified}) async {
    sends++;
    if (automatic) onAutoVerified?.call();
  }

  @override
  Future<bool> verifyCode(String phone, String code) async => code == '123456';
  @override
  Future<void> signOut() async {}
}

const saved = SavedSession(
  phoneDigits: '900000001',
  name: 'Ana Quispe',
  username: 'ana_unsch',
  avatarId: 'condor',
);

Future<ProviderContainer> _openPhone(
  WidgetTester tester,
  SessionLoader load,
  _VerifiedPhone phone, {
  bool driver = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2424);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      phoneAuthServiceProvider.overrideWithValue(phone),
      sessionLoaderProvider.overrideWithValue(load),
    ],
  );
  addTearDown(container.dispose);
  if (driver) {
    container.read(onboardingProvider.notifier).chooseMode(AppMode.driver);
  }
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const PhoneScreen()),
      GoRoute(
        path: '/avatar',
        builder: (_, _) => const Scaffold(body: Text('NEW PROFILE')),
      ),
      GoRoute(
        path: '/pasajero',
        builder: (_, _) => const Scaffold(body: Text('SAVED HOME')),
      ),
      GoRoute(
        path: '/conductor/registro',
        builder: (_, _) => const Scaffold(body: Text('DRIVER REGISTRATION')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  await tester.enterText(find.byType(TextField).first, '900000001');
  await tester.tap(
    find.text(standaloneDemo ? 'Continuar en demo' : 'Enviar código por SMS'),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  testWidgets(
    'automatic verification restores an existing profile and skips registration',
    (tester) async {
      final phone = _VerifiedPhone();
      final container = await _openPhone(tester, () async => saved, phone);
      expect(find.text('SAVED HOME'), findsOneWidget);
      expect(find.text('NEW PROFILE'), findsNothing);
      final state = container.read(onboardingProvider);
      expect(state.name, 'Ana Quispe');
      expect(state.username, 'ana_unsch');
      expect(state.avatarId, 'condor');
      expect(phone.sends, 1);
    },
  );
  testWidgets('manual code verification also restores an existing profile', (
    tester,
  ) async {
    final phone = _VerifiedPhone(automatic: false);
    await _openPhone(tester, () async => saved, phone);
    final codeField = find.byKey(const ValueKey('sms-code-input'));
    for (var i = 0; i < 6; i++) {
      expect(find.byKey(ValueKey('sms-box-$i')), findsOneWidget);
    }
    final field = tester.widget<TextField>(codeField);
    expect(
      field.keyboardType,
      const TextInputType.numberWithOptions(signed: false, decimal: false),
    );
    tester.testTextInput.hide();
    await tester.tap(codeField);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(codeField, '123456');
    await tester.pumpAndSettle();
    expect(find.text('SAVED HOME'), findsOneWidget);
    expect(find.text('NEW PROFILE'), findsNothing);
  });
  testWidgets('an authoritatively missing profile still opens registration', (
    tester,
  ) async {
    await _openPhone(
      tester,
      () async => const SavedSession(phoneDigits: '900000001'),
      _VerifiedPhone(),
    );
    expect(find.text('NEW PROFILE'), findsOneWidget);
  });
  testWidgets(
    'an unavailable profile offers retry without registering or sending another SMS',
    (tester) async {
      var loads = 0;
      final phone = _VerifiedPhone();
      await _openPhone(
        tester,
        () async => ++loads == 1
            ? const SavedSession(phoneDigits: '900000001', profileLoaded: false)
            : saved,
        phone,
      );
      expect(find.text('NEW PROFILE'), findsNothing);
      expect(find.text('SAVED HOME'), findsNothing);
      expect(find.text('Reintentar cargar mi perfil'), findsOneWidget);
      await tester.tap(find.text('Reintentar cargar mi perfil'));
      await tester.pumpAndSettle();
      expect(find.text('SAVED HOME'), findsOneWidget);
      expect(phone.sends, 1);
      expect(loads, 2);
    },
  );
  testWidgets('a profile read exception also offers a retry', (tester) async {
    await _openPhone(
      tester,
      () async => throw StateError('offline'),
      _VerifiedPhone(),
    );
    expect(find.text('Reintentar cargar mi perfil'), findsOneWidget);
    expect(find.text('NEW PROFILE'), findsNothing);
  });
  testWidgets('restoring identity preserves the selected driver mode', (
    tester,
  ) async {
    final container = await _openPhone(
      tester,
      () async => saved,
      _VerifiedPhone(),
      driver: true,
    );
    expect(container.read(onboardingProvider).mode, AppMode.driver);
    expect(container.read(onboardingProvider).username, 'ana_unsch');
    expect(find.text('DRIVER REGISTRATION'), findsOneWidget);
  });
}
