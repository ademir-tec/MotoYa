// A reason and the authenticator code, for the actions section 10.1

// asks to confirm again: fares, bans, balance, exports, team accounts.

class Confirmed {
  const Confirmed(this.reason, this.code);

  final String reason;

  final String code;
}
