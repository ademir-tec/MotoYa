import 'package:flutter/material.dart';
import 'package:motoya_admin/domain/shared/charts.dart';
import 'package:motoya_admin/presentation/core/theme.dart';

/// Vertical bars in one color, the value on hover. Plain widgets, no

/// chart library: a handful of bars does not need one.

class BarChart extends StatelessWidget {
  const BarChart({super.key, required this.bars, required this.format});

  final List<Bar> bars;

  final String Function(num) format;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final top = bars.fold<double>(0, (m, b) => b.value > m ? b.value : m);

    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,

            children: [
              for (final b in bars)
                Expanded(
                  child: Tooltip(
                    message: '${b.label}: ${format(b.value)}',

                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),

                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,

                        children: [
                          if (b.value > 0)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),

                              child: FittedBox(
                                child: Text(
                                  b.value.round().toString(),

                                  style: text.labelSmall?.copyWith(
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                            ),

                          FractionallySizedBox(
                            widthFactor: 0.7,

                            child: Container(
                              height: top == 0 ? 2 : 2 + 150 * (b.value / top),

                              decoration: BoxDecoration(
                                color: b.value == 0
                                    ? AppColors.border
                                    : AppColors.action,

                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),

        const Divider(),

        const SizedBox(height: 6),

        Row(
          children: [
            for (final b in bars)
              Expanded(
                child: Text(
                  b.label,

                  textAlign: TextAlign.center,

                  style: text.labelSmall?.copyWith(color: AppColors.muted),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
