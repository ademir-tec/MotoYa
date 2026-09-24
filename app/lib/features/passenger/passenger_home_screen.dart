import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/models/avatar.dart';
import '../../shared/widgets/brand_logo.dart';
import '../fare/fare_rules.dart';
import '../onboarding/onboarding_controller.dart';
import 'huamanga_map.dart';
import 'passenger_home_controller.dart';
import 'place_picker_sheet.dart';

/// Passenger home: map, pickup and destination, fare offer and payment
/// method (RF-P03 to RF-P08).
class PassengerHomeScreen extends ConsumerWidget {
  const PassengerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(passengerHomeProvider);
    final avatarId = ref.watch(onboardingProvider.select((o) => o.avatarId));
    final nearby = s.nearbyDrivers
        .where((d) => d.distanceKmTo(s.pickup.point) <= searchRadiusKm)
        .toList();

    return Scaffold(
      // No text field lives on this screen (the place picker is a modal
      // sheet), so the layout should not shrink when a keyboard opens.
      resizeToAvoidBottomInset: false,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final mapHeight = constraints.maxHeight * 0.42;
          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: mapHeight + 24,
                child: HuamangaMap(
                  pickup: s.pickup.point,
                  destination: s.destination?.point,
                  route: s.route?.points ?? const [],
                  drivers: nearby,
                  radiusKm: searchRadiusKm,
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const BrandLogo(size: 40),
                        const Spacer(),
                        Material(
                          color: AppColors.surface,
                          shape: const CircleBorder(
                            side: BorderSide(color: AppColors.border),
                          ),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            // TODO: open the profile screen (RF-A02 to RF-A10).
                            onTap: () {},
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: AvatarCircle(
                                avatar: avatarById(avatarId),
                                size: 40,
                              ),
                            ),
                          ),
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
                child: Container(
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x0F000000),
                        blurRadius: 16,
                        offset: Offset(0, -4),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: _Sheet(state: s, nearbyCount: nearby.length),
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

class _Sheet extends ConsumerWidget {
  const _Sheet({required this.state, required this.nearbyCount});

  final PassengerHomeState state;
  final int nearbyCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = state;
    final controller = ref.read(passengerHomeProvider.notifier);
    final text = Theme.of(context).textTheme;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            children: [
              _RouteCard(
                pickup: s.pickup.name,
                destination: s.destination?.name,
                summary: s.route == null
                    ? null
                    : '${s.route!.distanceKm.toStringAsFixed(1)} km · ~${s.route!.minutes} min',
                onPickup: () async {
                  final place = await showPlacePicker(
                    context,
                    title: '¿Dónde te recogemos?',
                  );
                  if (place != null) controller.setPickup(place);
                },
                onDestination: () async {
                  final place = await showPlacePicker(
                    context,
                    title: '¿A dónde vas?',
                    excludeId: s.pickup.id,
                  );
                  if (place != null) controller.setDestination(place);
                },
              ),
              const SizedBox(height: 20),
              if (s.loadingRoute)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (s.offer != null)
                _FareSelector(state: s, onChange: controller.changeOffer)
              else
                Text(
                  'Elige tu destino para ver la tarifa recomendada.',
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
                ),
              const SizedBox(height: 20),
              Text(
                'Pagas directo al conductor',
                style: text.labelMedium?.copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final m in PaymentMethod.values) ...[
                    if (m != PaymentMethod.values.first)
                      const SizedBox(width: 8),
                    Expanded(
                      child: _PaymentChip(
                        label: m.label,
                        selected: s.payment == m,
                        onTap: () => controller.setPayment(m),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column(
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.two_wheeler),
                label: Text(
                  s.offer == null
                      ? 'Buscar moto'
                      : 'Buscar moto por ${formatSoles(s.offer!)}',
                ),
                onPressed: s.canSearch
                    ? () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'La búsqueda de conductores llega en el siguiente paso',
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 8),
              Text(
                nearbyCount == 0
                    ? 'No hay motos cerca en este momento'
                    : '$nearbyCount ${nearbyCount == 1 ? 'moto libre' : 'motos libres'} a 1.5 km o menos',
                style: text.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({
    required this.pickup,
    required this.destination,
    required this.summary,
    required this.onPickup,
    required this.onDestination,
  });

  final String pickup;
  final String? destination;
  final String? summary;
  final VoidCallback onPickup;
  final VoidCallback onDestination;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget row(
      IconData icon,
      Color color,
      String label,
      String? value,
      String placeholder,
      VoidCallback onTap,
    ) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: text.bodySmall),
                    Text(
                      value ?? placeholder,
                      style: text.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: value == null
                            ? AppColors.textMuted
                            : AppColors.text,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.textMuted),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          row(
            Icons.radio_button_checked,
            AppColors.positive,
            'Punto de recojo',
            pickup,
            '',
            onPickup,
          ),
          const Divider(indent: 32),
          row(
            Icons.place,
            AppColors.action,
            'Destino',
            destination,
            '¿A dónde vas?',
            onDestination,
          ),
          if (summary != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  summary!,
                  style: text.labelMedium?.copyWith(color: AppColors.textMuted),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FareSelector extends StatelessWidget {
  const _FareSelector({required this.state, required this.onChange});

  final PassengerHomeState state;
  final ValueChanged<double> onChange;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final offer = state.offer!;
    final recommended = state.recommended!;
    final bounds = FareRules.bounds(recommended);
    final diff = offer - recommended;

    final (String hint, Color color) = diff.abs() < 0.05
        ? ('tarifa recomendada', AppColors.positive)
        : diff < 0
        ? ('menos conductores aceptarán', AppColors.sos)
        : ('encontrarás moto más rápido', AppColors.action);

    Widget stepButton(
      IconData icon,
      String tooltip,
      double delta,
      bool enabled,
    ) => IconButton.filledTonal(
      tooltip: tooltip,
      iconSize: 28,
      style: IconButton.styleFrom(
        fixedSize: const Size(52, 52),
        backgroundColor: AppColors.surfaceAlt,
        foregroundColor: AppColors.text,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      onPressed: enabled ? () => onChange(delta) : null,
      icon: Icon(icon),
    );

    return Column(
      children: [
        Text(
          'TU OFERTA',
          style: text.labelMedium?.copyWith(
            color: AppColors.textMuted,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            stepButton(
              Icons.remove,
              'Bajar 50 céntimos',
              -FareRules.step,
              offer - FareRules.step >= bounds.min - 1e-9,
            ),
            const SizedBox(width: 20),
            Text(
              formatSoles(offer),
              style: text.displaySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 20),
            stepButton(
              Icons.add,
              'Subir 50 céntimos',
              FareRules.step,
              offer + FareRules.step <= bounds.max + 1e-9,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color),
          ),
          child: Text(hint, style: text.labelMedium?.copyWith(color: color)),
        ),
        if (state.isNight) ...[
          const SizedBox(height: 8),
          Text('Incluye S/ 2.00 de tarifa nocturna', style: text.bodySmall),
        ],
      ],
    );
  }
}

class _PaymentChip extends StatelessWidget {
  const _PaymentChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          height: 48,
          decoration: BoxDecoration(
            color: selected ? AppColors.actionSoft : AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.action : AppColors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Center(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: selected ? AppColors.action : AppColors.text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
