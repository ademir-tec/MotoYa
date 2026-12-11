import 'package:motoya/domain/push_registration.dart';

import 'core/push_setup.dart';

class FirebasePushRegistration implements PushRegistration {
  @override
  Future<void> register() => registerForPush();
}
