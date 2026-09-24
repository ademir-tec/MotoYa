import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Sends and checks SMS verification codes.
///
/// The app uses [FakePhoneAuthService] until Firebase is connected; then a
/// Firebase-backed implementation replaces it in [phoneAuthServiceProvider]
/// and no screen has to change.
abstract interface class PhoneAuthService {
  Future<void> sendCode(String phoneDigits);
  Future<bool> verifyCode(String phoneDigits, String code);
}

class FakePhoneAuthService implements PhoneAuthService {
  static const testCode = '123456';

  @override
  Future<void> sendCode(String phoneDigits) =>
      Future.delayed(const Duration(milliseconds: 600));

  @override
  Future<bool> verifyCode(String phoneDigits, String code) async {
    await Future.delayed(const Duration(milliseconds: 500));
    return code == testCode;
  }
}

final phoneAuthServiceProvider = Provider<PhoneAuthService>(
  (ref) => FakePhoneAuthService(),
);
