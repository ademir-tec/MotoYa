import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/format.dart';
import '../fare/fare_rules.dart';
import '../passenger/huamanga_map.dart';
import '../passenger/passenger_home_controller.dart';
import '../ride/driver_summary.dart';
import '../places/location_service.dart';
import 'driver_home_controller.dart';
import 'driver_request_service.dart';
import 'driver_trip_controller.dart';
import 'driver_trip_service.dart';

/// Driver home: go online, see nearby requests, accept or counter
/// (RF-C06 to RF-C08, RF-C19).
class DriverHomeScreen extends ConsumerWidget {
  const DriverHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The passenger chose this driver: the trip starts with in-app
    // navigation to the pickup (RF-C12).
    ref.listen(driverHomeProvider.select((s) => s.outcome), (_, outcome) {
      final s = ref.read(driverHomeProvider);
      if (outcome != AnswerOutcome.chosen || s.request == null) return;
      ref
          .read(driverTripProvider.notifier)
          .start(
            DriverTripStart(request: s.request!, price: s.sentPrice!),
            s.position ?? fakeDriverPosition,
          );
      context.go('/conductor/viaje');
    });

    final s = ref.watch(driverHomeProvider);
    final controller = ref.read(driverHomeProvider.notifier);
    final request = s.request;
    final me = s.position ?? fakeDriverPosition;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final mapHeight = constraints.maxHeight * 0.38;
          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: mapHeight + 24,
                child: HuamangaMap(
                  pickup: request?.pickup ?? me,
                  showPickup: request != null,
                  destination: request?.destination,
                  route: request?.route ?? const [],
                  mover: me,
                  radiusKm: request == null && s.online ? 1.5 : null,
                  frame: request == null
                      ? [me]
                      : [me, request.pickup, request.destination],
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => context.push('/conductor/perfil'),
                            child: const _MeChip(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _OnlineSwitch(
                          online: s.online,
                          onChanged: (on) => on
                              ? connectDriver(context, ref)
                              : controller.setOnline(false),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: mapHeight,
                left: 0,
                right: 0,
                bottom: 0,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                    boxShadow: [
                      BoxShadow(color: Color(0x14000000), blurRadius: 16),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      children: [
                        _AccountBanner(state: s),
                        const SizedBox(height: 12),
                        if (!s.online)
                          _Offline(
                            state: s,
                            onConnect: () => connectDriver(context, ref),
                          )
                        else if (request == null)
                          const _Waiting()
                        else
                          _RequestCard(state: s, request: request),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MeChip extends StatelessWidget {
  const _MeChip();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8)],
      ),
      child: Row(
        children: [
          const DriverAvatar(driver: fakeMe, size: 36),
          const SizedBox(width: 8),
          // Both lines shrink with "…" so the chip never overflows next to
          // the online switch.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  fakeMe.firstName,
                  style: text.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${fakeMe.plate} · ${fakeMe.rank.label}',
                  style: text.bodySmall?.copyWith(
                    color: fakeMe.rank.foreground,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OnlineSwitch extends StatelessWidget {
  const _OnlineSwitch({required this.online, required this.onChanged});

  final bool online;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: online ? AppColors.positive : AppColors.surface,
      borderRadius: BorderRadius.circular(999),
      elevation: 2,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => onChanged(!online),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                online ? Icons.circle : Icons.circle_outlined,
                size: 14,
                color: online ? AppColors.surface : AppColors.textMuted,
              ),
              const SizedBox(width: 8),
              Text(
                online ? 'En línea' : 'Desconectado',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: online ? AppColors.surface : AppColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Launch month (RN-29) or balance (RN-13), always visible on top.
class _AccountBanner extends StatelessWidget {
  const _AccountBanner({required this.state});

  final DriverHomeState state;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final end = state.account.launchEndsAt;
    if (state.inLaunch && end != null) {
      final date = formatDayMonth(end);
      return _Banner(
        color: const Color(0xFFD7F0E8),
        border: AppColors.positive,
        child: Text(
          state.launchEndingSoon
              ? 'El mes sin comisión termina el $date. Recarga saldo para '
                    'seguir recibiendo solicitudes.'
              : 'Mes de lanzamiento: sin comisión hasta el $date',
          style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      );
    }
    final warn = state.lowBalance || state.needsTopUp;
    final pending = state.account.pendingTopUps;
    return GestureDetector(
      onTap: () => context.push('/conductor/saldo'),
      child: _Banner(
        color: warn ? AppColors.notice : AppColors.surfaceAlt,
        border: warn ? AppColors.noticeBorder : AppColors.border,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    state.needsTopUp
                        ? 'Recarga para recibir solicitudes'
                        : state.lowBalance
                        ? 'Saldo bajo'
                        : 'Tu saldo',
                    style: text.bodyMedium?.copyWith(
                      fontWeight: warn ? FontWeight.w600 : null,
                    ),
                  ),
                  Text(
                    formatSoles(state.account.balance),
                    style: text.titleMedium,
                  ),
                  if (pending.isNotEmpty)
                    Text(
                      'Recarga de ${formatSoles(pending.first.amount)} en '
                      'revisión',
                      style: text.bodySmall,
                    ),
                ],
              ),
            ),
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              onPressed: () => context.push('/conductor/recarga'),
              child: const Text('Recargar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.color,
    required this.border,
    required this.child,
  });

  final Color color;
  final Color border;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: border),
    ),
    child: child,
  );
}

class _Offline extends ConsumerWidget {
  const _Offline({required this.state, required this.onConnect});

  final DriverHomeState state;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final problem = state.locationProblem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Estás desconectado', style: text.headlineSmall),
        const SizedBox(height: 6),
        Text(
          'Conéctate para recibir solicitudes de pasajeros a 1.5 km o menos.',
          style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
        if (problem != null || state.outsideArea) ...[
          const SizedBox(height: 12),
          _Banner(
            color: AppColors.notice,
            border: AppColors.noticeBorder,
            child: Row(
              children: [
                const Icon(Icons.location_off, color: AppColors.action),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    problem == null
                        ? 'Estás fuera de la zona de servicio de Huamanga.'
                        : 'Para conectarte necesitamos tu ubicación. '
                              '${problem.message}.',
                    style: text.bodyMedium,
                  ),
                ),
                if (problem != null && problem != LocationProblem.denied)
                  TextButton(
                    onPressed: () =>
                        ref.read(locationServiceProvider).openSettings(problem),
                    child: const Text('Ajustes'),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.positive),
          onPressed: state.locating ? null : onConnect,
          icon: state.locating
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : const Icon(Icons.power_settings_new),
          label: Text(state.locating ? 'Buscando tu ubicación…' : 'Conectarme'),
        ),
      ],
    );
  }
}

/// RF-C24: before asking for the location, says what it is for, as
/// Google Play requires. Then goes online.
Future<void> connectDriver(BuildContext context, WidgetRef ref) async {
  final location = ref.read(locationServiceProvider);
  if (!await location.isGranted()) {
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.location_on, color: AppColors.action),
        title: const Text('Tu ubicación mientras estás en línea'),
        content: const Text(
          'MotoYa usa tu ubicación para enviarte solicitudes de pasajeros '
          'cercanos y mostrar tu moto en su mapa, también con la app '
          'minimizada o la pantalla apagada, mientras estés en línea. Al '
          'desconectarte deja de usarla.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ahora no'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
  }
  await ref.read(driverHomeProvider.notifier).setOnline(true);
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.positive,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Esperando solicitudes', style: text.titleLarge),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Te avisaremos cuando un pasajero a 1.5 km o menos pida una moto.',
          style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
      ],
    );
  }
}

