import 'package:motoya/domain/features/trip/trip_service.dart';

/// Quick replies so the passenger can answer without typing (RF-P13).
const passengerQuickReplies = [
  'Ya salgo',
  'Espérame 2 minutos',
  'Estoy en la puerta',
];

/// Quick replies for the driver (RF-C17).
const driverQuickReplies = [
  'En camino',
  'Estoy cerca',
  'Ya llegué',
  'Estoy afuera',
];

/// What a chat sheet shows: the messages, whether it still accepts new
/// ones, and the other person's name.
typedef ChatView = ({List<ChatMessage> messages, bool open, String peer});
