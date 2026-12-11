import 'package:motoya_admin/presentation/core/format.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/domain/features/users_screen.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/account_actions.dart';
import 'package:motoya_admin/presentation/shared/status.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// RF-S18: passengers, found by their alias.

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _search = TextEditingController();

  String _query = '';

  ModuleUsersScreenFilter _filter = ModuleUsersScreenFilter.all;

  @override
  void dispose() {
    _search.dispose();

    super.dispose();
  }

  PanelQuery<Map<String, dynamic>> get _results {
    final key = _query.trim().toLowerCase().replaceFirst('@', '');

    final users = db.collection('users');

    if (key.isEmpty) {
      final filtered = switch (_filter) {
        ModuleUsersScreenFilter.all => users,

        ModuleUsersScreenFilter.active => users.where(
          'status',
          isEqualTo: 'active',
        ),

        ModuleUsersScreenFilter.suspended =>
          users
              .where('status', isEqualTo: 'suspended')
              .where('permanent', isEqualTo: false),

        ModuleUsersScreenFilter.banned =>
          users
              .where('status', isEqualTo: 'suspended')
              .where('permanent', isEqualTo: true),
      };

      return filtered.orderBy('createdAt', descending: true).limit(100);
    }

    // Aliases starting with what was typed, whatever their status.

    return users
        .orderBy('usernameKey')
        .startAt([key])
        .endAt(['$key'])
        .limit(50);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        const PageHeader(
          title: 'Pasajeros',

          subtitle: 'Busca por @alias. El celular se muestra oculto',
        ),

        Wrap(
          spacing: 16,

          runSpacing: 12,

          crossAxisAlignment: WrapCrossAlignment.center,

          children: [
            SizedBox(
              width: 360,

              child: TextField(
                controller: _search,

                onChanged: (v) => setState(() => _query = v),

                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),

                  hintText: 'Buscar por @alias',
                ),
              ),
            ),

            if (_query.isEmpty)
              Tabs(
                values: ModuleUsersScreenFilter.values,

                selected: _filter,

                label: (f) => f.label,

                onChanged: (f) => setState(() => _filter = f),
              ),
          ],
        ),

        const SizedBox(height: 16),

        Panel(
          padding: EdgeInsets.zero,

          child: StreamBuilder(
            stream: _results.snapshots(),

            builder: (context, snap) {
              if (snap.hasError) {
                return Padding(
                  padding: const EdgeInsets.all(24),

                  child: Text('No se pudo cargar: ${snap.error}'),
                );
              }

              final docs = snap.data?.docs;

              if (docs == null) return const LoadingBox();

              return RowTable(
                columns: const [
                  'Pasajero',

                  'Celular',

                  'Advertencias',

                  'Estado',

                  'Desde',
                ],

                flex: const [3, 2, 2, 2, 2],

                empty: _query.isEmpty
                    ? 'Todavía no hay pasajeros'
                    : 'Ningún alias empieza así',

                onTap: (i) => context.go('/usuarios/${docs[i].id}'),

                rows: [
                  for (final u in docs)
                    [
                      TwoLines(
                        u.data()['name'] as String? ?? '—',

                        '@${u.data()['username'] ?? ''}',
                      ),

                      Text(u.data()['phoneMasked'] as String? ?? '—'),

                      Text('${u.data()['warnings'] ?? 0}'),

                      Align(
                        alignment: Alignment.centerLeft,

                        child: accountStatusChip(
                          u.data()['status'],

                          permanent: u.data()['permanent'] == true,
                        ),
                      ),

                      Text(date(u.data()['createdAt'])),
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

class UserDetailScreen extends StatelessWidget {
  const UserDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return StreamBuilder(
      stream: db.doc('users/$id').snapshots(),

      builder: (context, snap) {
        final doc = snap.data;

        if (doc == null) return const LoadingBox();

        final u = doc.data();

        if (u == null) return const Text('Esa cuenta no existe');

        final suspended = u['status'] == 'suspended';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,

          children: [
            Align(
              alignment: Alignment.centerLeft,

              child: TextButton.icon(
                onPressed: () => context.go('/usuarios'),

                icon: const Icon(Icons.arrow_back, size: 18),

                label: const Text('Pasajeros'),
              ),
            ),

            const SizedBox(height: 8),

            PageHeader(
              title: u['name'] as String? ?? 'Pasajero',

              subtitle: '@${u['username'] ?? ''}',

              actions: [
                accountStatusChip(
                  u['status'],

                  permanent: u['permanent'] == true,
                ),

                AccountStatusButton(uid: id, suspended: suspended),
              ],
            ),

            if (suspended)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),

                child: Container(
                  padding: const EdgeInsets.all(14),

                  decoration: BoxDecoration(
                    color: AppColors.sosSoft,

                    borderRadius: BorderRadius.circular(12),
                  ),

                  child: Text(
                    u['suspendedUntil'] == null
                        ? 'Suspensión permanente: ${u['suspensionReason'] ?? ''}'
                        : 'Suspendido hasta ${dateTime(u['suspendedUntil'])}: '
                              '${u['suspensionReason'] ?? ''}',
                  ),
                ),
              ),

            Row(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Expanded(
                  child: Panel(
                    title: 'Datos',

                    child: Column(
                      children: [
                        Fact('Nombre', u['name'] as String? ?? '—'),

                        Fact('Alias', '@${u['username'] ?? ''}'),

                        Fact('Celular', u['phoneMasked'] as String? ?? '—'),

                        Fact('Avatar', u['avatarId'] as String? ?? '—'),

                        Fact('Registrado', dateTime(u['createdAt'])),

                        Fact(
                          'Advertencias activas',

                          '${u['warnings'] ?? 0} (se borran a los 90 días)',
                        ),

                        Fact(
                          'Conductor',

                          u['driverApproved'] == true ? 'Aprobado' : 'No',
                        ),

                        RevealPhoneRow(uid: id),

                        if (u['driverApproved'] == true)
                          Align(
                            alignment: Alignment.centerLeft,

                            child: TextButton(
                              onPressed: () => context.go('/conductores/$id'),

                              child: const Text('Ver ficha de conductor'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 16),

                Expanded(
                  child: Panel(
                    title: 'Sanciones',

                    child: StreamBuilder(
                      stream: db
                          .collection('sanctions')
                          .where('uid', isEqualTo: id)
                          .orderBy('at', descending: true)
                          .limit(20)
                          .snapshots(),

                      builder: (context, snap) {
                        final docs = snap.data?.docs;

                        if (docs == null) return const LoadingBox(height: 60);

                        if (docs.isEmpty) {
                          return Text(
                            'Sin sanciones',

                            style: text.bodyMedium?.copyWith(
                              color: AppColors.muted,
                            ),
                          );
                        }

                        return Column(
                          children: [
                            for (final s in docs)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),

                                child: TwoLines(
                                  s.data()['kind'] == 'suspension'
                                      ? 'Suspensión ${s.data()['days'] == null ? 'permanente' : 'de ${s.data()['days']} días'}'
                                      : 'Reactivación',

                                  '${dateTime(s.data()['at'])} · ${s.data()['reason'] ?? ''}',
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
