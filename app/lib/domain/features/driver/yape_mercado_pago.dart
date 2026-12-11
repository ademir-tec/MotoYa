import 'dart:math';

/// Mercado Pago's public key (`--dart-define=MP_PUBLIC_KEY=...`, in

/// secrets.json). It only turns a Yape approval code into a one-use token;

/// charging it takes the server's private access token.

const mercadoPagoPublicKey = String.fromEnvironment('MP_PUBLIC_KEY');

/// Yape's limit per payment starts at S/ 500.

const maxYapeTopUp = 500.00;

/// The Yape number: nine digits starting with 9 (Mercado Pago's test

/// phones start with 1).

bool isValidYapePhone(String raw) =>
    RegExp(r'^[91]\d{8}$').hasMatch(raw.replaceAll(RegExp(r'\D'), ''));

/// The six-digit approval code the Yape app shows.

bool isValidYapeCode(String raw) => RegExp(r'^\d{6}$').hasMatch(raw.trim());

/// Turns the Yape number and approval code into Mercado Pago's one-use

/// token. They go from the phone straight to Mercado Pago: MotoYa's server

/// never sees them.

abstract interface class YapeTokenizer {
  Future<String> token({required String phone, required String code});
}

/// A random UUID (version 4) for each attempt.

String newRequestId() {
  final r = Random.secure();

  final b = List<int>.generate(16, (_) => r.nextInt(256));

  b[6] = (b[6] & 0x0f) | 0x40;

  b[8] = (b[8] & 0x3f) | 0x80;

  final hex = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
