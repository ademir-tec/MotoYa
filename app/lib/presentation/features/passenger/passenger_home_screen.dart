import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/core/trip_notices.dart';
import 'package:motoya/composition/features/account/passenger_standing.dart';
import 'package:motoya/composition/features/driver/driver_presence.dart';
import 'package:motoya/composition/features/onboarding/onboarding_controller.dart';
import 'package:motoya/composition/features/passenger/passenger_home_controller.dart';
import 'package:motoya/composition/features/ride/ride_search_controller.dart';
import 'package:motoya/composition/push_registration.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/passenger/map_markers.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/ride/ride_search_controller.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/account/passenger_standing.dart';
import 'package:motoya/presentation/features/fare/offer_stepper.dart';
import 'package:motoya/presentation/features/passenger/huamanga_map.dart';
import 'package:motoya/presentation/features/passenger/passenger_home_controller.dart';
import 'package:motoya/presentation/features/passenger/place_picker_sheet.dart';
import 'package:motoya/presentation/features/passenger/rider_sheet.dart';
import 'package:motoya/presentation/shared/models/avatar.dart';
import 'package:motoya/presentation/shared/widgets/brand_logo.dart';

/// Passenger home: map, pickup and destination, fare offer and payment

/// method (RF-P03 to RF-P08).

class PassengerHomeScreen extends ConsumerStatefulWidget {
  const PassengerHomeScreen({super.key});

  @override
  ConsumerState<PassengerHomeScreen> createState() =>
      _PassengerHomeScreenState();
}

class _PassengerHomeScreenState extends ConsumerState<PassengerHomeScreen> {
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback(
      (_) => ref.read(passengerHomeProvider.notifier).locateOnStart(),
    );
  }

  @override
  Widget build(BuildContext context) {
    // RN-35: the server blocks requests too; this explains why.

    if (ref.watch(passengerStandingProvider).suspended) {
      return const SuspendedView();
    }

    final s = ref.watch(passengerHomeProvider);

    final avatarId = ref.watch(onboardingProvider.select((o) => o.avatarId));

    // Simulated motorbikes plus drivers really online (RF-C06).

    final online = ref.watch(onlineDriversProvider);

    final nearby = [...s.nearbyDrivers, ...online]
        .where((d) => d.at.distanceKmTo(s.pickup.point) <= searchRadiusKm)
        .toList();

    return Scaffold(
      // No text field lives on this screen (the place picker is a modal

      // sheet), so the layout should not shrink when a keyboard opens.
      resizeToAvoidBottomInset: false,

      body: LayoutBuilder(
        builder: (context, constraints) {
          final mapHeight = constraints.maxHeight * 0.52;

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

                        Tooltip(
                          message: 'Mi perfil',

                          child: Material(
                            color: AppColors.surface,

                            shape: const CircleBorder(
                              side: BorderSide(color: AppColors.border),
                            ),

                            child: InkWell(
                              customBorder: const CircleBorder(),

                              onTap: () => context.push('/pasajero/perfil'),

                              child: Padding(
                                padding: const EdgeInsets.all(3),

                                child: AvatarCircle(
                                  avatar: avatarById(avatarId),

                                  size: 40,
                                ),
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
                pickup: s.pickup,

                pickupLocating: s.locatingPickup,

                destination: s.destination,

                summary: s.route == null
                    ? null
                    : '${s.route!.distanceKm.toStringAsFixed(1)} km · ~${s.route!.minutes} min',

                onPickup: () async {
                  final place = await showPlacePicker(
                    context,

                    title: '¿Dónde te recogemos?',

                    mapStart: s.pickup.point,

                    forPickup: true,

                    excludeId: s.destination?.id,
                  );

                  if (place != null) controller.setPickup(place);
                },

                onDestination: () async {
                  final place = await showPlacePicker(
                    context,

                    title: '¿A dónde vas?',

                    mapStart: (s.destination ?? s.pickup).point,

                    forPickup: false,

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
                OfferStepper(
                  offer: s.offer!,

                  recommended: s.recommended!,
                  bounds: s.offerBounds,

                  isNight: s.isNight,

                  onChange: controller.changeOffer,

                  onSet: controller.setOffer,
                )
              else
                Text(
                  s.routeFailure ??
                      (s.tooClose
                          ? 'Tu destino está a menos de 100 m del punto de recojo. '
                                'Elige otro destino.'
                          : 'Elige tu destino para ver la tarifa recomendada.'),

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

              const SizedBox(height: 16),

              RiderRow(
                rider: s.rider,

                onEdit: () async {
                  final rider = await showRiderSheet(context, s.rider);

                  if (rider != null) controller.setRider(rider);
                },

                onRemove: () => controller.setRider(null),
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
                    ? () {
                        // So "tu moto llegó" and "¡Llegaste!" reach the

                        // phone while the passenger uses other apps.

                        unawaited(prepareTripNotices(ref));

                        ref
                            .read(rideSearchProvider.notifier)
                            .start(
                              RideDraft(
                                pickupName: s.pickup.name,

                                destinationName: s.destination!.name,

                                pickupAddress: s.pickup.address,

                                destinationAddress: s.destination!.address,

                                pickup: s.pickup.point,

                                destination: s.destination!.point,

                                route: s.route!.points,

                                distanceKm: s.route!.distanceKm,

                                minutes: s.route!.minutes,

                                recommended: s.recommended!,
                                quote: s.route!.quote,

                                offer: s.offer!,

                                payment: s.payment,

                                rider: s.rider,
                              ),
                            );

                        context.go('/pasajero/buscando');
                      }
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

    required this.pickupLocating,

    required this.destination,

    required this.summary,

    required this.onPickup,

    required this.onDestination,
  });

  final Place pickup;

  /// The GPS gave the point; its street is still on the way.

  final bool pickupLocating;

  final Place? destination;

  final String? summary;

  final VoidCallback onPickup;

  final VoidCallback onDestination;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    Widget row(
      String iconAsset,

      String label,

      Place? place,

      String placeholder,

      VoidCallback onTap,
    ) {
      final value = place?.name;

      return InkWell(
        onTap: onTap,

        borderRadius: BorderRadius.circular(12),

        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),

          child: Row(
            children: [
              Image.asset(iconAsset, width: 26, height: 26),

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

                    // "Casa" and, smaller, where it is.
                    if (place != null && place.isSaved)
                      Text(
                        place.address,

                        style: text.bodySmall?.copyWith(
                          color: AppColors.textMuted,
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
            pinIconAsset,

            'Punto de recojo',

            pickupLocating ? null : pickup,

            'Buscando tu dirección…',

            onPickup,
          ),

          const Divider(indent: 32),

          row(
            pinIconAsset,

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

/// Asks for permission to show notices (Android 13 or later, only the

/// first time) and, with the server, registers this phone for them.

Future<void> prepareTripNotices(WidgetRef ref) async {
  await ref.read(tripNoticesProvider).askPermission();

  await ref.read(pushRegistrationProvider).register();
}
