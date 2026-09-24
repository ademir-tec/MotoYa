import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../account/account_actions.dart';
import '../account/emergency_contacts.dart';
import '../fare/fare_rules.dart';
import '../passenger/passenger_home_controller.dart';
import '../ride/driver_summary.dart';
import 'driver_home_controller.dart';
import 'driver_profile.dart';
import 'driver_request_service.dart';

/// "Perfil Conductor" from the Stitch design (docs/stitch, screen 6):
/// verified photo, rank progress, online switch, today's earnings,
/// documents, vehicle and account actions (RF-C15, RF-C16, RF-C20,
/// RF-C23 to RF-C25).
class DriverProfileScreen extends ConsumerWidget {
  const DriverProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const me = fakeMe;
    final stats = ref.watch(driverStatsProvider);
    final docs = ref.watch(driverDocumentsProvider);
    final home = ref.watch(driverHomeProvider);
    final earnings = ref.watch(driverEarningsProvider);
    final contacts = ref.watch(emergencyContactsProvider).length;
    final text = Theme.of(context).textTheme;
    final next = nextRankFor(me.rank, stats);

    return Scaffold(
      backgroundColor: AppColors.surfaceAlt,
      appBar: AppBar(title: const Text('Perfil conductor')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Center(
            child: Stack(
              children: [
                const DriverAvatar(
                  driver: me,
                  size: 104,
                  color: AppColors.surface,
                ),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: home.online
                          ? AppColors.positive
                          : AppColors.textMuted,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.surface, width: 3),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.verified_user, size: 16),
              const SizedBox(width: 4),
              Text('Foto verificada', style: text.labelMedium),
            ],
          ),
          const SizedBox(height: 8),
          Text(me.name, style: text.headlineSmall, textAlign: TextAlign.center),
          Text(
            '★ ${me.rating} · ${stats.trips} viajes en Huamanga',
            style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                'Placa ${me.plate} · ${me.motorbike} ${me.color.toLowerCase()}',
                style: text.labelLarge,
              ),
            ),
          ),
          const SizedBox(height: 16),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text('Tu rango', style: text.titleMedium),
                    const SizedBox(width: 8),
                    RankBadge(me.rank),
                  ],
                ),
                if (next != null) ...[
                  const SizedBox(height: 6),
                  Text(next.missing, style: text.bodyMedium),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: next.progress,
                      minHeight: 8,
                      color: AppColors.action,
                      backgroundColor: AppColors.surfaceAlt,
                    ),
                  ),
                ] else
                  Text(
                    'Tienes el rango más alto. Recibes las solicitudes primero.',
                    style: text.bodyMedium,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Material(
            color: home.online ? AppColors.positive : AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            child: SwitchListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              activeThumbColor: AppColors.positive,
              activeTrackColor: AppColors.surface,
              title: Text(
                home.online ? 'En línea y recibiendo ofertas' : 'Desconectado',
                style: text.titleMedium?.copyWith(
                  color: home.online ? AppColors.surface : AppColors.text,
                ),
              ),
              subtitle: Text(
                home.online
                    ? 'Solicitudes a 1.5 km o menos'
                    : 'Conéctate para recibir solicitudes',
                style: text.bodySmall?.copyWith(
                  color: home.online ? AppColors.surface : AppColors.textMuted,
                ),
              ),
              value: home.online,
              onChanged: ref.read(driverHomeProvider.notifier).setOnline,
            ),
          ),
          const SizedBox(height: 12),
          _Card(
            onTap: () => context.go('/pasajero'),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.actionSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.swap_horiz, color: AppColors.action),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Cambiar a modo pasajero', style: text.titleMedium),
                      Text('Pide una moto para ti', style: text.bodySmall),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Earnings(earnings: earnings),
          const SizedBox(height: 12),
          _Documents(docs: docs, now: home.now),
          const SizedBox(height: 12),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.two_wheeler, color: AppColors.action),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Vehículo registrado',
                        style: text.titleMedium,
                      ),
                    ),
                    Text(
                      'Activo',
                      style: text.labelLarge?.copyWith(
                        color: AppColors.positive,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${me.motorbike} · ${docs.year}',
                  style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  'Color ${me.color.toLowerCase()} · placa ${me.plate}',
                  style: text.bodySmall,
                ),
                if (docs.passengerHelmet)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Lleva casco para el pasajero',
                      style: text.bodySmall?.copyWith(
                        color: AppColors.positive,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Card(
            onTap: () => context.push('/pasajero/contactos'),
            child: Row(
              children: [
                const Icon(Icons.contact_phone_outlined, color: AppColors.sos),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Contactos de emergencia', style: text.titleMedium),
                      Text(
                        contacts == 0
                            ? 'Agrega hasta $maxEmergencyContacts'
                            : '$contacts de $maxEmergencyContacts',
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Card(
            onTap: () => context.push('/sugerencias'),
            child: Row(
              children: [
                const Icon(Icons.lightbulb_outline, color: AppColors.action),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Enviar una sugerencia', style: text.titleMedium),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
          const SizedBox(height: 20),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppColors.sos),
            onPressed: () => confirmSignOut(context, ref),
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.textMuted),
            onPressed: () => confirmDeleteAccount(context, ref),
            child: const Text('Eliminar mi cuenta'),
          ),
          const SizedBox(height: 8),
          Text(
            'MotoYa 1.0.0',
            style: text.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _Earnings extends StatelessWidget {
  const _Earnings({required this.earnings});

  final List<Earning> earnings;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    double sum(bool Function(Earning) test) =>
        earnings.where(test).fold(0.0, (a, e) => a + e.amount);
    final total = sum((_) => true);
    final cash = sum((e) => e.payment == PaymentMethod.cash);

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.payments_outlined, color: AppColors.positive),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Ganancias de hoy', style: text.titleMedium),
              ),
              Text(
                '${earnings.length} ${earnings.length == 1 ? 'viaje' : 'viajes'}',
                style: text.labelLarge,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(formatSoles(total), style: text.displaySmall),
          Text(
            'Cobrado directo en efectivo, Yape o Plin',
            style: text.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _Tile('Efectivo', formatSoles(cash))),
              const SizedBox(width: 10),
              Expanded(child: _Tile('Yape / Plin', formatSoles(total - cash))),
            ],
          ),
        ],
      ),
    );
  }
}

