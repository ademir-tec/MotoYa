import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/onboarding/session_service.dart';
import 'package:motoya/domain/features/onboarding/session_service.dart';

final sessionLoaderProvider = Provider<SessionLoader>(
  (ref) => firebaseReady ? restoreSession : () async => null,
);
