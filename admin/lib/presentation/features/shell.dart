import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya_admin/composition/core/session.dart';
import 'package:motoya_admin/composition/backend.dart' show useEmulators;
import 'package:motoya_admin/domain/core/session.dart';
import 'package:motoya_admin/presentation/core/session.dart';
import 'package:motoya_admin/presentation/core/theme.dart';

/// One entry of the side menu, shown only to the roles that use it.

class Section {
  const Section(this.path, this.label, this.icon, this.visible);

  final String path;

  final String label;

  final IconData icon;

  final bool Function(Role) visible;
}

final sections = [
  Section('/', 'Tablero', Icons.space_dashboard_outlined, (_) => true),

  Section('/conductores', 'Conductores', Icons.two_wheeler, (r) => r.supports),

  Section(
    '/recargas',

    'Recargas',

    Icons.account_balance_wallet_outlined,

    (r) => r.supports,
  ),

  Section('/usuarios', 'Pasajeros', Icons.people_outline, (r) => r.supports),

  Section('/sos', 'SOS y reclamos', Icons.sos_outlined, (r) => r.supports),

  Section('/resenas', 'Reseñas', Icons.star_outline_rounded, (r) => r.supports),

  Section(
    '/sugerencias',

    'Sugerencias',

    Icons.lightbulb_outline,

    (r) => r.manages,
  ),

  Section('/finanzas', 'Finanzas', Icons.insights_outlined, (r) => r.seesMoney),

  Section('/tarifas', 'Tarifas', Icons.tune, (r) => r != Role.accountant),

  Section('/equipo', 'Equipo', Icons.badge_outlined, (r) => r.manages),

  Section('/historial', 'Historial', Icons.history, (r) => r.manages),
];

/// The frame of every page: menu on the left, content on the right.

class Shell extends ConsumerWidget {
  const Shell({super.key, required this.location, required this.child});

  final String location;

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staff = ref.watch(staffProvider);

    final text = Theme.of(context).textTheme;

    final visible = sections.where((s) => s.visible(staff.role));

    bool selected(Section s) =>
        s.path == '/' ? location == '/' : location.startsWith(s.path);

    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 248,

            decoration: const BoxDecoration(
              color: AppColors.surface,

              border: Border(right: BorderSide(color: AppColors.border)),
            ),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,

              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 26),

                  child: Row(
                    children: [
                      Container(
                        width: 30,

                        height: 30,

                        decoration: BoxDecoration(
                          color: AppColors.brand,

                          borderRadius: BorderRadius.circular(8),
                        ),

                        child: const Icon(
                          Icons.two_wheeler,

                          color: Colors.white,

                          size: 18,
                        ),
                      ),

                      const SizedBox(width: 10),

                      Text(
                        'MotoYa',

                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,

                          color: AppColors.brand,
                        ),
                      ),

                      const SizedBox(width: 6),

                      Text(
                        'Panel',

                        style: text.titleMedium?.copyWith(
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),

                for (final s in visible)
                  _MenuItem(
                    section: s,

                    selected: selected(s),

                    onTap: () => context.go(s.path),
                  ),

                const Spacer(),

                if (useEmulators)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),

                    child: Text(
                      'Datos de prueba',

                      style: text.bodySmall?.copyWith(color: AppColors.action),
                    ),
                  ),

                const Divider(height: 24),

                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 8, 16),

                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 17,

                        backgroundColor: AppColors.surfaceAlt,

                        child: Text(
                          staff.name.isEmpty ? '?' : staff.name[0],

                          style: const TextStyle(
                            color: AppColors.text,

                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),

                      const SizedBox(width: 10),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,

                          children: [
                            Text(
                              staff.name,

                              overflow: TextOverflow.ellipsis,

                              style: text.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),

                            Text(
                              staff.role.label,

                              style: text.bodySmall?.copyWith(
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),

                      IconButton(
                        tooltip: 'Cerrar sesión',

                        onPressed: signOut,

                        icon: const Icon(Icons.logout, size: 20),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Expanded(child: child),
        ],
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.section,

    required this.selected,

    required this.onTap,
  });

  final Section section;

  final bool selected;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.text : AppColors.muted;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),

      child: Material(
        color: selected ? AppColors.surfaceAlt : Colors.transparent,

        borderRadius: BorderRadius.circular(10),

        child: InkWell(
          borderRadius: BorderRadius.circular(10),

          onTap: onTap,

          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),

            child: Row(
              children: [
                Icon(section.icon, size: 20, color: color),

                const SizedBox(width: 12),

                Text(
                  section.label,

                  style: TextStyle(
                    color: color,

                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The scrolling area of one page: content from the top left, never wider

/// than a comfortable reading width.

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.surfaceAlt,

      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(40, 32, 40, 48),

        child: Align(
          alignment: Alignment.topLeft,

          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),

            child: child,
          ),
        ),
      ),
    );
  }
}