/// RF-C16: reminders 30 and 7 days before a document expires.
class _Documents extends StatelessWidget {
  const _Documents({required this.docs, required this.now});

  final DriverDocuments docs;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    Widget row(
      IconData icon,
      String label,
      String value, {
      bool warn = false,
    }) => Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: warn ? AppColors.notice : AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: text.bodyMedium)),
          Text(
            value,
            style: text.labelLarge?.copyWith(
              color: warn ? AppColors.action : AppColors.positive,
            ),
          ),
        ],
      ),
    );

    String expiry(DateTime date) {
      final days = date.difference(now).inDays;
      return days <= 30
          ? 'vence en $days ${days == 1 ? 'día' : 'días'}'
          : 'vence ${date.day.toString().padLeft(2, '0')}/'
                '${date.month.toString().padLeft(2, '0')}/${date.year}';
    }

    bool soon(DateTime date) => date.difference(now).inDays <= 30;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.shield_outlined, color: AppColors.action),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Mis datos y documentos', style: text.titleMedium),
              ),
              const Icon(Icons.check_circle, color: AppColors.positive),
            ],
          ),
          row(
            Icons.description_outlined,
            'SOAT',
            expiry(docs.soatExpires),
            warn: soon(docs.soatExpires),
          ),
          row(
            Icons.badge_outlined,
            'Licencia ${docs.licenseClass}',
            expiry(docs.licenseExpires),
            warn: soon(docs.licenseExpires),
          ),
          if (docs.hasRecord)
            row(Icons.gavel_outlined, 'Antecedentes', 'Sin observaciones'),
          const SizedBox(height: 8),
          // RF-C25: approved data is read-only; changes go back to review
          // while the driver keeps working with the approved ones.
          OutlinedButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Modificar y enviar a revisión'),
                content: const Text(
                  'Podrás cambiar tu celular, moto, color, placa, SOAT o casco. '
                  'Seguirás trabajando con tus datos aprobados hasta que '
                  'soporte revise el cambio. Tu nombre y DNI solo los cambia '
                  'soporte.\n\nEsta opción llega con el registro de '
                  'documentos.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Entendido'),
                  ),
                ],
              ),
            ),
            child: const Text('Modificar y enviar a revisión'),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.bodySmall),
          Text(value, style: text.titleMedium),
        ],
      ),
    );
  }
}