class _RequestCard extends ConsumerWidget {
  const _RequestCard({required this.state, required this.request});

  final DriverHomeState state;
  final IncomingRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final controller = ref.read(driverHomeProvider.notifier);
    final r = request;
    final commission = state.commissionFor(r);
    final chosen = state.outcome == AnswerOutcome.chosen;

    final Widget action = switch ((state.sentPrice, state.outcome)) {
      (null, _) => _AnswerButtons(state: state, request: r),
      (final price?, null) => _Notice(
        busy: true,
        text:
            'Enviaste ${formatSoles(price)}. Esperando que '
            '${r.passengerName} elija…',
      ),
      (_, AnswerOutcome.chosen) => _Notice(
        text: '¡${r.passengerName} te eligió! Abriendo el viaje…',
      ),
      (_, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Notice(
            text:
                '${r.passengerName} eligió a otro conductor. Sigue en línea '
                'para la próxima solicitud.',
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: controller.dismissOutcome,
            child: const Text('Entendido'),
          ),
        ],
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                chosen ? 'Viaje asignado' : 'Nueva solicitud',
                style: text.titleLarge,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${r.kmToPickup.toStringAsFixed(1)} km · ${r.minutesToPickup} min',
                style: text.labelMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _Stop(color: AppColors.positive, label: r.pickupName),
        _Stop(color: AppColors.action, label: r.destinationName),
        const SizedBox(height: 8),
        _Row('Pasajero', '${r.passengerName} · ★ ${r.passengerRating}'),
        _Row(
          'Recorrido',
          '${r.distanceKm.toStringAsFixed(1)} km · ~${r.minutes} min',
        ),
        _Row('Pago', r.payment.label),
        _CommissionRow(
          full: DriverRules.commission(r.distanceKm),
          charged: commission,
          inLaunch: state.inLaunch,
        ),
        _Row(
          'Ganas',
          formatSoles((state.sentPrice ?? r.offer) - commission),
          strong: true,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                chosen ? 'Precio acordado' : 'Ofrece',
                style: text.bodyLarge,
              ),
            ),
            Text(
              formatSoles(chosen ? state.sentPrice! : r.offer),
              style: text.headlineMedium?.copyWith(color: AppColors.action),
            ),
          ],
        ),
        const SizedBox(height: 12),
        action,
      ],
    );
  }
}

