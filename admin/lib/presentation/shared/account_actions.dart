import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/composition/core/session.dart';
import 'package:motoya_admin/domain/core/session.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// Suspend or reactivate a passenger or a driver (RF-S07). The days

/// offered follow the role's limit (3.4); the server checks it again.

class AccountStatusButton extends ConsumerWidget {
  const AccountStatusButton({
    super.key,

    required this.uid,

    required this.suspended,
  });

  final String uid;

  final bool suspended;

  static List<int?> daysFor(Role role) => switch (role) {
    Role.agent => [1, 3],

    Role.admin => [1, 3, 7, 15, 30],

    Role.owner => [1, 3, 7, 15, 30, null],

    Role.accountant => [],
  };

  Future<void> _suspend(BuildContext context, Role role) async {
    final options = daysFor(role);

    int? days = options.first;

    final reason = await askReason(
      context,

      title: 'Suspender la cuenta',

      message:
          'No podrá pedir viajes ni conectarse como conductor mientras dure. '
          'Verá el motivo y puede apelar (RN-44).',

      confirm: 'Suspender',

      danger: true,

      extra: StatefulBuilder(
        builder: (context, setState) => Padding(
          padding: const EdgeInsets.only(bottom: 12),

          child: Wrap(
            spacing: 6,

            children: [
              for (final d in options)
                ChoiceChip(
                  label: Text(d == null ? 'Permanente' : '$d días'),

                  selected: days == d,

                  onSelected: (_) => setState(() => days = d),
                ),
            ],
          ),
        ),
      ),
    );

    if (reason == null || !context.mounted) return;

    // A ban (no end date) asks the authenticator code again (10.1).

    String? code;

    if (days == null) {
      code = await askCode(
        context,

        title: 'Confirmar el baneo',

        message: 'Es una suspensión sin fecha de fin.',

        confirm: 'Banear',
      );

      if (code == null || !context.mounted) return;
    }

    await runAction(
      context,

      () => call('setAccountStatus', {
        'uid': uid,

        'status': 'suspended',

        'days': days,

        'reason': reason,

        'otp': ?code,
      }),

      done: days == null ? 'Cuenta baneada' : 'Cuenta suspendida',
    );
  }

  Future<void> _reactivate(BuildContext context) async {
    final reason = await askReason(
      context,

      title: 'Reactivar la cuenta',

      confirm: 'Reactivar',
    );

    if (reason == null || !context.mounted) return;

    await runAction(
      context,

      () => call('setAccountStatus', {
        'uid': uid,

        'status': 'active',

        'reason': reason,
      }),

      done: 'Cuenta reactivada',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(staffProvider).role;

    if (suspended) {
      return OutlinedButton(
        onPressed: () => _reactivate(context),

        child: const Text('Reactivar'),
      );
    }

    return OutlinedButton(
      style: OutlinedButton.styleFrom(foregroundColor: AppColors.sos),

      onPressed: () => _suspend(context, role),

      child: const Text('Suspender'),
    );
  }
}

/// The phone shows hidden; the full number needs a reason and is

/// recorded (section 10.2).

class RevealPhoneRow extends StatefulWidget {
  const RevealPhoneRow({super.key, required this.uid});

  final String uid;

  @override
  State<RevealPhoneRow> createState() => _RevealPhoneRowState();
}

class _RevealPhoneRowState extends State<RevealPhoneRow> {
  String? _phone;

  Future<void> _reveal() async {
    final reason = await askReason(
      context,

      title: 'Ver el celular completo',

      message: 'Solo para atender un caso abierto. Queda en el historial.',

      confirm: 'Ver número',
    );

    if (reason == null || !mounted) return;

    final result = await runAction(
      context,

      () => call('revealPhone', {'uid': widget.uid, 'reason': reason}),
    );

    if (result != null && mounted) {
      setState(() => _phone = result['phone'] as String?);
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = _phone;

    if (phone != null) return Fact('Celular completo', phone);

    return Align(
      alignment: Alignment.centerLeft,

      child: TextButton.icon(
        onPressed: _reveal,

        icon: const Icon(Icons.visibility_outlined, size: 18),

        label: const Text('Ver celular completo'),
      ),
    );
  }
}

/// A driver's full DNI and phone (10.2). The server records who looked,

/// when and why; an agent sees them only while reviewing the registration.

class RevealIdentityRow extends StatefulWidget {
  const RevealIdentityRow({super.key, required this.driverId});

  final String driverId;

  @override
  State<RevealIdentityRow> createState() => _RevealIdentityRowState();
}

class _RevealIdentityRowState extends State<RevealIdentityRow> {
  Map<String, dynamic>? _identity;

  Future<void> _reveal() async {
    final reason = await askReason(
      context,

      title: 'Ver DNI y celular completos',

      message:
          'Queda en el historial con tu nombre, la fecha, la hora y el '
          'motivo.',

      confirm: 'Ver datos',
    );

    if (reason == null || !mounted) return;

    final result = await runAction(
      context,

      () => call('revealDriverIdentity', {
        'driverId': widget.driverId,

        'reason': reason,
      }),
    );

    if (result != null && mounted) setState(() => _identity = result);
  }

  @override
  Widget build(BuildContext context) {
    final identity = _identity;

    if (identity != null) {
      return Container(
        margin: const EdgeInsets.only(top: 8),

        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),

        decoration: BoxDecoration(
          color: AppColors.notice,

          borderRadius: BorderRadius.circular(10),
        ),

        child: Column(
          children: [
            Fact('DNI completo', identity['dni'] as String? ?? 'No registrado'),

            Fact(
              'Celular completo',

              identity['phone'] as String? ?? 'No registrado',
            ),
          ],
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,

      child: TextButton.icon(
        onPressed: _reveal,

        icon: const Icon(Icons.visibility_outlined, size: 18),

        label: const Text('Ver DNI y celular completos'),
      ),
    );
  }
}
