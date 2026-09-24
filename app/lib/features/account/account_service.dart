import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What a feedback form sends to support.
enum FeedbackKind {
  /// RN-66: ideas, with topic app, precios, conductores, seguridad, otra.
  suggestion(
    title: 'Enviar una sugerencia',
    intro: '¿Qué mejorarías de MotoYa? Leemos todas las sugerencias.',
    topics: ['App', 'Precios', 'Conductores', 'Seguridad', 'Otra'],
    hint: 'Cuéntanos tu idea',
    thanks: 'Gracias. Soporte leerá tu sugerencia.',
  ),

  /// RF-P20: a problem or a forgotten object on a trip.
  problem(
    title: 'Reportar un problema',
    intro:
        'Cuéntanos qué pasó. Soporte te responde por este medio o te llama '
        'si hace falta.',
    topics: ['Un viaje', 'Objeto olvidado', 'Cobro', 'Seguridad', 'Otro'],
    hint: 'Qué pasó, cuándo y con qué conductor',
    thanks: 'Recibimos tu reporte. Soporte te contactará.',
  );

  const FeedbackKind({
    required this.title,
    required this.intro,
    required this.topics,
    required this.hint,
    required this.thanks,
  });

  final String title;
  final String intro;
  final List<String> topics;
  final String hint;
  final String thanks;
}

/// Account actions that only the server may perform. [FakeAccountService]
/// stands in until the Cloud Functions exist.
abstract interface class AccountService {
  /// Goes to support's inbox with its topic (RN-66, RF-P20).
  Future<void> sendFeedback(FeedbackKind kind, String topic, String text);

  /// Deletes the account and its personal data (RF-P32, section 9.5).
  Future<void> deleteAccount();
}

class FakeAccountService implements AccountService {
  @override
  Future<void> sendFeedback(FeedbackKind kind, String topic, String text) =>
      Future.delayed(const Duration(milliseconds: 400));

  @override
  Future<void> deleteAccount() =>
      Future.delayed(const Duration(milliseconds: 400));
}

final accountServiceProvider = Provider<AccountService>(
  (ref) => FakeAccountService(),
);
