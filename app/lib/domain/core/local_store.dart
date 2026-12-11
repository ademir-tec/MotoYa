/// Small things kept only on this phone: the saved places (home, work)
/// and the emergency contacts. Private by design: they never reach the
/// server, and signing out erases them.
abstract interface class LocalStore {
  String? read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}
