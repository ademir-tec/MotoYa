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
      if (outcome != AnswerOutcome.chosen || s.answered == null) return;
      ref
          .read(driverTripProvider.notifier)
          .start(
            DriverTripStart(request: s.answered!, price: s.sentPrice!),
            s.position ?? fakeDriverPosition,
          );
      context.go('/conductor/viaje');
    });

    final s = ref.watch(driverHomeProvider);
    final controller = ref.read(driverHomeProvider.notifier);
    final me = s.position ?? fakeDriverPosition;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: LayoutBuilder(
        builder: (context, constraints) {
          // With requests on screen the map shrinks, so the cards and
          // their "Aceptar" fit without scrolling.
          final busy = s.online && s.requests.isNotEmpty;
          final mapHeight = constraints.maxHeight * (busy ? 0.24 : 0.38);
          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: mapHeight + 24,
                // Only the driver and the search area: routes are drawn once
                // a request is accepted, which keeps the map light.
                child: HuamangaMap(
                  pickup: me,
                  showPickup: false,
                  mover: me,
                  radiusKm: s.online ? 1.5 : null,
                  frame: [me],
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
                        else
                          _Requests(state: s),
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

/// The open requests, several at once so none is lost while the driver
/// reads another (RF-C07). Routes are drawn only after accepting.
class _Requests extends ConsumerWidget {
  const _Requests({required this.state});

  final DriverHomeState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final notice = state.notice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notice != null) ...[
          GestureDetector(
            onTap: ref.read(driverHomeProvider.notifier).dismissNotice,
            child: _Notice(text: notice),
          ),
          const SizedBox(height: 12),
        ],
        if (state.requests.isEmpty)
          const _Waiting()
        else ...[
          Text(
            state.requests.length == 1
                ? '1 solicitud cerca'
                : '${state.requests.length} solicitudes cerca',
            style: text.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final r in state.requests) ...[
            _RequestCard(state: state, request: r),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

/// One request: from where to where, km, price, passenger and the
/// estimated commission (RF-C07), with "Aceptar".
class _RequestCard extends ConsumerWidget {
  const _RequestCard({required this.state, required this.request});

  final DriverHomeState state;
  final IncomingRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final controller = ref.read(driverHomeProvider.notifier);
    final r = request;
    final mine = state.answered?.id == r.id;
    final countering = state.counterFor == r.id;
    final gone = state.closed.contains(r.id);
    final busy = gone || (state.waitingAnswer && !mine);

    final Widget actions;
    if (gone) {
      actions = Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'Ya no está disponible',
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
      );
    } else if (mine) {
      actions = _Notice(
        busy: state.outcome == null,
        text: state.outcome == AnswerOutcome.chosen
            ? '¡${r.passengerName} te eligió! Abriendo el viaje…'
            : 'Enviaste ${formatSoles(state.sentPrice!)}. Esperando que '
                  '${r.passengerName} elija…',
      );
    } else if (countering) {
      final canLower =
          state.counter - DriverRules.counterStep >= state.minCounter - 1e-9;
      final canRaise =
          state.counter + DriverRules.counterStep <= state.maxCounter + 1e-9;
      actions = Row(
        children: [
          IconButton.outlined(
            tooltip: 'Bajar 50 céntimos',
            onPressed: canLower
                ? () => controller.changeCounter(-DriverRules.counterStep)
                : null,
            icon: const Icon(Icons.remove),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: FilledButton(
              onPressed: controller.sendCounter,
              child: Text('Ofrecer ${formatSoles(state.counter)}'),
            ),
          ),
          const SizedBox(width: 6),
          IconButton.outlined(
            tooltip: 'Subir 50 céntimos',
            onPressed: canRaise
                ? () => controller.changeCounter(DriverRules.counterStep)
                : null,
            icon: const Icon(Icons.add),
          ),
          IconButton(
            tooltip: 'Cancelar contraoferta',
            onPressed: controller.closeCounter,
            icon: const Icon(Icons.close),
          ),
        ],
      );
    } else {
      actions = Row(
        children: [
          Expanded(
            child: FilledButton(
              onPressed: busy ? null : () => controller.accept(r),
              child: Text('Aceptar ${formatSoles(r.offer)}'),
            ),
          ),
          const SizedBox(width: 4),
          TextButton(
            onPressed: busy ? null : () => controller.openCounter(r),
            child: const Text('Pedir más'),
          ),
          IconButton(
            tooltip: 'Dejar pasar',
            onPressed: busy ? null : () => controller.skip(r),
            icon: const Icon(Icons.close, color: AppColors.textMuted),
          ),
        ],
      );
    }

    final commission = state.inLaunch
        ? 'Comisión S/ 0.00 (lanzamiento)'
        : 'Comisión aprox. ${formatSoles(state.commissionFor(r))}';

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: gone ? 0.35 : (busy ? 0.5 : 1),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: mine ? AppColors.action : AppColors.border,
            width: mine ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: r.passengerName,
                          style: text.titleMedium,
                        ),
                        TextSpan(
                          text: '  ★ ${r.passengerRating}',
                          style: text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                Text(
                  formatSoles(r.offer),
                  style: text.titleLarge?.copyWith(
                    color: AppColors.action,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            _Stop(color: AppColors.positive, label: r.pickupName),
            _Stop(color: AppColors.action, label: r.destinationName),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${r.distanceKm.toStringAsFixed(1)} km · ${r.payment.label}'
                    ' · a ${r.kmToPickup.toStringAsFixed(1)} km de ti',
                    style: text.bodySmall,
                  ),
                ),
                Text(
                  commission,
                  style: text.labelSmall?.copyWith(color: AppColors.sos),
                ),
              ],
            ),
            const SizedBox(height: 8),
            actions,
          ],
        ),
      ),
    );
  }
}

class _Stop extends StatelessWidget {
  const _Stop({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Icon(Icons.circle, size: 10, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    ),
  );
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
