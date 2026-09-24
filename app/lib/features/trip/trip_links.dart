import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'trip_service.dart';

/// "3:15 p. m.", the way clocks read in Peru.
String formatClock(DateTime time) {
  final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${time.hour < 12 ? 'a. m.' : 'p. m.'}';
}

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

Future<void> shareOnWhatsApp(BuildContext context, String message) => _open(
  context,
  Uri.https('wa.me', '/', {'text': message}),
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
