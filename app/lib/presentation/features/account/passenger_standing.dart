import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/account/account_record_source.dart';
import 'package:motoya/composition/features/account/trip_history.dart';
import 'package:motoya/domain/features/account/passenger_standing.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

/// The server counts warnings (`sanctions`) and suspends the account

/// (`users/{uid}.status`); the demo reads them from this phone's trips.

class PassengerStandingController extends Notifier<PassengerStanding> {
  @override
  PassengerStanding build() {
    if (!ref.watch(accountRecordSourceProvider).enabled) {
      return PassengerStanding.fromTrips(
        ref.watch(tripHistoryProvider),

        DateTime.now(),
      );
    }

    final subscription = ref
        .watch(accountRecordSourceProvider)
        .standing()
        .listen((standing) => state = standing, onError: (Object _) {});

    ref.onDispose(subscription.cancel);

    return const PassengerStanding(activeWarnings: 0);
  }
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
