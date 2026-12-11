import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/domain/features/driver/driver_profile.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';

/// What the driver collected today; the server keeps the real ledger.

class DriverEarningsController extends Notifier<List<Earning>> {
  @override
  List<Earning> build() => const [];

  void add(double amount, PaymentMethod payment) =>
      state = [...state, (amount: amount, payment: payment)];
}
