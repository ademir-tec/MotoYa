import 'package:motoya/domain/demo_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/account/emergency_contacts.dart';
import 'package:motoya/composition/features/driver/driver_home_controller.dart';
import 'package:motoya/composition/features/driver/driver_profile.dart';
import 'package:motoya/composition/features/driver/my_driver.dart';
import 'package:motoya/composition/features/driver/wallet.dart';
import 'package:motoya/composition/runtime.dart';
import 'package:motoya/domain/features/account/emergency_contacts.dart';
import 'package:motoya/domain/features/driver/driver_profile.dart';
import 'package:motoya/domain/features/driver/my_driver.dart';
import 'package:motoya/domain/features/driver/wallet.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/legal/legal_screen.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/account/account_actions.dart';
import 'package:motoya/presentation/features/driver/driver_home_screen.dart';
import 'package:motoya/presentation/features/ride/driver_summary.dart';
import 'package:motoya/presentation/shared/widgets/back_arrow.dart';

/// "Perfil Conductor" from the Stitch design (docs/stitch, screen 6):

/// verified photo, rank progress, online switch, today's earnings,

/// documents, vehicle and account actions (RF-C15, RF-C16, RF-C20,

/// RF-C23 to RF-C25).

class DriverProfileScreen extends ConsumerWidget {
  const DriverProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(myDriverProvider);

    if (mine == null) {
      return Scaffold(
        appBar: AppBar(
          leading: const BackArrow(fallback: '/conductor'),

          title: const Text('Perfil conductor'),
        ),

        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final me = mine.summary;

    final stats = mine.stats;

    final docs = mine.documents;

    final home = ref.watch(driverHomeProvider);

    final earnings = ref.watch(driverEarningsProvider);

    final account = ref.watch(driverAccountProvider);

    final contacts = ref.watch(emergencyContactsProvider).length;

    final text = Theme.of(context).textTheme;

    final next = nextRankFor(me.rank, stats);

    return Scaffold(
      backgroundColor: AppColors.surfaceAlt,

      appBar: AppBar(
        leading: const BackArrow(fallback: '/conductor'),

        title: const Text('Perfil conductor'),
      ),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),

        children: [
          Center(
            child: Stack(
              children: [
                DriverAvatar(driver: me, size: 104, color: AppColors.surface),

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
            me.rating == 0
                ? 'Sin calificaciones aún · ${stats.trips} viajes en Huamanga'
                : '★ ${me.rating} · ${stats.trips} viajes en Huamanga',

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

                    const Spacer(),

                    if (next != null)
                      Text(
                        '${(next.progress * 100).round()}%',

                        style: text.titleMedium?.copyWith(
                          color: AppColors.action,
                        ),
                      ),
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

              onChanged: (on) => on
                  ? connectDriver(context, ref)
                  : ref.read(driverHomeProvider.notifier).setOnline(false),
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

          _Balance(account: account, inLaunch: home.inLaunch),

          const SizedBox(height: 12),

          _Documents(docs: docs, now: home.now, change: mine.change),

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

          const SizedBox(height: 12),

          _Card(
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: AppColors.actionSoft,

                  child: Icon(Icons.support_agent, color: AppColors.brand),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      Text('Base MotoYa Huamanga', style: text.titleSmall),

                      Text(
                        'Soporte para conductores: recargas, viajes y '
                        'documentos',

                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 8),

                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),

                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),

                  onPressed: () => context.push('/soporte'),

                  child: const Text('Ayuda'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          for (final doc in LegalDoc.values)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.text),

              onPressed: () => context.push(doc.path),

              child: Text(doc.title),
            ),

          const SizedBox(height: 8),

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

    const white = Colors.white;

    const soft = Color(0xCCFFFFFF);

    // Dark, so it never reads as the MotoYa balance below it.

    return _Card(
      color: _earningsColor,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,

        children: [
          Row(
            children: [
              const Icon(Icons.payments_outlined, color: white),

              const SizedBox(width: 8),

              Expanded(
                child: Text(
                  'Ganancias de hoy',

                  style: text.titleMedium?.copyWith(color: white),
                ),
              ),

              Text(
                '${earnings.length} ${earnings.length == 1 ? 'viaje' : 'viajes'}',

                style: text.labelLarge?.copyWith(color: white),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Text(
            formatSoles(total),

            style: text.displaySmall?.copyWith(color: white),
          ),

          Text(
            'Cobrado directo en efectivo, Yape o Plin',

            style: text.bodySmall?.copyWith(color: soft),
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

/// The balance that pays commissions (RF-C09, RF-C10), with the way to

/// top it up.

class _Balance extends StatelessWidget {
  const _Balance({required this.account, required this.inLaunch});

  final DriverAccount account;

  final bool inLaunch;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final low = !inLaunch && account.balance < DriverRules.lowBalance;

    final pending = account.pendingTopUps;

    return _Card(
      color: AppColors.actionSoft,

      onTap: () => context.push('/conductor/saldo'),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,

        children: [
          Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,

                color: AppColors.action,
              ),

              const SizedBox(width: 8),

              Expanded(child: Text('Saldo MotoYa', style: text.titleMedium)),

              if (low)
                Text(
                  'Saldo bajo',

                  style: text.labelLarge?.copyWith(color: AppColors.action),
                ),
            ],
          ),

          const SizedBox(height: 8),

          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      formatSoles(account.balance),

                      style: text.headlineMedium,
                    ),

                    Text(
                      inLaunch
                          ? 'Mes de lanzamiento: sin comisión'
                          : 'Comisión: S/ 0.333 por km',

                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),

              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),

                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),

                onPressed: () => context.push('/conductor/recarga'),

                icon: const Icon(Icons.add),

                label: const Text('Recargar'),
              ),
            ],
          ),

          if (pending.isNotEmpty) ...[
            const SizedBox(height: 10),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),

              decoration: BoxDecoration(
                color: AppColors.notice,

                borderRadius: BorderRadius.circular(10),
              ),

              child: Text(
                pending.length == 1
                    ? 'Recarga de ${formatSoles(pending.first.amount)} en '
                          'revisión por soporte'
                    : '${pending.length} recargas en revisión por soporte',

                style: text.bodySmall,
              ),
            ),
          ],

          const SizedBox(height: 4),

          Align(
            alignment: Alignment.centerLeft,

            child: TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),

              onPressed: () => context.push('/conductor/saldo'),

              icon: const Icon(Icons.history, size: 20),

              label: const Text('Ver historial de movimientos'),
            ),
          ),
        ],
      ),
    );
  }
}

