class PanelAuthFailure implements Exception {
  const PanelAuthFailure(this.code, this.message);
  final String code;
  final String? message;
}

class PanelToken {
  const PanelToken(this.claims, this.authTime);
  final Map<String, dynamic>? claims;
  final DateTime? authTime;
}

abstract interface class PanelUser {
  String get uid;
  String? get email;
  Future<PanelToken> getIdTokenResult([bool forceRefresh = false]);
}

abstract interface class PanelIdentityRepository {
  PanelUser? get currentUser;
  Stream<PanelUser?> idTokenChanges();
  Stream<PanelUser?> authStateChanges();
  Future<void> signInWithEmailAndPassword({
    required String email,
    required String password,
  });
  Future<void> sendPasswordResetEmail({required String email});
  Future<void> signOut();
}

class ActionFailure implements Exception {
  const ActionFailure(this.message);
  final String message;
}

abstract interface class PanelCommandGateway {
  Future<Map<String, dynamic>> execute(
    String command,
    Map<String, Object?> data,
  );
}
