import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/account/emergency_contacts.dart';
import 'package:motoya/domain/shared/format.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/trip/trip_links.dart';

/// RF-P14: who the trip goes to. The emergency contacts first, each
/// straight to their WhatsApp chat; anyone else through WhatsApp's own
/// list.
Future<void> showShareTripSheet(
  BuildContext context,
  WidgetRef ref,
  String message,
) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheet) {
      final contacts = ref.read(emergencyContactsProvider);
      final text = Theme.of(sheet).textTheme;
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Compartir tu viaje', style: text.headlineSmall),
            const SizedBox(height: 6),
            Text(
              'Les llega el conductor, la moto, la placa y tu ruta. En '
              'WhatsApp comparte también tu ubicación en tiempo real.',
              style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: 12),
            for (final c in contacts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                minVerticalPadding: 12,
                leading: const CircleAvatar(
                  backgroundColor: AppColors.actionSoft,
                  child: Icon(Icons.person_outline, color: AppColors.action),
                ),
                title: Text(c.name),
                subtitle: Text('+51 ${formatPhone(c.phone)}'),
                trailing: const Icon(Icons.send_outlined),
                onTap: () => shareOnWhatsApp(sheet, message, phone: c.phone),
              ),
            if (contacts.isEmpty)
              TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () {
                  Navigator.pop(sheet);
                  context.push('/pasajero/contactos');
                },
                icon: const Icon(Icons.contact_emergency_outlined),
                label: const Text('Agregar contactos de emergencia'),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => shareOnWhatsApp(sheet, message),
              icon: const Icon(Icons.share_outlined),
              label: const Text('Elegir otro contacto'),
            ),
          ],
        ),
      );
    },
  );
}
