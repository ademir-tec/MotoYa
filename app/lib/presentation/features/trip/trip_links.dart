import 'package:flutter/material.dart';
import 'package:motoya/domain/features/trip/trip_links.dart';
import 'package:url_launcher/url_launcher.dart';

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
