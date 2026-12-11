import 'dart:math' as math;

import 'package:motoya/domain/features/onboarding/onboarding_controller.dart';

/// Keeps aliases unique (RN-75). A Cloud Function owns the real list and
/// checks again when the alias is saved, so two people typing the same
/// alias at once cannot both get it.
abstract interface class UsernameService {
  /// Whether nobody else uses [username]; capital letters do not count.
  Future<bool> isAvailable(String username);

  /// Reserves [username] for this account, releasing [previous], and
  /// saves the [name] drivers see and the [avatarId]. False if someone
  /// took the alias in the meantime; throws [ProfileSaveFailure] when the
  /// server refuses for another reason.
  Future<bool> claim(
    String username, {
    String? previous,
    String? name,
    String? avatarId,
  });
}

class ProfileSaveFailure implements Exception {
  const ProfileSaveFailure(this.message);

  /// Ready to show on screen, in Spanish.
  final String message;

  @override
  String toString() => message;
}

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
