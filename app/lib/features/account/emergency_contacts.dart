import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../onboarding/onboarding_controller.dart';

/// Up to three people who get an SMS with the driver, plate and location
/// when the passenger presses SOS (RF-P19, CU-06).
const maxEmergencyContacts = 3;

class EmergencyContact {
  const EmergencyContact({required this.name, required this.phone});

  final String name;

  /// Nine-digit Peruvian mobile, without +51.
  final String phone;
}

/// Kept in memory until the profile lives in Firestore
/// (usuario.contactos_emergencia, section 10).
class EmergencyContactsController extends Notifier<List<EmergencyContact>> {
  @override
  List<EmergencyContact> build() => const [];

  /// Adds a contact, or returns why it cannot be added.
  String? add(String rawName, String rawPhone) {
    final name = rawName.trim();
    final phone = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (state.length >= maxEmergencyContacts) {
      return 'Puedes registrar hasta $maxEmergencyContacts contactos';
    }
    if (name.length < 2 || name.length > 30) {
      return 'Escribe un nombre de 2 a 30 letras';
    }
    if (!isValidPeruMobile(phone)) {
      return 'Escribe un celular de 9 dígitos que empiece con 9';
    }
    if (phone == ref.read(onboardingProvider).phone) {
      return 'Usa el número de otra persona, no el tuyo';
    }
    if (state.any((c) => c.phone == phone)) {
      return 'Ese número ya está en tu lista';
    }
    state = [...state, EmergencyContact(name: name, phone: phone)];
    return null;
  }

  void remove(String phone) =>
      state = state.where((c) => c.phone != phone).toList();
}

final emergencyContactsProvider =
    NotifierProvider<EmergencyContactsController, List<EmergencyContact>>(
      EmergencyContactsController.new,
    );
