import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/domain/features/onboarding/onboarding_controller.dart';
import 'package:motoya/domain/features/onboarding/session_service.dart';

class OnboardingState {
  const OnboardingState({
    this.mode = AppMode.passenger,
    this.phone,
    this.phoneVerified = false,
    this.avatarId = 'llama',
    this.name = '',
    this.username = '',
  });

  final AppMode mode;

  /// Nine-digit Peruvian mobile number, without the +51 prefix.
  final String? phone;
  final bool phoneVerified;
  final String avatarId;

  /// What drivers see when they negotiate (RN-75).
  final String name;

  /// The passenger's unique alias, written without the "@". Only the
  /// passenger and support see it; it tells two accounts apart.
  final String username;

  OnboardingState copyWith({
    AppMode? mode,
    String? phone,
    bool? phoneVerified,
    String? avatarId,
    String? name,
    String? username,
  }) {
    return OnboardingState(
      mode: mode ?? this.mode,
      phone: phone ?? this.phone,
      phoneVerified: phoneVerified ?? this.phoneVerified,
      avatarId: avatarId ?? this.avatarId,
      name: name ?? this.name,
      username: username ?? this.username,
    );
  }
}

class OnboardingController extends Notifier<OnboardingState> {
  @override
  OnboardingState build() => const OnboardingState();

  void chooseMode(AppMode mode) => state = state.copyWith(mode: mode);
  void phoneVerified(String phone) =>
      state = state.copyWith(phone: phone, phoneVerified: true);
  void chooseAvatar(String id) => state = state.copyWith(avatarId: id);
  void setIdentity({required String name, required String username}) =>
      state = state.copyWith(name: name.trim(), username: username.trim());
  void reset() => state = const OnboardingState();

  /// Puts back the account this phone signed in with (see restoreSession).
  void restore(SavedSession session) => state = OnboardingState(
    phone: session.phoneDigits,
    phoneVerified: true,
    avatarId: session.avatarId ?? state.avatarId,
    name: session.name,
    username: session.username,
  );
}
