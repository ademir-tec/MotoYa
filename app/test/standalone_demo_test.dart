import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/config/runtime.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/onboarding/phone_auth_service.dart';
import 'package:motoya/data/features/onboarding/username_service.dart';
import 'package:motoya/composition/features/onboarding/phone_auth_service.dart';
import 'package:motoya/composition/features/onboarding/username_service.dart';

void main() {
  test('standalone registration uses simulated identity and alias without Firebase', () async {
    if (!standaloneDemo) return;
    firebaseReady = true;
    liveServerEnabled = true;
    await startFirebase();
    expect(firebaseReady, isFalse);
    expect(liveServerEnabled, isFalse);
    expect(appDisplayName, 'MotoYa Demo');
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final phone = container.read(phoneAuthServiceProvider);
    final usernames = container.read(usernameServiceProvider);
    expect(phone, isA<FakePhoneAuthService>());
    expect(usernames, isA<FakeUsernameService>());
    await phone.sendCode('900000001');
    expect(await phone.verifyCode('900000001', '123456'), isTrue);
    expect(await usernames.isAvailable('exposicion_unsch'), isTrue);
    expect(
      await usernames.claim(
        'exposicion_unsch',
        name: 'Demo UNSCH',
        avatarId: 'eagle',
      ),
      isTrue,
    );
    expect(await usernames.isAvailable('exposicion_unsch'), isFalse);
  });
}
