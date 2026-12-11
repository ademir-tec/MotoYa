import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/driver/driver_home_controller.dart';
import 'package:motoya/composition/features/driver/driver_trip_controller.dart';
import 'package:motoya/composition/features/driver/my_driver.dart';
import 'package:motoya/composition/features/places/location_service.dart';
import 'package:motoya/domain/features/driver/driver_home_screen.dart';
import 'package:motoya/domain/features/driver/driver_request_service.dart';
import 'package:motoya/domain/features/driver/driver_trip_service.dart';
import 'package:motoya/domain/features/driver/my_driver.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/places/location_service.dart';
import 'package:motoya/domain/shared/format.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/driver/driver_home_controller.dart';
import 'package:motoya/presentation/features/passenger/huamanga_map.dart';
import 'package:motoya/presentation/features/ride/driver_summary.dart';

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
            DriverTripStart(
              request: s.answered!,

              price: s.sentPrice!,

              tripId: s.tripId ?? '',
            ),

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

          final mapHeight = constraints.maxHeight * (busy ? 0.34 : 0.44);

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
                        const SizedBox(width: 6),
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
                        if (s.inLaunch ||
                            s.lowBalance ||
                            s.needsTopUp ||
                            s.account.pendingTopUps.isNotEmpty) ...[
                          _AccountNotice(state: s),
                          const SizedBox(height: 8),
                        ],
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

class _MeChip extends ConsumerWidget {
  const _MeChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final me =
        ref.watch(myDriverProvider)?.summary ?? moduleDriverHomeScreenLoadingMe;
    final account = ref.watch(driverHomeProvider.select((s) => s.account));
    // Existing records store the DNI name in one field: given names, then surnames.
    final parts = me.name.trim().split(RegExp(r'\s+'));
    final surname = parts.length >= 3 ? parts[parts.length - 2] : parts.last;
    final name = parts.length > 1 ? '${parts.first} $surname' : parts.first;
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8)],
      ),
      child: Row(
        children: [
          DriverAvatar(driver: me, size: 28),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        style: text.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      me.rank.label,
                      style: text.bodySmall?.copyWith(
                        color: me.rank.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Text(
                  'Saldo: ${formatSoles(account.balance)}',
                  style: text.bodySmall,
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
    final label = online ? 'En línea' : 'Desconectado';
    final color = online ? AppColors.positive : AppColors.sos;
    return Tooltip(
      message: label,
      child: Semantics(
        toggled: online,
        button: true,
        child: Material(
          color: AppColors.surface,
          elevation: 2,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => onChanged(!online),
            child: SizedBox(
              width: 132,
              height: 48,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.power_settings_new, color: color, size: 24),
                    const SizedBox(width: 6),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: color,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Preserve account warnings without taking up the map header.
class _AccountNotice extends StatelessWidget {
  const _AccountNotice({required this.state});
  final DriverHomeState state;

  @override
  Widget build(BuildContext context) {
    final end = state.account.launchEndsAt;
    final pending = state.account.pendingTopUps;
    final text = state.inLaunch && end != null
        ? state.launchEndingSoon
              ? 'El mes sin comisión termina el ${formatDayMonth(end)}. Recarga saldo para seguir recibiendo solicitudes.'
              : 'Mes de lanzamiento: sin comisión hasta el ${formatDayMonth(end)}'
        : state.needsTopUp
        ? 'Recarga para recibir solicitudes desde tu perfil.'
        : state.lowBalance
        ? 'Saldo bajo. Puedes recargar desde tu perfil.'
        : pending.isNotEmpty
        ? 'Recarga de ${formatSoles(pending.first.amount)} en revisión'
        : '';
    return _Banner(
      color: state.inLaunch ? AppColors.positiveSoft : AppColors.notice,
      border: state.inLaunch ? AppColors.positive : AppColors.noticeBorder,
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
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

        Center(
          child: SizedBox(
            width: 96,
            height: 96,
            child: Tooltip(
              message: 'Conectarme',
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.positive,
                  shape: const CircleBorder(),
                  padding: const EdgeInsets.all(8),
                ),
                onPressed: state.locating ? null : onConnect,
                child: state.locating
                    ? Semantics(
                        label: 'Buscando tu ubicación',
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                      )
                    : const Icon(Icons.power_settings_new, size: 38),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// RF-C24: before asking for the location, says what it is for, as

/// Google Play requires. Then goes online.

Future<void> connectDriver(BuildContext context, WidgetRef ref) async {
  // RN-21: with an expired SOAT or licence there are no trips until the

  // new one is approved.

  final me = ref.read(myDriverProvider);

  final expired = me == null ? null : expiredDocument(me, DateTime.now());

  if (expired != null) {
    final renew = await showDialog<bool>(
      context: context,

      builder: (context) => AlertDialog(
        icon: const Icon(Icons.event_busy, color: AppColors.sos),

        title: Text(expired),

        content: Text(
          me!.changeInReview
              ? 'Ya enviaste el nuevo; podrás conectarte cuando soporte lo '
                    'apruebe.'
              : 'Envía el nuevo para volver a recibir solicitudes. Soporte lo '
                    'revisa y te avisa.',
        ),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),

            child: const Text('Ahora no'),
          ),

          if (!me.changeInReview)
            FilledButton(
              onPressed: () => Navigator.pop(context, true),

              child: const Text('Enviar el nuevo'),
            ),
        ],
      ),
    );

    if (renew == true && context.mounted) {
      await context.push('/conductor/cambios');
    }

    return;
  }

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

            const SizedBox(height: 8),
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
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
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
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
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
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),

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

            const SizedBox(height: 4),

            _Stop(color: AppColors.positive, label: r.pickupName),

            _Stop(color: AppColors.action, label: r.destinationName),

            const SizedBox(height: 4),

            Wrap(
              spacing: 8,
              runSpacing: 2,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  '${r.distanceKm.toStringAsFixed(1)} km · ${r.payment.label}'
                  ' · a ${r.kmToPickup.toStringAsFixed(1)} km de ti',
                  style: text.bodySmall,
                ),
                Text(
                  commission,
                  style: text.labelSmall?.copyWith(color: AppColors.sos),
                ),
              ],
            ),

            const SizedBox(height: 6),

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
