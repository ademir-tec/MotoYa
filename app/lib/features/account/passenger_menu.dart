import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/format.dart';
import '../../shared/models/avatar.dart';
import '../onboarding/onboarding_controller.dart';
import '../passenger/passenger_home_controller.dart';
import '../ride/ride_search_controller.dart';
import '../trip/trip_controller.dart';
import 'account_service.dart';
import 'emergency_contacts.dart';
import 'trip_history.dart';

/// Side menu opened from the avatar on the passenger home.
class PassengerMenu extends ConsumerWidget {
  const PassengerMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(onboardingProvider);
    final contacts = ref.watch(emergencyContactsProvider).length;
    final text = Theme.of(context).textTheme;

    void open(String location) {
      Navigator.pop(context);
      context.push(location);
    }

    return Drawer(
      backgroundColor: AppColors.surface,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  AvatarCircle(avatar: avatarById(profile.avatarId), size: 60),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.alias.isEmpty ? 'Pasajero' : profile.alias,
                          style: text.titleLarge,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (profile.phone case final phone?)
                          Text(
                            '+51 ${formatPhone(phone)}',
                            style: text.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => open('/perfil/editar'),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Editar perfil'),
                ),
              ),
            ),
            const Divider(height: 24),
            _Item(
              icon: Icons.receipt_long_outlined,
              title: 'Mis viajes',
              onTap: () => open('/pasajero/viajes'),
            ),
            _Item(
              icon: Icons.contact_phone_outlined,
              title: 'Contactos de emergencia',
              subtitle: contacts == 0
                  ? 'Agrega hasta $maxEmergencyContacts para el SOS'
                  : '$contacts de $maxEmergencyContacts',
              warn: contacts == 0,
              onTap: () => open('/pasajero/contactos'),
            ),
            _Item(
              icon: Icons.lightbulb_outline,
              title: 'Enviar una sugerencia',
              onTap: () => open('/sugerencias'),
            ),
            _Item(
              icon: Icons.two_wheeler,
              title: 'Quiero ser conductor',
              subtitle: 'Regístrate con tu moto',
              onTap: () => open('/conductor/registro'),
            ),
            const Divider(height: 24),
            _Item(
              icon: Icons.logout,
              title: 'Cerrar sesión',
              onTap: () => _signOut(context, ref),
            ),
            _Item(
              icon: Icons.delete_outline,
              title: 'Eliminar mi cuenta',
              danger: true,
              onTap: () => _deleteAccount(context, ref),
            ),
            const SizedBox(height: 16),
            Center(child: Text('MotoYa 1.0.0', style: text.bodySmall)),
          ],
        ),
      ),
    );
  }
}

/// Forgets everything about the current user on this phone.
void _clearSession(WidgetRef ref) {
  ref.read(tripProvider.notifier).reset();
  ref.read(rideSearchProvider.notifier).cancel();
  ref.invalidate(onboardingProvider);
  ref.invalidate(passengerHomeProvider);
  ref.invalidate(emergencyContactsProvider);
  ref.invalidate(tripHistoryProvider);
}

Future<void> _signOut(BuildContext context, WidgetRef ref) async {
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

Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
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

class _Item extends StatelessWidget {
  const _Item({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.warn = false,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  /// Highlights something the passenger should still set up.
  final bool warn;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.sos : AppColors.text;
    return ListTile(
      minTileHeight: 56,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(icon, color: color),
      title: Text(title, style: TextStyle(color: color)),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: TextStyle(
                color: warn ? AppColors.action : AppColors.textMuted,
              ),
            ),
      onTap: onTap,
    );
  }
}
