import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/driver/my_driver.dart';
import 'package:motoya/domain/features/driver/my_driver.dart';

/// The driver's own data, kept up to date; null while it loads.

class MyDriverController extends Notifier<MyDriver?> {
  @override
  MyDriver? build() {
    final service = ref.watch(myDriverServiceProvider);

    final subscription = service.watch().listen((me) => state = me);

    ref.onDispose(subscription.cancel);

    return service.current;
  }
}

extension DriverChangeAppearance on DriverChangeKind {
  IconData get icon => switch (this) {
    DriverChangeKind.motorbike => Icons.two_wheeler,

    DriverChangeKind.color => Icons.format_paint_outlined,

    DriverChangeKind.soat => Icons.description_outlined,

    DriverChangeKind.license => Icons.badge_outlined,

    DriverChangeKind.helmet => Icons.sports_motorsports_outlined,

    DriverChangeKind.paymentQr => Icons.qr_code_2,
  };
}
