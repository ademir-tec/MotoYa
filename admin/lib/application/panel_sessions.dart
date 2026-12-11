import 'package:motoya_admin/domain/core/session.dart';
import 'package:motoya_admin/domain/panel_identity.dart';
import 'package:motoya_admin/domain/panel_data.dart';
import 'package:motoya_admin/application/panel_operations.dart';

Stream<Session> watchPanelSessions(
  PanelIdentityRepository identity,
  PanelDataRepository data,
  PanelOperations operations,
) async* {
  await for (final user in identity.idTokenChanges()) {
    if (user == null) {
      yield const SignedOut();

      continue;
    }

    final token = await user.getIdTokenResult();

    var role = Role.parse(token.claims?['role']);

    if (role == null) {
      try {
        await operations.execute('bootstrapOwner');

        role = Role.parse((await user.getIdTokenResult(true)).claims?['role']);
      } on ActionFailure {
        // Not the owner either: this account has no place in the panel.
      }
    }

    if (role == null) {
      yield NotStaff(user.email ?? '');

      continue;
    }

    final record = await data.doc('staff/${user.uid}').get();

    yield StaffSession(
      uid: user.uid,

      email: user.email ?? '',

      name: record.data()?['name'] as String? ?? user.email ?? '',

      role: role,

      authTime: (token.authTime?.millisecondsSinceEpoch ?? 0) ~/ 1000,
    );
  }
}

/// Follows the person's staff record: the server writes there which

/// sign-in passed the code. Null while signed out or loading.

Stream<SecondFactor?> watchPanelSecondFactor(
  PanelDataRepository data,
  Session? session,
) {
  if (session is! StaffSession) return Stream.value(null);
  return data
      .doc('staff/${session.uid}')
      .snapshots()
      .map(
        (doc) => SecondFactor(
          enrolled: doc.data()?['mfaEnrolled'] == true,
          verified: doc.data()?['mfaAuthTime'] == session.authTime,
        ),
      );
}
