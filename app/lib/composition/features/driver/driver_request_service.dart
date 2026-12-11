import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/driver/driver_request_service.dart';
import 'package:motoya/data/features/driver/firebase_driver_request_service.dart';
import 'package:motoya/domain/features/driver/driver_request_service.dart';

final driverRequestServiceProvider = Provider<DriverRequestService>((ref) {
  final service = liveServer
      ? FirebaseDriverRequestService()
      : FakeDriverRequestService();
  ref.onDispose(service.goOffline);
  return service;
});