/// RF-C16: reminders 30 and 7 days before a document expires. RF-C25:

/// the approved data is read-only; changes go to support.

class _Documents extends ConsumerWidget {
  const _Documents({required this.docs, required this.now, this.change});

  final DriverDocuments docs;

  final DateTime now;

  /// The latest change sent to support, if any.

  final DriverChangeRequest? change;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;

    final change = this.change;

    final service = ref.watch(myDriverServiceProvider);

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
      final today = DateTime(now.year, now.month, now.day);

      final days = date.difference(today).inDays;

      if (date.isBefore(today)) return 'vencido';

      return days <= 30
          ? 'vence en $days ${days == 1 ? 'día' : 'días'}'
          : 'vence ${date.day.toString().padLeft(2, '0')}/'
                '${date.month.toString().padLeft(2, '0')}/${date.year}';
    }

    bool soon(DateTime date) =>
        date.difference(DateTime(now.year, now.month, now.day)).inDays <= 30;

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

          if (change != null) ...[
            const SizedBox(height: 10),

            Container(
              padding: const EdgeInsets.all(12),

              decoration: BoxDecoration(
                color: switch (change.status) {
                  ChangeStatus.inReview => AppColors.notice,

                  ChangeStatus.approved => AppColors.surfaceAlt,

                  ChangeStatus.rejected => AppColors.notice,
                },

                borderRadius: BorderRadius.circular(10),
              ),

              child: Text(switch (change.status) {
                ChangeStatus.inReview =>
                  '"${change.kind.label}" está en revisión. Sigues '
                      'trabajando con tus datos aprobados.',

                ChangeStatus.approved =>
                  'Soporte aprobó "${change.kind.label}". Tus datos ya '
                      'están al día.',

                ChangeStatus.rejected =>
                  'Soporte no aprobó "${change.kind.label}": '
                      '${change.note ?? 'revisa los datos y envíalo de nuevo'}.',
              }, style: text.bodySmall),
            ),

            // Demo: play support's answer.
            if (demoMode &&
                change.status == ChangeStatus.inReview &&
                service is DemoDriverControl)
              Wrap(
                spacing: 8,

                children: [
                  TextButton(
                    onPressed: (service as DemoDriverControl).debugApprove,

                    child: const Text('Prueba: aprobar'),
                  ),

                  TextButton(
                    onPressed: (service as DemoDriverControl).debugReject,

                    child: const Text('Prueba: rechazar'),
                  ),
                ],
              ),
          ],

          const SizedBox(height: 8),

          // RF-C25: approved data is read-only; changes go back to review

          // while the driver keeps working with the approved ones.
          OutlinedButton(
            onPressed: change?.status == ChangeStatus.inReview
                ? null
                : () => context.push('/conductor/cambios'),

            child: const Text('Modificar y enviar a revisión'),
          ),
        ],
      ),
    );
  }
}

/// Dark gray of the earnings card, with white text on it.

const _earningsColor = Color(0xFF3A3F47);

const _earningsTileColor = Color(0xFF4B515B);

class _Card extends StatelessWidget {
  const _Card({required this.child, this.onTap, this.color});

  final Widget child;

  final VoidCallback? onTap;

  final Color? color;

  @override
  Widget build(BuildContext context) => Material(
    color: color ?? AppColors.surface,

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
        color: _earningsTileColor,

        borderRadius: BorderRadius.circular(10),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Text(
            label,

            style: text.bodySmall?.copyWith(color: const Color(0xCCFFFFFF)),
          ),

          Text(value, style: text.titleMedium?.copyWith(color: Colors.white)),
        ],
      ),
    );
  }
}
