import 'package:motoya/composition/core/app_version.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/places/location_service.dart';
import 'package:motoya/domain/features/places/location_service.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/account/account_record_source.dart';
import 'package:motoya/composition/features/account/emergency_contacts.dart';
import 'package:motoya/composition/features/account/passenger_profile_screen.dart';
import 'package:motoya/composition/features/account/passenger_standing.dart';
import 'package:motoya/composition/features/account/trip_history.dart';
import 'package:motoya/composition/features/onboarding/onboarding_controller.dart';
import 'package:motoya/composition/features/passenger/passenger_home_controller.dart';
import 'package:motoya/composition/features/places/saved_places.dart';
import 'package:motoya/domain/features/account/passenger_standing.dart';
import 'package:motoya/domain/features/account/trip_history.dart';
import 'package:motoya/domain/features/legal/legal_screen.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/shared/format.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/account/account_actions.dart';
import 'package:motoya/presentation/shared/models/avatar.dart';

/// The passenger's rating from drivers' reviews (RF-C14). Null until the

/// server has one.

/// What drivers rated the passenger (RF-C21): `users/{uid}.rating` on the

/// server; none in the demo. Null while there is no rating.

class PassengerRatingController extends Notifier<double?> {
  @override
  double? build() {
    final records = ref.watch(accountRecordSourceProvider);

    if (!records.enabled) return null;

    final subscription = records.rating().listen(
      (rating) => state = rating,
      onError: (Object _) {},
    );

    ref.onDispose(subscription.cancel);

    return null;
  }
}

/// "Perfil Pasajero" from the Stitch design (docs/stitch, screen 5).

class PassengerProfileScreen extends ConsumerWidget {
  const PassengerProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(onboardingProvider);

    final home = ref.watch(passengerHomeProvider);

    final history = ref.watch(tripHistoryProvider);

    final contacts = ref.watch(emergencyContactsProvider);

    final rating = ref.watch(passengerRatingProvider);

    final standing = ref.watch(passengerStandingProvider);

    final homeController = ref.read(passengerHomeProvider.notifier);

    final text = Theme.of(context).textTheme;

    final done = history
        .where((t) => t.outcome == TripOutcome.completed)
        .length;

    final missed = history.where((t) => t.outcome == TripOutcome.noShow).length;

    final punctual = done + missed == 0
        ? '—'
        : '${(done / (done + missed) * 100).round()}%';

    final phone = profile.phone;

    final contact = contacts.isEmpty ? null : contacts.first;

    final savedPlaces = ref.watch(savedPlacesProvider);

    return Scaffold(
      backgroundColor: AppColors.surfaceAlt,

      appBar: AppBar(
        title: const Text('Perfil pasajero'),

        actions: [
          IconButton(
            tooltip: 'Ayuda',

            icon: const Icon(Icons.help_outline),

            onPressed: () => context.push('/soporte'),
          ),
        ],
      ),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),

