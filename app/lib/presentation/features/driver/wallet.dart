import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/driver/wallet.dart';
import 'package:motoya/domain/features/driver/wallet.dart';

/// The driver's balance, kept up to date from the server.

class DriverAccountController extends Notifier<DriverAccount> {
  @override
  DriverAccount build() {
    final service = ref.watch(walletServiceProvider);

    final subscription = service.watch().listen((a) => state = a);

    ref.onDispose(subscription.cancel);

    return service.current;
  }
}
