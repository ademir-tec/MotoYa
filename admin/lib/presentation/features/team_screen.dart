import 'package:motoya_admin/presentation/core/format.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/composition/core/session.dart';
import 'package:motoya_admin/domain/core/session.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// RF-S14: the team's accounts. The owner creates administrators,

/// agents and the accountant; an administrator creates agents (10.1).

class TeamScreen extends ConsumerWidget {
  const TeamScreen({super.key});

  static List<Role> creatableBy(Role role) => switch (role) {
    Role.owner => [Role.agent, Role.admin, Role.accountant],

    Role.admin => [Role.agent],

    _ => [],
  };

  Future<void> _create(BuildContext context, Role me) async {
    final created = await showDialog<Map<String, dynamic>>(
      context: context,

      builder: (_) => _CreateDialog(roles: creatableBy(me)),
    );

    if (created == null || !context.mounted) return;

    await showDialog<void>(
      context: context,

      builder: (context) => AlertDialog(
        title: const Text('Cuenta creada'),

        content: SizedBox(
          width: 480,

          child: Column(
            mainAxisSize: MainAxisSize.min,

            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              const Text(
                'Envía este enlace a la persona por un medio privado '
                '(WhatsApp o en persona). Con él elige su propia contraseña: '
                'nadie más la conoce, ni tú.',
              ),

              const SizedBox(height: 12),

              Container(
                padding: const EdgeInsets.all(12),

                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,

                  borderRadius: BorderRadius.circular(10),
                ),

                child: SelectableText(
                  created['passwordLink'] as String,

                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ),

        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(
                ClipboardData(text: created['passwordLink'] as String),
              );

              showMessage(context, 'Enlace copiado');
            },

            child: const Text('Copiar enlace'),
          ),

          FilledButton(
            onPressed: () => Navigator.pop(context),

            child: const Text('Listo'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggle(
    BuildContext context,

    String uid,

    String name,

    bool active,
  ) async {
    final confirmed = await askReasonAndCode(
      context,

      title: active ? 'Desactivar a $name' : 'Activar a $name',

      message: active
          ? 'Se cierran todas sus sesiones al instante.'
          : 'Podrá volver a ingresar con su contraseña.',

      confirm: active ? 'Desactivar' : 'Activar',

      danger: active,
    );

    if (confirmed == null || !context.mounted) return;

    await runAction(
      context,

      () => call('setStaffActive', {
        'uid': uid,

        'active': !active,

        'reason': confirmed.reason,

        'otp': confirmed.code,
      }),

      done: active ? '$name ya no puede ingresar' : '$name puede ingresar',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(staffProvider);

    final roles = creatableBy(me.role);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        PageHeader(
          title: 'Equipo',

          subtitle: 'Cuentas del panel. No hay registro abierto',

          actions: [
            if (roles.isNotEmpty)
              FilledButton.icon(
                onPressed: () => _create(context, me.role),

                icon: const Icon(Icons.person_add_alt, size: 18),

                label: const Text('Nueva cuenta'),
              ),
          ],
        ),

        Panel(
          padding: EdgeInsets.zero,

          child: StreamBuilder(
            stream: db.collection('staff').orderBy('name').snapshots(),

            builder: (context, snap) {
              final docs = snap.data?.docs;

              if (docs == null) return const LoadingBox();

              return RowTable(
                columns: const ['Persona', 'Rol', 'Estado', 'Desde', ''],

                flex: const [4, 2, 2, 2, 2],

                rows: [
                  for (final s in docs)
                    [
                      TwoLines(
                        s.data()['name'] as String? ?? '—',

                        s.data()['email'] as String? ?? '',
                      ),

                      Text(Role.parse(s.data()['role'])?.label ?? '—'),

                      Align(
                        alignment: Alignment.centerLeft,

                        child: s.data()['active'] == true
                            ? const StatusChip(
                                'Activa',

                                color: AppColors.positive,
                              )
                            : const StatusChip(
                                'Desactivada',

                                color: AppColors.muted,
                              ),
                      ),

                      Text(date(s.data()['createdAt'])),

                      Align(
                        alignment: Alignment.centerRight,

                        child:
                            s.id != me.uid &&
                                roles.contains(Role.parse(s.data()['role']))
                            ? TextButton(
                                onPressed: () => _toggle(
                                  context,

                                  s.id,

                                  s.data()['name'] as String? ?? '',

                                  s.data()['active'] == true,
                                ),

                                child: Text(
                                  s.data()['active'] == true
                                      ? 'Desactivar'
                                      : 'Activar',
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CreateDialog extends StatefulWidget {
  const _CreateDialog({required this.roles});

  final List<Role> roles;

  @override
  State<_CreateDialog> createState() => _CreateDialogState();
}

class _CreateDialogState extends State<_CreateDialog> {
  final _name = TextEditingController();

  final _email = TextEditingController();

  final _code = TextEditingController();

  late Role _role = widget.roles.first;

  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();

    _email.dispose();

    _code.dispose();

    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);

    final result = await runAction(
      context,

      () => call('createStaff', {
        'name': _name.text.trim(),

        'email': _email.text.trim(),

        'role': _role.name,

        'otp': _code.text,
      }),
    );

    if (!mounted) return;

    if (result != null) {
      Navigator.pop(context, result);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nueva cuenta del equipo'),

      content: SizedBox(
        width: 420,

        child: Column(
          mainAxisSize: MainAxisSize.min,

          children: [
            TextField(
              controller: _name,

              decoration: const InputDecoration(labelText: 'Nombre y apellido'),
            ),

            const SizedBox(height: 12),

            TextField(
              controller: _email,

              keyboardType: TextInputType.emailAddress,

              decoration: const InputDecoration(labelText: 'Correo'),
            ),

            const SizedBox(height: 12),

            DropdownButtonFormField<Role>(
              initialValue: _role,

              decoration: const InputDecoration(labelText: 'Rol'),

              items: [
                for (final r in widget.roles)
                  DropdownMenuItem(value: r, child: Text(r.label)),
              ],

              onChanged: (r) => setState(() => _role = r ?? _role),
            ),

            const SizedBox(height: 16),

            CodeField(controller: _code, onChanged: (_) => setState(() {})),
          ],
        ),
      ),

      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),

          child: const Text('Cancelar'),
        ),

        FilledButton(
          onPressed: _busy || _code.text.length != 6 ? null : _submit,

          child: const Text('Crear cuenta'),
        ),
      ],
    );
  }
}
