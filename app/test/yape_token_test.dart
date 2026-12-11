import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motoya/features/driver/wallet.dart';
import 'package:motoya/features/driver/yape_mercado_pago.dart';

void main() {
  test(
    'the Yape number and code go straight to Mercado Pago for a token',
    () async {
      late http.Request sent;
      final mp = MercadoPagoYapeTokenizer(
        MockClient((request) async {
          sent = request;
          return http.Response(
            jsonEncode({
              'id': 'ff8080814c11e237014c1ff593b57b4d',
              'status': 'active',
            }),
            201,
          );
        }),
        publicKey: 'TEST-public-key',
      );
      final token = await mp.token(phone: '987 654 321', code: '123456');
      expect(token, 'ff8080814c11e237014c1ff593b57b4d');
      expect(sent.url.host, 'api.mercadopago.com');
      expect(sent.url.path, '/platforms/pci/yape/v1/payment');
      expect(sent.url.queryParameters['public_key'], 'TEST-public-key');
      final body = jsonDecode(sent.body) as Map<String, dynamic>;
      expect(body['phoneNumber'], '987654321');
      expect(body['otp'], '123456');
      expect(body['requestId'], isNotEmpty);
    },
  );

  test('a wrong code or no connection is told in plain words', () async {
    final refused = MercadoPagoYapeTokenizer(
      MockClient((_) async => http.Response('{"message":"invalid otp"}', 400)),
      publicKey: 'k',
    );
    await expectLater(
      refused.token(phone: '987654321', code: '000000'),
      throwsA(
        isA<TopUpError>().having(
          (e) => e.message,
          'message',
          contains('código de aprobación'),
        ),
      ),
    );
    final offline = MercadoPagoYapeTokenizer(
      MockClient((_) => throw http.ClientException('offline')),
      publicKey: 'k',
    );
    await expectLater(
      offline.token(phone: '987654321', code: '123456'),
      throwsA(
        isA<TopUpError>().having(
          (e) => e.message,
          'message',
          contains('internet'),
        ),
      ),
    );
  });
}
