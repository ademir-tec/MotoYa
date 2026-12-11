import 'package:motoya/domain/demo_controls.dart';

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:motoya/domain/features/onboarding/phone_auth_service.dart';

class FakePhoneAuthService implements PhoneAuthService, DemoPhoneAuth {
  static const testCode = '123456';

  @override
  Future<void> sendCode(
    String phoneDigits, {
    void Function()? onAutoVerified,
  }) => Future.delayed(const Duration(milliseconds: 600));

  @override
  Future<bool> verifyCode(String phoneDigits, String code) async {
    await Future.delayed(const Duration(milliseconds: 500));

    return code == testCode;
  }

  @override
  Future<void> signOut() async {}
}

class FirebasePhoneAuthService implements PhoneAuthService {
  FirebasePhoneAuthService(this._auth);

  final FirebaseAuth _auth;

  String? _verificationId;

  /// Lets "Reenviar código" skip the checks Google already did.

  int? _resendToken;

  static String _e164(String digits) => '+51$digits';

  @override
  Future<void> sendCode(String phoneDigits, {void Function()? onAutoVerified}) {
    final sent = Completer<void>();

    void fail(Object error) {
      if (!sent.isCompleted) sent.completeError(error);
    }

    _auth.verifyPhoneNumber(
      phoneNumber: _e164(phoneDigits),

      forceResendingToken: _resendToken,

      timeout: const Duration(seconds: 60),

      codeSent: (verificationId, resendToken) {
        _verificationId = verificationId;

        _resendToken = resendToken;

        if (!sent.isCompleted) sent.complete();
      },

      codeAutoRetrievalTimeout: (verificationId) =>
          _verificationId = verificationId,

      verificationCompleted: (credential) async {
        try {
          await _auth.signInWithCredential(credential);
        } on FirebaseAuthException catch (e) {
          fail(PhoneAuthFailure(_message(e)));

          return;
        }

        if (!sent.isCompleted) sent.complete();

        onAutoVerified?.call();
      },

      verificationFailed: (e) => fail(PhoneAuthFailure(_message(e))),
    );

    return sent.future;
  }

  @override
  Future<bool> verifyCode(String phoneDigits, String code) async {
    // Android may have signed in while the passenger was typing.

    if (_auth.currentUser?.phoneNumber == _e164(phoneDigits)) return true;

    final verificationId = _verificationId;

    if (verificationId == null) {
      throw const PhoneAuthFailure('Pide un código nuevo');
    }

    try {
      await _auth.signInWithCredential(
        PhoneAuthProvider.credential(
          verificationId: verificationId,

          smsCode: code,
        ),
      );

      return true;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'invalid-verification-code') return false;

      throw PhoneAuthFailure(_message(e));
    }
  }

  @override
  Future<void> signOut() {
    _verificationId = null;

    _resendToken = null;

    return _auth.signOut();
  }

  static String _message(FirebaseAuthException e) {
    debugPrint('Phone auth failed: ${e.code} ${e.message}');

    return switch (e.code) {
      'invalid-phone-number' => 'Ese número de celular no es válido',

      'too-many-requests' =>
        'Hiciste muchos intentos. Espera unos minutos e inténtalo de nuevo',

      'quota-exceeded' =>
        'No pudimos enviar el SMS ahora. Inténtalo en unos minutos',

      'session-expired' || 'code-expired' => 'El código venció. Pide uno nuevo',

      'network-request-failed' =>
        'No hay conexión. Revisa tus datos o tu Wi-Fi',

      // The SMS region or the phone provider is off in the console.
      'operation-not-allowed' =>
        'El ingreso con celular no está disponible ahora. Inténtalo más '
            'tarde',

      'user-disabled' =>
        'Esta cuenta está suspendida. Escribe a soporte si crees que es un '
            'error',

      _ => 'No pudimos verificar tu número. Inténtalo de nuevo',
    };
  }
}
