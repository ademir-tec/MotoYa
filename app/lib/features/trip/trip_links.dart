import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/format.dart';
import 'trip_service.dart';

/// Text shared through WhatsApp so a relative knows who is driving
/// (RF-P14). Live location goes through WhatsApp's own sharing; a web link
/// with the live map is planned after formalization.
String tripShareMessage(TripStart trip, DateTime acceptedAt) {
  final d = trip.offer.driver;
  return 'Estoy viajando con MotoYa\n'
      'Conductor: ${d.name}\n'
      'Moto: ${d.motorbike} ${d.color.toLowerCase()} · Placa ${d.plate}\n'
      'De ${trip.draft.pickupName} a ${trip.draft.destinationName}\n'
      'Pedí la moto a las ${formatClock(acceptedAt)}. '
      'Te comparto mi ubicación en tiempo real por WhatsApp.';
}

/// Text for whoever rides when the passenger asked for someone else
/// (RN-65). Carries the PIN, so it only goes to that person's chat.
String riderShareMessage(TripStart trip) {
  final d = trip.offer.driver;
  return 'Hola ${trip.draft.rider!.firstName}, te pedí una MotoYa.\n'
      'Conductor: ${d.name} (★ ${d.rating})\n'
      'Moto: ${d.motorbike} ${d.color.toLowerCase()} · Placa ${d.plate}\n'
      'PIN: ${trip.pin} (díselo al conductor al subir)\n'
      'Comparte tu ubicación en tiempo real de WhatsApp conmigo mientras '
      'viajas.';
}

/// WhatsApp link with [message]; straight to [phone]'s chat (a Peruvian
/// mobile) when given, otherwise the passenger picks the contact.
Uri whatsAppUri(String message, {String? phone}) =>
    Uri.https('wa.me', phone == null ? '/' : '/51$phone', {'text': message});

Future<void> shareOnWhatsApp(
  BuildContext context,
  String message, {
  String? phone,
}) => _open(
  context,
  whatsAppUri(message, phone: phone),
  'No se pudo abrir WhatsApp',
);

Future<void> callNumber(BuildContext context, String number) => _open(
  context,
  Uri(scheme: 'tel', path: number.replaceAll(' ', '')),
  'No se pudo abrir el teléfono',
);

Future<void> _open(BuildContext context, Uri uri, String failure) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Exception {
    opened = false;
  }
  if (!opened) messenger.showSnackBar(SnackBar(content: Text(failure)));
}
