import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/onboarding/phone_auth_service.dart';
import 'package:motoya/domain/features/onboarding/phone_auth_service.dart';

final phoneAuthServiceProvider = Provider<PhoneAuthService>(
  (ref) => firebaseReady
      ? FirebasePhoneAuthService(FirebaseAuth.instance)
      : FakePhoneAuthService(),
);
