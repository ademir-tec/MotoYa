import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/format.dart';
import 'trip_history.dart';

/// RN-35 to RN-37: the passenger never owes money. Not showing up, or
/// cancelling while the driver waits at the pickup, is a warning. Each
/// warning is erased after [warningLifetime]; a third one while the
/// other two are still active suspends the account until support
/// reactivates it (RN-72).
const noShowWarnings = 2;
const warningLifetime = Duration(days: 90);

/// Trips that earn a warning.
bool earnsWarning(TripOutcome outcome) =>
    outcome == TripOutcome.noShow || outcome == TripOutcome.cancelledLate;

class PassengerStanding {
  const PassengerStanding({
    required this.activeWarnings,
    this.suspended = false,
    this.nextExpiry,
  });

  /// From trips, newest or oldest first, as seen on [now].
  factory PassengerStanding.fromTrips(
    Iterable<TripRecord> trips,
    DateTime now,
  ) {
    final strikes = [
      for (final t in trips)
        if (earnsWarning(t.outcome)) t.at,
    ]..sort();
    // Suspended once three strikes fit in one 90-day window; it stays
    // even after those warnings expire.
    var suspended = false;
    for (var i = noShowWarnings; i < strikes.length; i++) {
      if (strikes[i].difference(strikes[i - noShowWarnings]) <
          warningLifetime) {
        suspended = true;
      }
    }
    final active = strikes
        .where((at) => now.difference(at) < warningLifetime)
        .toList();
    return PassengerStanding(
      activeWarnings: active.length,
      suspended: suspended,
      nextExpiry: active.isEmpty ? null : active.first.add(warningLifetime),
    );
  }

  final int activeWarnings;
  final bool suspended;

  /// When the oldest active warning is erased.
  final DateTime? nextExpiry;
}

/// The server counts warnings and suspends the account; until Firebase is
/// connected it is read from this phone's trip history.
final passengerStandingProvider = Provider<PassengerStanding>(
  (ref) => PassengerStanding.fromTrips(
    ref.watch(tripHistoryProvider),
    DateTime.now(),
  ),
);

/// What the passenger reads after a warning: which one it was, or that
/// the account is suspended.
String warningMessage(PassengerStanding standing) => standing.suspended
    ? 'Llegaste a 3 advertencias en 90 días. Tu cuenta de pasajero quedó '
          'suspendida.'
    : 'Advertencia ${standing.activeWarnings} de $noShowWarnings. No se te '
          'cobra nada; cada advertencia se borra a los 90 días. Si llegas a 3, '
          'tu cuenta se suspende.';

/// For the profile: how many warnings are active and when one is erased.
String? warningSummary(PassengerStanding standing) {
  final next = standing.nextExpiry;
  if (standing.activeWarnings == 0 || next == null) return null;
  final count = standing.activeWarnings == 1
      ? 'Tienes 1 advertencia'
      : 'Tienes ${standing.activeWarnings} advertencias';
  return '$count por no presentarte o cancelar con el conductor esperando. '
      'La próxima se borra el ${formatDayMonth(next)}.';
}

/// Shown instead of the passenger home once the account is suspended.
class SuspendedView extends StatelessWidget {
  const SuspendedView({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              const Center(
                child: CircleAvatar(
                  radius: 36,
                  backgroundColor: Color(0x1FDC2626),
                  child: Icon(Icons.block, color: AppColors.sos, size: 36),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Tu cuenta está suspendida',
                style: text.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Tuviste 3 advertencias en 90 días por no presentarte o por '
                'cancelar con el conductor esperando. Por eso ya no puedes '
                'pedir motos. Si crees que es un error, escribe a soporte.',
                style: text.bodyLarge,
                textAlign: TextAlign.center,
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => context.push('/soporte'),
                child: const Text('Escribir a soporte'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
