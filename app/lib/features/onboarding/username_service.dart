import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'onboarding_controller.dart';

/// Keeps aliases unique (RN-75). A Cloud Function owns the real list and
/// checks again when the alias is saved, so two people typing the same
/// alias at once cannot both get it.
abstract interface class UsernameService {
  /// Whether nobody else uses [username]; capital letters do not count.
  Future<bool> isAvailable(String username);

  /// Reserves [username] for this account, releasing [previous]. False
  /// if someone took it in the meantime.
  Future<bool> claim(String username, {String? previous});
}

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
  Future<bool> claim(String username, {String? previous}) async {
    await Future<void>.delayed(delay);
    final key = usernameKey(username);
    if (previous != null && usernameKey(previous) == key) return true;
    if (_taken.contains(key)) return false;
    if (previous != null) _taken.remove(usernameKey(previous));
    _taken.add(key);
    return true;
  }
}

final usernameServiceProvider = Provider<UsernameService>(
  (ref) => FakeUsernameService(),
);

/// Free aliases close to [taken], to offer when it is in use.
Future<List<String>> suggestUsernames(
  UsernameService service,
  String taken, {
  math.Random? random,
}) async {
  final rng = random ?? math.Random();
  final base = taken.length > 14 ? taken.substring(0, 14) : taken;
  final candidates = {
    '${base}_hga',
    '$base${rng.nextInt(90) + 10}',
    '${base}_${rng.nextInt(900) + 100}',
  }.where((c) => validateUsername(c) == null);
  final free = <String>[];
  for (final c in candidates) {
    if (await service.isAvailable(c)) free.add(c);
  }
  return free;
}
