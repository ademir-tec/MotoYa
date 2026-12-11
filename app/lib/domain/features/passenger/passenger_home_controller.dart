import 'package:motoya/domain/features/onboarding/onboarding_controller.dart';

enum PaymentMethod { cash, yape, plin }

extension PaymentMethodLabel on PaymentMethod {
  String get label => switch (this) {
    PaymentMethod.cash => 'Efectivo',

    PaymentMethod.yape => 'Yape',

    PaymentMethod.plin => 'Plin',
  };
}

/// Someone else who rides when the passenger asks for them (RN-65).

class OtherRider {
  const OtherRider({required this.name, required this.phone});

  final String name;

  /// Nine-digit Peruvian mobile, without +51.

  final String phone;

  String get firstName => name.split(' ').first;
}

/// Why the rider's data cannot be used, or null when it can.

String? validateRider(String rawName, String rawPhone, {String? ownPhone}) {
  final name = rawName.trim();

  final phone = rawPhone.replaceAll(RegExp(r'\D'), '');

  if (name.length < 2 || name.length > 30) {
    return 'Escribe su nombre (2 a 30 letras)';
  }

  if (!isValidPeruMobile(phone)) {
    return 'Escribe un celular de 9 dígitos que empiece con 9';
  }

  if (phone == ownPhone) return 'Ese es tu número; escribe el de quien viaja';

  return null;
}

/// Radius of the first search round (RN-05).

const searchRadiusKm = 1.5;

/// Closer than this, the destination is the pickup itself; the server

/// refuses it too (functions/src/trips.ts).

const minTripKm = 0.1;