class _AnswerButtons extends ConsumerWidget {
  const _AnswerButtons({required this.state, required this.request});

  final DriverHomeState state;
  final IncomingRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(driverHomeProvider.notifier);
    final text = Theme.of(context).textTheme;
    final canLower =
        state.counter - DriverRules.counterStep >= state.minCounter - 1e-9;
    final canRaise =
        state.counter + DriverRules.counterStep <= state.maxCounter + 1e-9;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: controller.accept,
          child: Text('Aceptar ${formatSoles(request.offer)}'),
        ),
        const SizedBox(height: 10),
        Text(
          'O pide más (hasta ${formatSoles(DriverRules.maxCounterExtra)}):',
          style: text.bodySmall,
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            IconButton.outlined(
              tooltip: 'Bajar 50 céntimos',
              onPressed: canLower
                  ? () => controller.changeCounter(-DriverRules.counterStep)
                  : null,
              icon: const Icon(Icons.remove),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: controller.sendCounter,
                child: Text('Ofrecer ${formatSoles(state.counter)}'),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: 'Subir 50 céntimos',
              onPressed: canRaise
                  ? () => controller.changeCounter(DriverRules.counterStep)
                  : null,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.textMuted),
          onPressed: controller.skip,
          child: const Text('Dejar pasar'),
        ),
      ],
    );
  }
}

class _Stop extends StatelessWidget {
  const _Stop({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Icon(Icons.circle, size: 12, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
        ),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.strong = false});

  final String label;
  final String value;

  /// What the driver takes home stands out in green.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(
            label,
            style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: strong
                  ? text.titleMedium?.copyWith(color: AppColors.positive)
                  : text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// RN-11: S/ 0.333 per km. In the launch month the would-be commission
/// shows crossed out, so drivers learn what is coming (RN-30).
class _CommissionRow extends StatelessWidget {
  const _CommissionRow({
    required this.full,
    required this.charged,
    required this.inLaunch,
  });

  final double full;
  final double charged;
  final bool inLaunch;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final strong = text.bodyMedium?.copyWith(fontWeight: FontWeight.w600);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(
            'Comisión MotoYa',
            style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: inLaunch
                    ? [
                        TextSpan(
                          text: formatSoles(full),
                          style: const TextStyle(
                            decoration: TextDecoration.lineThrough,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const TextSpan(text: '  S/ 0.00 (lanzamiento)'),
                      ]
                    : [
                        TextSpan(text: '− ${formatSoles(charged)}'),
                        TextSpan(text: ' de tu saldo', style: text.bodySmall),
                      ],
              ),
              textAlign: TextAlign.end,
              style: strong,
            ),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.busy = false});

  final String text;
  final bool busy;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.notice,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.noticeBorder),
    ),
    child: Row(
      children: [
        if (busy) ...[
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.action,
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    ),
  );
}
