import 'package:motoya_admin/application/panel_sessions.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya_admin/domain/core/session.dart';

final sessionProvider = StreamProvider<Session>(
  (ref) => watchPanelSessions(auth, db, panelOperations),
);

/// The signed-in staff member. Only used under the panel shell, where the

/// router guarantees there is one.

final staffProvider = Provider<StaffSession>((ref) {
  final session = ref.watch(sessionProvider).value;

  if (session is StaffSession) return session;

  throw StateError('No staff session');
});

final secondFactorProvider = StreamProvider<SecondFactor?>(
  (ref) => watchPanelSecondFactor(db, ref.watch(sessionProvider).value),
);
