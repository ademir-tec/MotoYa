import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/driver/yape_mercado_pago.dart';
import 'package:motoya/domain/features/driver/yape_mercado_pago.dart';

/// Top-ups by Yape through Mercado Pago, without leaving the app and

/// credited at once (the owner, 30 Sep 2026). On with the public key; the

/// demo simulates it. Without it, a live build keeps the manual top-up

/// that support confirms.

final yapeByMercadoPagoProvider = Provider<bool>(
  (ref) => !liveServer || mercadoPagoPublicKey.isNotEmpty,
);

final yapeTokenizerProvider = Provider<YapeTokenizer>((ref) {
  final client = http.Client();

  ref.onDispose(client.close);

  return MercadoPagoYapeTokenizer(client);
});
