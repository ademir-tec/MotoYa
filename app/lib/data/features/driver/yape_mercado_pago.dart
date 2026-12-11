import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:motoya/domain/features/driver/wallet.dart';
import 'package:motoya/domain/features/driver/yape_mercado_pago.dart';

class MercadoPagoYapeTokenizer implements YapeTokenizer {
  MercadoPagoYapeTokenizer(
    this.client, {

    this.publicKey = mercadoPagoPublicKey,
  });

  final http.Client client;

  final String publicKey;

  @override
  Future<String> token({required String phone, required String code}) async {
    final uri = Uri.https(
      'api.mercadopago.com',

      '/platforms/pci/yape/v1/payment',

      {'public_key': publicKey},
    );

    final http.Response response;

    try {
      response = await client
          .post(
            uri,

            headers: {'Content-Type': 'application/json'},

            body: jsonEncode({
              'phoneNumber': phone.replaceAll(RegExp(r'\D'), ''),

              'otp': code.trim(),

              'requestId': newRequestId(),
            }),
          )
          .timeout(const Duration(seconds: 20));
    } on Object {
      throw const TopUpError(
        'No hay conexión con Mercado Pago. Revisa tu internet e inténtalo de '
        'nuevo',
      );
    }

    final body = jsonDecode(utf8.decode(response.bodyBytes));

    final id = body is Map ? body['id'] : null;

    if (response.statusCode >= 300 || id is! String || id.isEmpty) {
      throw const TopUpError(
        'Revisa tu número de Yape y el código de aprobación. El código dura '
        'poco: pide uno nuevo en Yape',
      );
    }

    return id;
  }
}
