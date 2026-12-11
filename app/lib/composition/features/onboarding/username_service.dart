import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/onboarding/username_service.dart';
import 'package:motoya/domain/features/onboarding/username_service.dart';

final usernameServiceProvider = Provider<UsernameService>(
  (ref) => firebaseReady
      ? FirebaseUsernameService(appFunctions)
      : FakeUsernameService(),
);
