import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/core/local_store.dart';
import 'package:motoya/composition/features/onboarding/onboarding_controller.dart';
import 'package:motoya/domain/features/account/emergency_contacts.dart';
import 'package:motoya/domain/features/onboarding/onboarding_controller.dart';

/// Kept only on this phone: other people's numbers never reach the server,

/// and signing out erases them.

class EmergencyContactsController extends Notifier<List<EmergencyContact>> {
  static const _key = 'emergency_contacts';

  @override
  List<EmergencyContact> build() {
    final raw = ref.watch(localStoreProvider).read(_key);

    if (raw == null) return const [];

    try {
      return [
        for (final c in (jsonDecode(raw) as List).cast<Map<String, dynamic>>())
          EmergencyContact(
            name: c['name'] as String,

            phone: c['phone'] as String,
          ),
      ];
    } on Object {
      return const [];
    }
  }

  void _write() {
    final store = ref.read(localStoreProvider);

    if (state.isEmpty) {
      store.remove(_key);

      return;
    }

    store.write(
      _key,

      jsonEncode([
        for (final c in state) {'name': c.name, 'phone': c.phone},
      ]),
    );
  }

  /// Signing out forgets them on this phone.

  void clear() {
    state = const [];

    ref.read(localStoreProvider).remove(_key);
  }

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

    _write();

    return null;
  }

  void remove(String phone) {
    state = state.where((c) => c.phone != phone).toList();

    _write();
  }
}
