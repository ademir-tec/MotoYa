import 'dart:async';

/// Sends and checks SMS verification codes (RF-P01).
///
/// [FirebasePhoneAuthService] is used once Firebase has started; widget
/// tests and builds without Firebase keep [FakePhoneAuthService].
abstract interface class PhoneAuthService {
  /// Sends the code to +51 [phoneDigits]. Android may read the SMS by
  /// itself: then [onAutoVerified] runs and no code has to be typed.
  /// Throws [PhoneAuthFailure] with a message for the passenger.
  Future<void> sendCode(String phoneDigits, {void Function()? onAutoVerified});

  /// False when the code is wrong; throws [PhoneAuthFailure] for anything
  /// else (expired code, too many attempts, no connection).
  Future<bool> verifyCode(String phoneDigits, String code);

  Future<void> signOut();
}

class PhoneAuthFailure implements Exception {
  const PhoneAuthFailure(this.message);

  /// Ready to show on screen, in Spanish.
  final String message;

  @override
  String toString() => message;
}
