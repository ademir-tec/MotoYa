// Section 3.4 of the requirements: one role per person on the team.

enum Role {
  agent('Agente de soporte'),

  admin('Administrador'),

  owner('Dueño'),

  accountant('Contador');

  const Role(this.label);

  final String label;

  static Role? parse(Object? value) {
    for (final r in values) {
      if (r.name == value) return r;
    }

    return null;
  }

  // Attends drivers, top-ups, passengers and SOS.

  bool get supports => this != accountant;

  // Sees phones, the team and the agents' history; adjusts balances.

  bool get manages => this == admin || this == owner;

  bool get seesMoney => this == owner || this == accountant;
}

sealed class Session {
  const Session();
}

class SignedOut extends Session {
  const SignedOut();
}

// Signed in with an account that has no role in the panel.

class NotStaff extends Session {
  const NotStaff(this.email);

  final String email;
}

class StaffSession extends Session {
  const StaffSession({
    required this.uid,

    required this.email,

    required this.name,

    required this.role,

    required this.authTime,
  });

  final String uid;

  final String email;

  final String name;

  final Role role;

  // When this sign-in happened, in seconds: the server marks it as

  // verified after the authenticator code.

  final int authTime;
}

// Whether this session passed the authenticator code (10.1).

class SecondFactor {
  const SecondFactor({required this.enrolled, required this.verified});

  // The person already scanned the QR once.

  final bool enrolled;

  // This very sign-in typed a right code.

  final bool verified;
}
