import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/driver/registration/driver_application.dart';
import 'package:motoya/domain/features/driver/registration/driver_application.dart';

/// The draft while the driver fills the form.
class DriverApplicationController extends Notifier<DriverApplication> {
  @override
  DriverApplication build() => const DriverApplication();

  void update(DriverApplication Function(DriverApplication) change) =>
      state = change(state);

  void setPhoto(DocKind kind, Uint8List bytes) =>
      state = state.withPhoto(kind, bytes);
}

class RegistrationStatusController extends Notifier<RegistrationStatus?> {
  @override
  RegistrationStatus? build() {
    final service = ref.watch(driverRegistrationServiceProvider);
    final subscription = service.watch().listen((s) => state = s);
    ref.onDispose(subscription.cancel);
    return service.current;
  }
}
