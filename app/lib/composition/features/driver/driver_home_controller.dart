import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/presentation/features/driver/driver_home_controller.dart';

final driverHomeProvider =
    NotifierProvider<DriverHomeController, DriverHomeState>(
      DriverHomeController.new,
    );
