import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/driver/registration/driver_application.dart';
import 'package:motoya/data/features/driver/registration/firebase_driver_registration_service.dart';
import 'package:motoya/domain/features/driver/registration/driver_application.dart';
import 'package:motoya/presentation/features/driver/registration/driver_application.dart';

final driverApplicationProvider =
    NotifierProvider<DriverApplicationController, DriverApplication>(
      DriverApplicationController.new,
    );

final driverRegistrationServiceProvider = Provider<DriverRegistrationService>((
  ref,
) {
  if (liveServer) {
    final service = FirebaseDriverRegistrationService();
    ref.onDispose(service.dispose);
    return service;
  }
  final service = FakeDriverRegistrationService();
  ref.onDispose(service.dispose);
  return service;
});

final registrationStatusProvider =
    NotifierProvider<RegistrationStatusController, RegistrationStatus?>(
      RegistrationStatusController.new,
    );
