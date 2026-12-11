import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/driver/firebase_my_driver.dart';
import 'package:motoya/data/features/driver/my_driver.dart';
import 'package:motoya/domain/features/driver/my_driver.dart';
import 'package:motoya/presentation/features/driver/my_driver.dart';

final myDriverServiceProvider = Provider<MyDriverService>((ref) {
  if (liveServer) {
    final service = FirebaseMyDriverService();

    ref.onDispose(service.dispose);

    return service;
  }

  final service = FakeMyDriverService();

  ref.onDispose(service.dispose);

  return service;
});

final myDriverProvider = NotifierProvider<MyDriverController, MyDriver?>(
  MyDriverController.new,
);
