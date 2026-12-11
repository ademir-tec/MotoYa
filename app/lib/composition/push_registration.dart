import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/domain/push_registration.dart';
import 'package:motoya/data/push_registration.dart';

final pushRegistrationProvider = Provider<PushRegistration>(
  (ref) => FirebasePushRegistration(),
);
