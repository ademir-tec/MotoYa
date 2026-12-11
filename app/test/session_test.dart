import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/onboarding/onboarding_controller.dart';
import 'package:motoya/features/onboarding/session_service.dart';

void main() {
  group('startRouteFor', () {
    test('nobody signed in: the welcome', () {
      expect(startRouteFor(null), '/');
    });

    test('signed in with a saved profile: straight to ask for a ride', () {
      const session = SavedSession(
        phoneDigits: '965479649',
        name: 'Alvaro',
        username: 'alvaro_hga',
        avatarId: 'condor',
      );
      expect(startRouteFor(session), '/pasajero');
    });

    test('verified the phone but left before saving: the profile step', () {
      expect(
        startRouteFor(const SavedSession(phoneDigits: '965479649')),
        '/avatar',
      );
    });

    test('no signal to read the profile: still home, not sign in again', () {
      const session = SavedSession(
        phoneDigits: '965479649',
        profileLoaded: false,
      );
      expect(startRouteFor(session), '/pasajero');
    });
  });

  test('the saved session fills the profile, and signing out forgets it', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(onboardingProvider.notifier)
        .restore(
          const SavedSession(
            phoneDigits: '965479649',
            name: 'Alvaro',
            username: 'alvaro_hga',
            avatarId: 'condor',
          ),
        );
    final profile = container.read(onboardingProvider);
    expect(profile.phoneVerified, isTrue);
    expect(profile.name, 'Alvaro');
    expect(profile.username, 'alvaro_hga');
    expect(profile.avatarId, 'condor');

    // What "Cerrar sesión" does to the profile.
    container.invalidate(onboardingProvider);
    expect(container.read(onboardingProvider).username, isEmpty);
  });
}
