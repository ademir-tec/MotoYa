import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/driver/yape_mercado_pago.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/driver/firebase_wallet_service.dart';
import 'package:motoya/data/features/driver/wallet.dart';
import 'package:motoya/domain/features/driver/wallet.dart';
import 'package:motoya/presentation/features/driver/wallet.dart';

final walletServiceProvider = Provider<WalletService>((ref) {
  if (liveServer) {
    final service = FirebaseWalletService(
      yape: ref.read(yapeTokenizerProvider),
    );

    ref.onDispose(service.dispose);

    return service;
  }

  final service = FakeWalletService();

  ref.onDispose(service.dispose);

  return service;
});

final driverAccountProvider =
    NotifierProvider<DriverAccountController, DriverAccount>(
      DriverAccountController.new,
    );
