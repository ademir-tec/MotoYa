import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/domain/features/driver/driver_profile.dart';
import 'package:motoya/presentation/features/driver/driver_profile.dart';

final driverEarningsProvider =
    NotifierProvider<DriverEarningsController, List<Earning>>(
      DriverEarningsController.new,
    );
