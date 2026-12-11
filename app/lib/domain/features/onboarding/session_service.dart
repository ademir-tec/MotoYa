/// Loads the authenticated account without exposing an external SDK.
typedef SessionLoader = Future<SavedSession?> Function();

/// The account this phone signed in with, and its saved profile.
class SavedSession {
  const SavedSession({
    required this.phoneDigits,
    this.name = '',
    this.username = '',
    this.avatarId,
    this.profileLoaded = true,
  });

  /// Nine digits, without +51.
  final String phoneDigits;
  final String name;
  final String username;
  final String? avatarId;

  /// False when the profile could not be read (no signal and nothing in
  /// the phone's cache).
  final bool profileLoaded;

  /// Verified the phone but never saved a name and alias.
  bool get needsProfile => profileLoaded && username.isEmpty;
}

/// Where the app opens: the passenger's home when the session and the
/// profile are there, the profile step when only the phone was verified,
/// the welcome otherwise.
String startRouteFor(SavedSession? session) {
  if (session == null) return '/';
  return session.needsProfile ? '/avatar' : '/pasajero';
}
