import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/account/emergency_contacts.dart';
import 'package:motoya/domain/features/account/emergency_contacts.dart';
import 'package:motoya/domain/shared/format.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

/// RF-P19: up to three people alerted when the passenger presses SOS.
class EmergencyContactsScreen extends ConsumerStatefulWidget {
  const EmergencyContactsScreen({super.key});

  @override
  ConsumerState<EmergencyContactsScreen> createState() =>
      _EmergencyContactsScreenState();
}

class _EmergencyContactsScreenState
    extends ConsumerState<EmergencyContactsScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _add() {
    final error = ref
        .read(emergencyContactsProvider.notifier)
        .add(_name.text, _phone.text);
    setState(() => _error = error);
    if (error != null) return;
    _name.clear();
    _phone.clear();
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final contacts = ref.watch(emergencyContactsProvider);
    final text = Theme.of(context).textTheme;
    final full = contacts.length >= maxEmergencyContacts;

    return Scaffold(
      appBar: AppBar(title: const Text('Contactos de emergencia')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            'Si presionas SOS en un viaje, les enviamos un SMS con los datos '
            'del conductor, la placa y tu ubicación.',
            style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 16),
          for (final c in contacts)
            Card(
              elevation: 0,
              color: AppColors.surfaceAlt,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(c.name),
                subtitle: Text(formatPhone(c.phone)),
                trailing: IconButton(
                  tooltip: 'Quitar a ${c.name}',
                  icon: const Icon(Icons.close),
                  onPressed: () => ref
                      .read(emergencyContactsProvider.notifier)
                      .remove(c.phone),
                ),
              ),
            ),
          if (contacts.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.notice,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.noticeBorder),
              ),
              child: Text(
                'Aún no tienes contactos. Agrega al menos uno antes de tu '
                'primer viaje.',
                style: text.bodyMedium,
              ),
            ),
          const SizedBox(height: 20),
          if (full)
            Text(
              'Ya tienes $maxEmergencyContacts contactos. Quita uno para '
              'agregar otro.',
              style: text.bodyMedium,
            )
          else ...[
            Text('Agregar contacto', style: text.titleMedium),
            const SizedBox(height: 10),
            TextField(
              controller: _name,
              maxLength: 30,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nombre',
                hintText: 'Ej. Mamá',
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
              onSubmitted: (_) => _add(),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _add, child: const Text('Agregar')),
          ],
        ],
      ),
    );
  }
}
