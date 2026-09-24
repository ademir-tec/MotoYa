import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Suggestion topics from RN-66.
enum SuggestionTopic {
  app('App'),
  prices('Precios'),
  drivers('Conductores'),
  safety('Seguridad'),
  other('Otra');

  const SuggestionTopic(this.label);

  final String label;
}

/// Account actions that only the server may perform. [FakeAccountService]
/// stands in until the Cloud Functions exist.
abstract interface class AccountService {
  /// Goes to support's suggestion inbox (RN-66).
  Future<void> sendSuggestion(SuggestionTopic topic, String text);

  /// Deletes the account and its personal data (RF-P32, section 9.5).
  Future<void> deleteAccount();
}

class FakeAccountService implements AccountService {
  @override
  Future<void> sendSuggestion(SuggestionTopic topic, String text) =>
      Future.delayed(const Duration(milliseconds: 400));

  @override
  Future<void> deleteAccount() =>
      Future.delayed(const Duration(milliseconds: 400));
}

final accountServiceProvider = Provider<AccountService>(
  (ref) => FakeAccountService(),
);
