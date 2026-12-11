import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/onboarding/onboarding_controller.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/shared/format.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

/// RN-65: name and phone of whoever rides. Pops with the [OtherRider].
Future<OtherRider?> showRiderSheet(BuildContext context, OtherRider? initial) {
  return showModalBottomSheet<OtherRider>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) => _RiderForm(initial: initial),
  );
}

class _RiderForm extends ConsumerStatefulWidget {
  const _RiderForm({this.initial});

  final OtherRider? initial;

  @override
  ConsumerState<_RiderForm> createState() => _RiderFormState();
}

class _RiderFormState extends ConsumerState<_RiderForm> {
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _phone = TextEditingController(text: widget.initial?.phone);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _save() {
    final error = validateRider(
      _name.text,
      _phone.text,
      ownPhone: ref.read(onboardingProvider).phone,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(
      context,
      OtherRider(name: _name.text.trim(), phone: _phone.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('¿Quién viaja?', style: text.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'Cuando un conductor acepte, le envías por WhatsApp el conductor, '
            'la placa y el PIN. No enviamos SMS.',
            style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 30,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nombre',
              counterText: '',
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(9),
            ],
            decoration: InputDecoration(
              labelText: 'Celular',
              prefixText: '+51 ',
              errorText: _error,
            ),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: const Text('Listo')),
        ],
      ),
    );
  }
}

/// Row on the passenger home: asks "¿Es para otra persona?" or shows who
/// rides, with a way to change or remove it.
class RiderRow extends StatelessWidget {
  const RiderRow({
    super.key,
    required this.rider,
    required this.onEdit,
    required this.onRemove,
  });

  final OtherRider? rider;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final rider = this.rider;
    return Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: BoxDecoration(
          color: rider == null ? AppColors.surface : AppColors.actionSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: rider == null ? AppColors.border : AppColors.action,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onEdit,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
            child: Row(
              children: [
                Icon(
                  rider == null ? Icons.person_add_alt : Icons.person,
                  color: AppColors.action,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: rider == null
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(
                            '¿Es para otra persona?',
                            style: text.bodyLarge,
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Viaja ${rider.name}',
                              style: text.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '+51 ${formatPhone(rider.phone)}',
                              style: text.bodySmall,
                            ),
                          ],
                        ),
                ),
                if (rider == null)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(Icons.chevron_right),
                  )
                else
                  IconButton(
                    tooltip: 'Es para mí',
                    onPressed: onRemove,
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
