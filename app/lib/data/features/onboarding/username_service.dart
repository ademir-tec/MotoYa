import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:motoya/domain/features/legal/legal_screen.dart';
import 'package:motoya/domain/features/onboarding/onboarding_controller.dart';
import 'package:motoya/domain/features/onboarding/username_service.dart';

/// Stands in for the server with a few aliases already taken.

class FakeUsernameService implements UsernameService {
  FakeUsernameService({
    Iterable<String> taken = const [
      'mateo',

      'mateo_ayacucho',

      'juan',

      'maria',

      'ana',

      'carlos',

      'motoya',

      'soporte',

      'admin',
    ],

    this.delay = const Duration(milliseconds: 350),
  }) : _taken = {for (final u in taken) usernameKey(u)};

  final Set<String> _taken;

  final Duration delay;

  @override
  Future<bool> isAvailable(String username) async {
    await Future<void>.delayed(delay);

    return !_taken.contains(usernameKey(username));
  }

  @override
  Future<bool> claim(
    String username, {

    String? previous,

    String? name,

    String? avatarId,
  }) async {
    await Future<void>.delayed(delay);

    final key = usernameKey(username);

    if (previous != null && usernameKey(previous) == key) return true;

    if (_taken.contains(key)) return false;

    if (previous != null) _taken.remove(usernameKey(previous));

    _taken.add(key);

    return true;
  }
}

/// The saveProfile and checkUsername Cloud Functions, in Santiago next to

/// Firestore. The server knows the current alias, so [previous] is not

/// sent.

class FirebaseUsernameService implements UsernameService {
  FirebaseUsernameService(this._functions);

  final FirebaseFunctions _functions;

  @override
  Future<bool> isAvailable(String username) async {
    final result = await _call('checkUsername', {'username': username});

    return result['available'] == true;
  }

  @override
  Future<bool> claim(
    String username, {

    String? previous,

    String? name,

    String? avatarId,
  }) async {
    final result = await _call('saveProfile', {
      'username': username,

      'name': name,

      'avatarId': avatarId,

      // The phone screen says continuing accepts these texts.
      'termsVersion': legalVersion,
    });

    return result['saved'] == true;
  }

  Future<Map<String, dynamic>> _call(
    String function,

    Map<String, Object?> data,
  ) async {
    try {
      final result = await _functions.httpsCallable(function).call(data);

      return Map<String, dynamic>.from(result.data as Map);
    } on FirebaseFunctionsException catch (e) {
      debugPrint('$function failed: ${e.code} ${e.message}');

      throw ProfileSaveFailure(switch (e.code) {
        // The server's own message, already in Spanish.

        'invalid-argument' ||
        'permission-denied' ||
        'unauthenticated' => e.message ?? 'No pudimos guardar tu perfil',

        'unavailable' ||
        'deadline-exceeded' => 'No hay conexión. Revisa tus datos o tu Wi-Fi',

        _ => 'No pudimos guardar tu perfil. Inténtalo de nuevo',
      });
    }
  }
}
