import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:motoya_admin/composition/backend.dart';

/// Reads the role from the session token, signed by Google. The owner's

/// first sign-in asks the server for the role once (bootstrapOwner).

Future<void> signOut() => auth.signOut();

/// Section 10.1: the session ends after 15 minutes without use and after

/// 8 hours at most. Any click or key press counts as use.

class InactivityGuard extends StatefulWidget {
  const InactivityGuard({super.key, required this.child});

  static const idle = Duration(minutes: 15);

  static const longest = Duration(hours: 8);

  final Widget child;

  @override
  State<InactivityGuard> createState() => _InactivityGuardState();
}

class _InactivityGuardState extends State<InactivityGuard> {
  Timer? _idle;

  Timer? _longest;

  StreamSubscription<PanelUser?>? _users;

  @override
  void initState() {
    super.initState();

    _users = auth.authStateChanges().listen((user) {
      _idle?.cancel();

      _longest?.cancel();

      if (user == null) return;

      _longest = Timer(InactivityGuard.longest, signOut);

      _touch();
    });
  }

  void _touch() {
    if (auth.currentUser == null) return;

    _idle?.cancel();

    _idle = Timer(InactivityGuard.idle, signOut);
  }

  @override
  void dispose() {
    _users?.cancel();

    _idle?.cancel();

    _longest?.cancel();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,

    onPointerDown: (_) => _touch(),

    onPointerSignal: (_) => _touch(),

    child: Focus(
      onKeyEvent: (_, _) {
        _touch();

        return KeyEventResult.ignored;
      },

      child: widget.child,
    ),
  );
}
