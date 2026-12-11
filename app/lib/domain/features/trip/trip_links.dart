import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/trip/trip_service.dart';
import 'package:motoya/domain/shared/format.dart';

/// Text shared through WhatsApp so a relative knows who is driving
/// (RF-P14). Live location goes through WhatsApp's own sharing; a web link
/// with the live map is planned after formalization.
String tripShareMessage(TripStart trip, DateTime acceptedAt) {
  final d = trip.offer.driver;
  return 'Estoy viajando con MotoYa\n'
      'Conductor: ${d.firstName}\n'
      'Moto: ${d.motorbike} ${d.color.toLowerCase()} · Placa ${d.plate}\n'
      'De ${trip.draft.pickupName} a ${trip.draft.destinationName}\n'
      'Mi ruta: ${routeLink(trip.draft.pickup, trip.draft.destination)}\n'
      'Pedí la moto a las ${formatClock(acceptedAt)}. '
      'Te comparto mi ubicación en tiempo real por WhatsApp.';
}

/// The trip's route on Google Maps, which opens on any phone.
String routeLink(GeoPoint from, GeoPoint to) =>
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'origin': '${from.lat},${from.lng}',
      'destination': '${to.lat},${to.lng}',
      'travelmode': 'driving',
    }).toString();

/// Text for whoever rides when the passenger asked for someone else
/// (RN-65). Carries the PIN, so it only goes to that person's chat.
String riderShareMessage(TripStart trip) {
  final d = trip.offer.driver;
  return 'Hola ${trip.draft.rider!.firstName}, te pedí una MotoYa.\n'
      'Conductor: ${d.firstName} (★ ${d.rating})\n'
      'Moto: ${d.motorbike} ${d.color.toLowerCase()} · Placa ${d.plate}\n'
      'PIN: ${trip.pin} (díselo al conductor al subir)\n'
      'Comparte tu ubicación en tiempo real de WhatsApp conmigo mientras '
      'viajas.';
}

/// WhatsApp link with [message]; straight to [phone]'s chat (a Peruvian
/// mobile) when given, otherwise the passenger picks the contact.
Uri whatsAppUri(String message, {String? phone}) =>
    Uri.https('wa.me', phone == null ? '/' : '/51$phone', {'text': message});
