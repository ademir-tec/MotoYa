import 'package:motoya/domain/demo_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/driver/registration/driver_application.dart';
import 'package:motoya/composition/runtime.dart';
import 'package:motoya/domain/features/driver/registration/driver_application.dart';
import 'package:motoya/domain/shared/format.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/shared/photo_picker.dart';
import 'package:motoya/presentation/shared/widgets/back_arrow.dart';

/// RF-C04 and RF-C05: where the registration is, and fixing what support
/// observed without starting over.
class RegistrationStatusScreen extends ConsumerStatefulWidget {
  const RegistrationStatusScreen({super.key});

  @override
  ConsumerState<RegistrationStatusScreen> createState() =>
      _RegistrationStatusScreenState();
}

class _RegistrationStatusScreenState
    extends ConsumerState<RegistrationStatusScreen> {
  /// Observed documents already replaced.
  final _fixed = <DocKind>{};
  var _sending = false;

  Future<void> _fix(DocKind kind) async {
    final bytes = await pickPhoto(
      context,
      ref,
      cameraOnly: kind == DocKind.selfie,
    );
    if (bytes == null) return;
    ref.read(driverApplicationProvider.notifier).setPhoto(kind, bytes);
    setState(() => _fixed.add(kind));
  }

  Future<void> _resend() async {
    setState(() => _sending = true);
    try {
      await ref
          .read(driverRegistrationServiceProvider)
          .resubmit(ref.read(driverApplicationProvider));
    } on RegistrationFailure catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      _fixed.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final status = ref.watch(registrationStatusProvider);
    final service = ref.watch(driverRegistrationServiceProvider);

    return Scaffold(
      appBar: AppBar(
        leading: const BackArrow(fallback: '/conductor/registro'),
        title: const Text('Mi registro'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (status == null) ...[
            Text('Aún no enviaste tu registro', style: text.headlineSmall),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/conductor/registro/formulario'),
              child: const Text('Empezar mi registro'),
            ),
          ] else ...[
            _Header(status: status),
            const SizedBox(height: 20),
            _Timeline(status: status),
            const SizedBox(height: 20),
            ...switch (status.state) {
              ReviewState.inReview => [
                Text(
                  'Soporte revisa los registros de 8:00 a 20:00. Te avisaremos '
                  'con una notificación cuando termine.',
                  style: text.bodyLarge,
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => context.go('/pasajero'),
                  child: const Text('Mientras tanto, usar como pasajero'),
                ),
              ],
              ReviewState.observed => [
                Text(
                  'Corrige lo que soporte te pide y vuelve a enviarlo. El '
                  'resto de tu registro ya está revisado.',
                  style: text.bodyLarge,
                ),
                const SizedBox(height: 12),
                for (final entry in status.notes.entries)
                  _ObservedTile(
                    kind: entry.key,
                    note: entry.value,
                    fixed: _fixed.contains(entry.key),
                    onFix: () => _fix(entry.key),
                  ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed:
                      _sending || !status.notes.keys.every(_fixed.contains)
                      ? null
                      : _resend,
                  child: const Text('Reenviar a revisión'),
                ),
              ],
              ReviewState.approved => [
                Text(
                  'Ya puedes conectarte y recibir solicitudes de pasajeros '
                  'cerca de ti.',
                  style: text.bodyLarge,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.go('/conductor'),
                  child: const Text('Empezar a trabajar'),
                ),
              ],
              ReviewState.rejected => [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.notice,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.noticeBorder),
                  ),
                  child: Text(
                    status.reason ?? 'Soporte no pudo aprobar tu registro.',
                    style: text.bodyLarge,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.push('/soporte'),
                  child: const Text('Escribir a soporte'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => context.go('/pasajero'),
                  child: const Text('Usar MotoYa como pasajero'),
                ),
              ],
            },
          ],
          if (demoMode &&
              service is DemoRegistrationControl &&
              status != null) ...[
            const SizedBox(height: 28),
            const Divider(),
            Text('Prueba: respuesta de soporte', style: text.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: (service as DemoRegistrationControl).debugApprove,
                  child: const Text('Aprobar'),
                ),
                OutlinedButton(
                  onPressed: (service as DemoRegistrationControl).debugObserve,
                  child: const Text('Observar SOAT'),
                ),
                OutlinedButton(
                  onPressed: (service as DemoRegistrationControl).debugReject,
                  child: const Text('Rechazar'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.status});

  final RegistrationStatus status;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final (icon, color, title) = switch (status.state) {
      ReviewState.inReview => (
        Icons.hourglass_top,
        AppColors.action,
        'Tu registro está en revisión',
      ),
      ReviewState.observed => (
        Icons.edit_note,
        AppColors.action,
        'Soporte te pide corregir algo',
      ),
      ReviewState.approved => (
        Icons.verified,
        AppColors.positive,
        '¡Bienvenido a MotoYa!',
      ),
      ReviewState.rejected => (
        Icons.block,
        AppColors.sos,
        'Tu registro no fue aprobado',
      ),
    };
    return Row(
      children: [
        CircleAvatar(
          radius: 28,
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(icon, color: color, size: 30),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.titleLarge),
              Text(
                'Enviado el ${formatDayTime(status.sentAt)}',
                style: text.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Sent → in review → approved, with the current step highlighted.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.status});

  final RegistrationStatus status;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final reviewed = status.state != ReviewState.inReview;
    final steps = [
      ('Enviado', true, false),
      (
        status.state == ReviewState.observed ? 'Observado' : 'En revisión',
        true,
        status.state == ReviewState.inReview ||
            status.state == ReviewState.observed,
      ),
      (
        status.state == ReviewState.rejected ? 'Rechazado' : 'Aprobado',
        reviewed && status.state != ReviewState.observed,
        false,
      ),
    ];
    return Row(
      children: [
        for (final (i, (label, done, current)) in steps.indexed) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 3,
                color: done ? AppColors.positive : AppColors.border,
              ),
            ),
          Column(
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: current
                    ? AppColors.action
                    : done
                    ? (status.state == ReviewState.rejected && i == 2
                          ? AppColors.sos
                          : AppColors.positive)
                    : AppColors.border,
                child: Icon(
                  current ? Icons.more_horiz : Icons.check,
                  size: 14,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Text(label, style: text.labelSmall),
            ],
          ),
        ],
      ],
    );
  }
}

class _ObservedTile extends StatelessWidget {
  const _ObservedTile({
    required this.kind,
    required this.note,
    required this.fixed,
    required this.onFix,
  });

  final DocKind kind;
  final String note;
  final bool fixed;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: fixed ? AppColors.positiveSoft : AppColors.notice,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: fixed ? AppColors.positive : AppColors.noticeBorder,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(kind.label, style: text.titleSmall),
                Text(fixed ? 'Foto nueva lista' : note, style: text.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: onFix,
            child: Text(fixed ? 'Cambiar' : 'Corregir'),
          ),
        ],
      ),
    );
  }
}
