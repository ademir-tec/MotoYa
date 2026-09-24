import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppMode { passenger, driver }

class OnboardingState {
  const OnboardingState({
    this.mode = AppMode.passenger,
    this.phone,
    this.phoneVerified = false,
    this.avatarId = 'llama',
    this.alias = '',
  });

  final AppMode mode;

  /// Nine-digit Peruvian mobile number, without the +51 prefix.
  final String? phone;
  final bool phoneVerified;
  final String avatarId;
  final String alias;

  OnboardingState copyWith({
    AppMode? mode,
    String? phone,
    bool? phoneVerified,
    String? avatarId,
    String? alias,
  }) {
    return OnboardingState(
      mode: mode ?? this.mode,
      phone: phone ?? this.phone,
      phoneVerified: phoneVerified ?? this.phoneVerified,
      avatarId: avatarId ?? this.avatarId,
      alias: alias ?? this.alias,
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
  void setAlias(String alias) => state = state.copyWith(alias: alias.trim());
  void reset() => state = const OnboardingState();
}

final onboardingProvider =
    NotifierProvider<OnboardingController, OnboardingState>(
      OnboardingController.new,
    );

/// Peruvian mobile numbers have 9 digits and start with 9.
bool isValidPeruMobile(String digits) => RegExp(r'^9\d{8}$').hasMatch(digits);

/// Alias rules from RN-75: 3 to 20 characters, no phone numbers and no links.
/// Offensive-word filtering happens on the server, where the list can change
/// without shipping a new app version.
String? validateAlias(String raw) {
  final alias = raw.trim();
  if (alias.length < 3) return 'Usa al menos 3 caracteres';
  if (alias.length > 20) return 'Usa como máximo 20 caracteres';
  if (!RegExp(r'^[\p{L}\p{N} _.-]+$', unicode: true).hasMatch(alias)) {
    return 'Usa solo letras, números, espacios, puntos o guiones';
  }
  if (RegExp(r'\d{6,}').hasMatch(alias.replaceAll(RegExp(r'[\s.-]'), ''))) {
    return 'No incluyas números de teléfono';
  }
  if (RegExp(
    r'(https?|www\.|\.com|\.pe)',
    caseSensitive: false,
  ).hasMatch(alias)) {
    return 'No incluyas enlaces';
  }
  return null;
}
