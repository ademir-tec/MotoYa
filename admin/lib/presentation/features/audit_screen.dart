import 'package:motoya_admin/presentation/core/format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/composition/core/session.dart';
import 'package:motoya_admin/domain/core/session.dart';
import 'package:motoya_admin/domain/features/audit_screen.dart';
import 'package:motoya_admin/domain/shared/status.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// Section 10.4: who did what, when, with the reason. Nobody edits it.

/// The owner sees everything; an administrator, what the agents did.

class AuditScreen extends ConsumerStatefulWidget {
  const AuditScreen({super.key});

  @override
  ConsumerState<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends ConsumerState<AuditScreen> {
  bool _onlyData = false;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffProvider);

    PanelQuery<Map<String, dynamic>> query = db.collection('audit');

    if (me.role == Role.admin) {
      query = query.where('actorRole', isEqualTo: 'agent');
    }

    if (_onlyData) {
      query = query.where('action', whereIn: moduleAuditScreenDataAccess);
    }

    query = query.orderBy('at', descending: true);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        PageHeader(
          title: 'Historial',

          subtitle: me.role == Role.owner
              ? 'Todo lo que hizo el equipo. Nadie puede editarlo ni borrarlo'
              : 'Lo que hicieron los agentes',
        ),

        Tabs(
          values: const [false, true],

          selected: _onlyData,

          label: (d) => d ? 'Accesos a datos personales' : 'Todo',

          onChanged: (d) => setState(() => _onlyData = d),
        ),

        const SizedBox(height: 16),

        Panel(
          padding: EdgeInsets.zero,

          child: StreamBuilder(
            stream: query.limit(200).snapshots(),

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
                  'Cuándo',

                  'Quién',

                  'Qué hizo',

                  'Sobre',

                  'Motivo',
                ],

                flex: const [2, 2, 3, 2, 4],

                empty: 'Todavía no hay acciones',

                rows: [
                  for (final a in docs)
                    [
                      Text(dateTime(a.data()['at'])),

                      TwoLines(
                        a.data()['actorName'] as String? ?? '—',

                        Role.parse(a.data()['actorRole'])?.label ?? '',
                      ),

                      Text(
                        auditActions[a.data()['action']] ??
                            a.data()['action'] as String? ??
                            '—',
                      ),

                      Text(
                        '${_targets[a.data()['targetType']] ?? ''} '
                        '${_short(a.data()['targetId'])}',

                        style: const TextStyle(color: AppColors.muted),
                      ),

                      Text(
                        a.data()['reason'] as String? ?? '—',

                        maxLines: 2,

                        overflow: TextOverflow.ellipsis,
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

  static const _targets = {
    'driver': 'Conductor',

    'account': 'Cuenta',

    'topUp': 'Recarga',

    'staff': 'Equipo',

    'config': 'Tarifas',

    'sos': 'SOS',

    'complaint': 'Reclamo',

    'expense': 'Gasto',
  };

  static String _short(Object? id) {
    final s = id?.toString() ?? '';

    return s.length > 8 ? '${s.substring(0, 8)}…' : s;
  }
}
