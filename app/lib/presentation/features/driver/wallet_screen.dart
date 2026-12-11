import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/driver/wallet.dart';
import 'package:motoya/domain/features/driver/wallet.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/shared/format.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/shared/widgets/back_arrow.dart';

/// RF-C09: the balance that only pays MotoYa's commissions, and every

/// top-up and commission behind it. Earnings are separate: passengers pay

/// the driver directly.

class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(driverAccountProvider);

    final text = Theme.of(context).textTheme;

    final inLaunch = account.inLaunchAt(DateTime.now());

    final low = !inLaunch && account.balance < DriverRules.lowBalance;

    return Scaffold(
      backgroundColor: AppColors.surfaceAlt,

      appBar: AppBar(
        leading: const BackArrow(fallback: '/conductor/recarga'),

        title: const Text('Saldo MotoYa'),
      ),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),

        children: [
          Container(
            padding: const EdgeInsets.all(16),

            decoration: BoxDecoration(
              color: AppColors.surface,

              borderRadius: BorderRadius.circular(16),
            ),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,

              children: [
                Text(
                  'SALDO DISPONIBLE',

                  style: text.labelMedium?.copyWith(
                    color: AppColors.textMuted,

                    letterSpacing: 0.5,
                  ),
                ),

                const SizedBox(height: 4),

                Text(formatSoles(account.balance), style: text.displaySmall),

                const SizedBox(height: 4),

                Text(
                  inLaunch
                      ? 'Solo paga la comisión de MotoYa. Mes de lanzamiento: '
                            'no se descuenta nada hasta el '
                            '${formatDayMonth(account.launchEndsAt!)}.'
                      : 'Solo paga la comisión de MotoYa: S/ 0.333 por km '
                            'de viaje. Lo que cobras a los pasajeros es '
                            'tuyo y no pasa por aquí.',

                  style: text.bodySmall,
                ),

                if (low) ...[
                  const SizedBox(height: 8),

                  Text(
                    'Saldo bajo: recarga para seguir recibiendo solicitudes.',

                    style: text.bodyMedium?.copyWith(
                      color: AppColors.action,

                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                FilledButton.icon(
                  onPressed: () => context.push('/conductor/recarga'),

                  icon: const Icon(Icons.add),

                  label: const Text('Recargar saldo'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          Text('Movimientos', style: text.titleMedium),

          const SizedBox(height: 8),

          if (account.movements.isEmpty)
            Text('Todavía no hay movimientos.', style: text.bodyMedium)
          else
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,

                borderRadius: BorderRadius.circular(16),
              ),

              child: Column(
                children: [
                  for (final (i, m) in account.movements.indexed) ...[
                    if (i > 0) const Divider(height: 1, indent: 64),

                    MovementTile(m),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class MovementTile extends StatelessWidget {
  const MovementTile(this.m, {super.key});

  final WalletMovement m;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final topUp = m.kind == MovementKind.topUp;

    final adjustment = m.kind == MovementKind.adjustment;

    final (status, statusColor) = switch (m.status) {
      MovementStatus.pending => ('En revisión', AppColors.action),

      MovementStatus.rejected => ('Rechazada', AppColors.sos),

      MovementStatus.done => (null, null),
    };

    final counts = m.status == MovementStatus.done;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: m.credit
            ? AppColors.positiveSoft
            : AppColors.actionSoft,

        child: Icon(
          topUp
              ? Icons.add_card
              : adjustment
              ? Icons.tune
              : Icons.two_wheeler,

          color: m.credit ? AppColors.positive : AppColors.action,

          size: 20,
        ),
      ),

      title: Text(
        topUp
            ? 'Recarga por ${m.method?.label ?? 'Yape'}'
            : adjustment
            ? 'Ajuste de soporte'
            : 'Comisión',
      ),

      subtitle: Text(
        [
          if (m.detail != null) m.detail!,

          if (topUp && m.operationCode != null) 'Operación ${m.operationCode}',

          formatDayTime(m.at),

          ?status,
        ].join(' · '),

        style: statusColor == null ? null : TextStyle(color: statusColor),
      ),

      trailing: Text(
        '${m.credit ? '+' : '−'} ${formatSoles(m.amount)}',

        style: text.titleSmall?.copyWith(
          color: !counts
              ? AppColors.textMuted
              : m.credit
              ? AppColors.positive
              : AppColors.text,

          decoration: m.status == MovementStatus.rejected
              ? TextDecoration.lineThrough
              : null,
        ),
      ),
    );
  }
}
