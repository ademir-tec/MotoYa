import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../driver/driver_home_controller.dart';
import '../driver/driver_profile.dart';
import '../driver/driver_trip_controller.dart';
import '../onboarding/onboarding_controller.dart';
import '../passenger/passenger_home_controller.dart';
import '../ride/ride_search_controller.dart';
import '../trip/trip_controller.dart';
import 'account_service.dart';
import 'emergency_contacts.dart';
import 'trip_history.dart';

/// Forgets everything about the current user on this phone.
void _clearSession(WidgetRef ref) {
  ref.read(tripProvider.notifier).reset();
  ref.read(rideSearchProvider.notifier).cancel();
  ref.invalidate(onboardingProvider);
  ref.invalidate(passengerHomeProvider);
  ref.invalidate(emergencyContactsProvider);
  ref.invalidate(tripHistoryProvider);
  ref.read(driverTripProvider.notifier).reset();
  ref.read(driverHomeProvider.notifier).setOnline(false);
  ref.invalidate(driverEarningsProvider);
}

Future<void> confirmSignOut(BuildContext context, WidgetRef ref) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('¿Cerrar sesión?'),
      content: const Text(
        'Para volver a entrar te enviaremos un código a tu celular.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Cerrar sesión'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  _clearSession(ref);
  context.go('/');
}

Future<void> confirmDeleteAccount(BuildContext context, WidgetRef ref) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('¿Eliminar tu cuenta?'),
      content: const Text(
        'Se borrarán tu perfil, tus contactos de emergencia y tu historial '
        'de viajes. No se puede deshacer.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.sos),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Eliminar cuenta'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(accountServiceProvider).deleteAccount();
  } on Exception {
    messenger.showSnackBar(
      const SnackBar(content: Text('No se pudo eliminar. Intenta de nuevo.')),
    );
    return;
  }
  if (!context.mounted) return;
  _clearSession(ref);
  context.go('/');
  messenger.showSnackBar(
    const SnackBar(content: Text('Tu cuenta fue eliminada')),
  );
}