        children: [
          Center(
            child: Stack(
              children: [
                Container(
                  padding: const EdgeInsets.all(5),

                  decoration: const BoxDecoration(
                    color: AppColors.surface,

                    shape: BoxShape.circle,

                    boxShadow: [
                      BoxShadow(color: Color(0x22000000), blurRadius: 10),
                    ],
                  ),

                  child: AvatarCircle(
                    avatar: avatarById(profile.avatarId),

                    size: 104,
                  ),
                ),

                if (profile.phoneVerified)
                  const Positioned(
                    right: 6,

                    bottom: 6,

                    child: CircleAvatar(
                      radius: 13,

                      backgroundColor: AppColors.surface,

                      child: Icon(
                        Icons.verified,

                        size: 22,

                        color: AppColors.positive,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          Center(
            child: ActionChip(
              avatar: const Icon(Icons.edit_outlined, size: 18),

              label: const Text('Editar alias y avatar'),

              onPressed: () => context.push('/perfil/editar'),
            ),
          ),

          const SizedBox(height: 6),

          Text(
            profile.name.isEmpty ? 'Pasajero' : profile.name,

            style: text.headlineSmall,

            textAlign: TextAlign.center,
          ),

          if (profile.username.isNotEmpty)
            Text(
              '@${profile.username}',

              style: text.bodyMedium?.copyWith(color: AppColors.textMuted),

              textAlign: TextAlign.center,
            ),

          const SizedBox(height: 6),

          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),

              decoration: BoxDecoration(
                color: AppColors.actionSoft,

                borderRadius: BorderRadius.circular(999),
              ),

              child: Row(
                mainAxisSize: MainAxisSize.min,

                children: [
                  const Icon(Icons.circle, size: 8, color: AppColors.brand),

                  const SizedBox(width: 6),

                  Text(
                    'MODO PASAJERO ACTIVO',

                    style: text.labelMedium?.copyWith(
                      color: AppColors.brand,

                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: _Stat(
                  value: rating == null ? 'Nuevo' : '★ $rating',

                  label: 'Reputación',
                ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: _Stat(value: '$done', label: 'Viajes hechos'),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: _Stat(
                  value: punctual,

                  label: 'Puntual',

                  color: AppColors.positive,
                ),
              ),
            ],
          ),

          if (warningSummary(standing) case final summary?) ...[
            const SizedBox(height: 12),

            Container(
              padding: const EdgeInsets.all(12),

              decoration: BoxDecoration(
                color: AppColors.notice,

                borderRadius: BorderRadius.circular(12),

                border: Border.all(color: AppColors.noticeBorder),
              ),

              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  const Icon(Icons.warning_amber, color: AppColors.action),

                  const SizedBox(width: 10),

                  Expanded(child: Text(summary, style: text.bodyMedium)),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),

          _DriverBanner(onTap: () => context.push('/conductor/registro')),

          const _Section('Datos personales'),

          _Group(
            children: [
              _Tile(
                icon: Icons.phone_iphone,

                label: 'Número celular',

                value: phone == null
                    ? 'Sin verificar'
                    : '+51 ${formatPhone(phone)}',

                trailing: profile.phoneVerified
                    ? const _Pill(
                        icon: Icons.verified_outlined,

                        text: 'Verificado por SMS',

                        color: AppColors.positive,
                      )
                    : null,
              ),

              _Tile(
                icon: Icons.contact_emergency_outlined,

                iconColor: AppColors.sos,

                label: 'Contacto de emergencia SOS',

                value: contact == null
                    ? 'Sin contactos'
                    : '${contact.name} (+51 ${formatPhone(contact.phone)})',

                trailing: _Pill(
                  text: contact == null ? 'Agregar' : 'Configurado',

                  color: contact == null
                      ? AppColors.action
                      : AppColors.textMuted,
                ),

                onTap: () => context.push('/pasajero/contactos'),
              ),

              _Tile(
                icon: Icons.bookmark_border,

                label: 'Mis lugares',

                value: savedPlaces.isEmpty
                    ? 'Guarda tu casa, tu trabajo…'
                    : savedPlaces.map((p) => p.name).join(', '),

                trailing: const Icon(Icons.chevron_right),

                onTap: () => context.push('/pasajero/lugares'),
              ),
            ],
          ),

          const _Section('Viaje y pagos'),

          _Group(
            children: [
              _Tile(
                icon: Icons.account_balance_wallet_outlined,

                label: 'Método preferido',

                value: home.payment.label,

                detail: 'El pago se hace directo al conductor, fuera de la app',

                trailing: Text(
                  'Cambiar',

                  style: text.labelLarge?.copyWith(color: AppColors.action),
                ),

                onTap: () async {
                  final method = await _pickPayment(context, home.payment);

                  if (method != null) homeController.setPayment(method);
                },
              ),
            ],
          ),

          const _Section('Actividad'),

          _Group(
            children: [
              _Tile(
                icon: Icons.receipt_long_outlined,

                label: 'Historial',

                value: 'Mis viajes',

                trailing: const Icon(Icons.chevron_right),

                onTap: () => context.push('/pasajero/viajes'),
              ),

              _Tile(
                icon: Icons.lightbulb_outline,

                label: 'Ayúdanos a mejorar',

                value: 'Enviar una sugerencia',

                trailing: const Icon(Icons.chevron_right),

                onTap: () => context.push('/sugerencias'),
              ),
            ],
          ),

          const _Section('Preferencias del sistema'),

          _Group(
            children: [
              _Tile(
                icon: Icons.notifications_active_outlined,

                label: 'Notificaciones y alertas',

                value: 'Ofertas, llegada del conductor y SOS',

                trailing: const Icon(Icons.chevron_right),

                // Android and iOS manage the permission in their settings.
                onTap: () => ref
                    .read(locationServiceProvider)
                    .openSettings(LocationProblem.deniedForever),
              ),

              const _Tile(
                icon: Icons.translate,

                label: 'Idioma de la app',

                value: 'Español (Perú)',
              ),
            ],
          ),

          const _Section('Legal'),

          _Group(
            children: [
              for (final doc in LegalDoc.values)
                _Tile(
                  icon: doc == LegalDoc.terms
                      ? Icons.description_outlined
                      : Icons.privacy_tip_outlined,

                  label: doc.title,

                  value: 'Versión del 29 de setiembre de 2026',

                  trailing: const Icon(Icons.chevron_right),

                  onTap: () => context.push(doc.path),
                ),
            ],
          ),

          const SizedBox(height: 16),

          Material(
            color: AppColors.border.withValues(alpha: 0.5),

            borderRadius: BorderRadius.circular(16),

            child: Padding(
              padding: const EdgeInsets.all(14),

              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: AppColors.surface,

                    child: Icon(Icons.support_agent, color: AppColors.brand),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,

                      children: [
                        Text(
                          '¿Problemas con un viaje?',

                          style: text.titleMedium,
                        ),

                        Text('Soporte MotoYa', style: text.bodySmall),
                      ],
                    ),
                  ),

                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.surface,

                      foregroundColor: AppColors.text,

                      minimumSize: const Size(0, 44),
                    ),

                    onPressed: () => context.push('/soporte'),

                    child: const Text('Contactar'),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.text,

              side: const BorderSide(color: AppColors.border),

              backgroundColor: AppColors.surface,
            ),

            onPressed: () => confirmSignOut(context, ref),

            icon: const Icon(Icons.logout),

            label: const Text('Cerrar sesión'),
          ),

          const SizedBox(height: 8),

          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.sos),

            onPressed: () => confirmDeleteAccount(context, ref),

            child: const Text('Eliminar mi cuenta'),
          ),

          Text(
            ref
                .watch(appVersionProvider)
                .maybeWhen(
                  data: (version) => 'Versión $version · Huamanga, PE',
                  orElse: () => 'MotoYa · Huamanga, PE',
                ),

            style: text.bodySmall,

            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

Future<PaymentMethod?> _pickPayment(
  BuildContext context,

  PaymentMethod current,
) {
  return showModalBottomSheet<PaymentMethod>(
    context: context,

    showDragHandle: true,

    backgroundColor: AppColors.surface,

    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,

        children: [
          Text(
            'Método preferido',

            style: Theme.of(context).textTheme.titleLarge,
          ),

          const SizedBox(height: 8),

          for (final m in PaymentMethod.values)
            ListTile(
              leading: Icon(
                m == current
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,

                color: m == current ? AppColors.action : AppColors.textMuted,
              ),

              title: Text(m.label),

              onTap: () => Navigator.pop(context, m),
            ),

          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

class _DriverBanner extends StatelessWidget {
  const _DriverBanner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Material(
      color: AppColors.action,

      borderRadius: BorderRadius.circular(16),

      elevation: 2,

      child: InkWell(
        borderRadius: BorderRadius.circular(16),

        onTap: onTap,

        child: Padding(
          padding: const EdgeInsets.all(14),

          child: Row(
            children: [
              Container(
                width: 48,

                height: 48,

                decoration: BoxDecoration(
                  color: AppColors.surface.withValues(alpha: 0.18),

                  borderRadius: BorderRadius.circular(12),
                ),

                child: const Icon(Icons.two_wheeler, color: AppColors.surface),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Cambiar a modo conductor',

                            style: text.titleMedium?.copyWith(
                              color: AppColors.surface,
                            ),
                          ),
                        ),

                        const SizedBox(width: 6),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,

                            vertical: 2,
                          ),

                          decoration: BoxDecoration(
                            color: AppColors.surface.withValues(alpha: 0.2),

                            borderRadius: BorderRadius.circular(6),
                          ),

                          child: Text(
                            'GANA HOY',

                            style: text.labelSmall?.copyWith(
                              color: AppColors.surface,
                            ),
                          ),
                        ),
                      ],
                    ),

                    Text(
                      'Acepta carreras y genera ingresos en Huamanga',

                      style: text.bodySmall?.copyWith(color: AppColors.surface),

                      maxLines: 2,
                    ),
                  ],
                ),
              ),

              const Icon(Icons.chevron_right, color: AppColors.surface),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.color});

  final String value;

  final String label;

  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),

      decoration: BoxDecoration(
        color: AppColors.surface,

        borderRadius: BorderRadius.circular(14),
      ),

      child: Column(
        children: [
          FittedBox(
            child: Text(
              value,

              style: text.headlineSmall?.copyWith(color: color),
            ),
          ),

          const SizedBox(height: 2),

          Text(label, style: text.bodySmall, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),

    child: Text(
      title.toUpperCase(),

      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: AppColors.textMuted, letterSpacing: 1),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,

    borderRadius: BorderRadius.circular(16),

    clipBehavior: Clip.antiAlias,

    child: Column(
      children: [
        for (final (i, child) in children.indexed) ...[
          if (i > 0) const Divider(height: 1, indent: 68),

          child,
        ],
      ],
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,

    required this.label,

    required this.value,

    this.iconColor = AppColors.text,

    this.detail,

    this.trailing,

    this.onTap,
  });

  final IconData icon;

  final Color iconColor;

  final String label;

  final String value;

  final String? detail;

  final Widget? trailing;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,

      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),

        child: Row(
          children: [
            Container(
              width: 40,

              height: 40,

              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,

                borderRadius: BorderRadius.circular(10),
              ),

              child: Icon(icon, color: iconColor, size: 22),
            ),

            const SizedBox(width: 14),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  Text(label, style: text.bodySmall),

                  Text(value, style: text.bodyLarge),

                  if (detail != null) Text(detail!, style: text.bodySmall),
                ],
              ),
            ),

            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color, this.icon});

  final String text;

  final Color color;

  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),

    decoration: BoxDecoration(
      color: AppColors.surfaceAlt,

      borderRadius: BorderRadius.circular(999),
    ),

    child: Row(
      mainAxisSize: MainAxisSize.min,

      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),

          const SizedBox(width: 4),
        ],

        Text(
          text,

          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
        ),
      ],
    ),
  );
}
