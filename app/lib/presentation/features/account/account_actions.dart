import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/account/account_service.dart';
import 'package:motoya/composition/features/account/emergency_contacts.dart';
import 'package:motoya/composition/features/account/trip_history.dart';
import 'package:motoya/composition/features/driver/driver_home_controller.dart';
import 'package:motoya/composition/features/driver/driver_profile.dart';
import 'package:motoya/composition/features/driver/driver_trip_controller.dart';
import 'package:motoya/composition/features/onboarding/onboarding_controller.dart';
import 'package:motoya/composition/features/onboarding/phone_auth_service.dart';
import 'package:motoya/composition/features/passenger/passenger_home_controller.dart';
import 'package:motoya/composition/features/places/saved_places.dart';
import 'package:motoya/composition/features/ride/ride_search_controller.dart';
import 'package:motoya/composition/features/trip/trip_controller.dart';
import 'package:motoya/domain/features/account/account_service.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

/// Forgets everything about the current user on this phone.

Future<void> _clearSession(WidgetRef ref) async {
  await ref.read(phoneAuthServiceProvider).signOut();
  if (!ref.context.mounted) return;

  ref.read(tripProvider.notifier).reset();

  ref.read(rideSearchProvider.notifier).cancel();

  ref.invalidate(onboardingProvider);

  ref.invalidate(passengerHomeProvider);

  // Kept on the phone: erased here, not only forgotten in memory.

  ref.read(emergencyContactsProvider.notifier).clear();

  ref.read(savedPlacesProvider.notifier).clear();

  ref.read(tripHistoryProvider.notifier).clear();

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

  try {
    await _clearSession(ref);
  } on Exception {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo cerrar sesión. Intenta de nuevo.'),
        ),
      );
    }
    return;
  }
  if (!context.mounted) return;
  context.go('/');
}

Future<void> confirmDeleteAccount(BuildContext context, WidgetRef ref) async {
  final confirmed = await showDialog<bool>(
    context: context,

    builder: (context) => AlertDialog(
      title: const Text('¿Eliminar tu cuenta?'),

      content: const Text(
        'Se borrarán tu perfil, tu alias, tu número y tus contactos de '
        'emergencia; si eres conductor, también tu registro y tus '
        'documentos. Por seguridad, los viajes se guardan un tiempo, como '
        'dice la política de privacidad. No se puede deshacer.',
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
    if (!context.mounted) return;
    await _clearSession(ref);
  } on Exception catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          e is AccountFailure
              ? e.message
              : 'No se pudo eliminar. Intenta de nuevo.',
        ),
      ),
    );

    return;
  }

  if (!context.mounted) return;

  context.go('/');

  messenger.showSnackBar(
    const SnackBar(content: Text('Tu cuenta fue eliminada')),
  );
}
