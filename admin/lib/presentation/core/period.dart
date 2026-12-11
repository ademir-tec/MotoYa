import 'package:motoya_admin/presentation/core/period_labels.dart';
import 'package:flutter/material.dart';
import 'package:motoya_admin/domain/core/period.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// "Día · Semana · Mes · Año" and arrows to move back and forth.
class PeriodPicker extends StatelessWidget {
  const PeriodPicker({
    super.key,
    required this.period,
    required this.onChanged,
  });

  final Period period;
  final ValueChanged<Period> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Tabs(
          values: PeriodKind.values,
          selected: period.kind,
          label: (k) => k.label,
          onChanged: (k) => onChanged(Period.current(k)),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Anterior',
              onPressed: () => onChanged(period.previous),
              icon: const Icon(Icons.chevron_left),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 170),
              child: Text(
                period.label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              tooltip: 'Siguiente',
              onPressed: period.isCurrent ? null : () => onChanged(period.next),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ],
    );
  }
}
