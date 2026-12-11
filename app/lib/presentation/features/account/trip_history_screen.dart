import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/account/trip_history.dart';
import 'package:motoya/domain/features/account/trip_history.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/shared/format.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

/// RF-P18: the passenger's past trips, newest first.
class TripHistoryScreen extends ConsumerWidget {
  const TripHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(tripHistoryProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Mis viajes')),
      body: trips.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'Aún no tienes viajes. Cuando termines uno, aparecerá aquí.',
                  textAlign: TextAlign.center,
                  style: text.bodyLarge?.copyWith(color: AppColors.textMuted),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: trips.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) => _TripCard(trips[i]),
            ),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard(this.trip);

  final TripRecord trip;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final completed = trip.outcome == TripOutcome.completed;
    final amountLabel = switch (trip.outcome) {
      TripOutcome.completed =>
        '${formatSoles(trip.amount)} · ${trip.payment.label}',
      _ => 'Sin cobro',
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(formatDayTime(trip.at), style: text.bodySmall),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: completed
                      ? AppColors.positiveSoft
                      : AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  trip.outcome.label,
                  style: text.labelMedium?.copyWith(
                    color: completed ? AppColors.positive : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${trip.pickupName} → ${trip.destinationName}',
            style: text.titleMedium,
          ),
          const SizedBox(height: 2),
          Text('${trip.driverName} · ${trip.plate}', style: text.bodySmall),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  amountLabel,
                  style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (trip.stars case final stars?)
                Text(
                  '★' * stars + '☆' * (5 - stars),
                  style: text.bodyMedium?.copyWith(color: AppColors.action),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
