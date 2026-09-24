import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'fare_rules.dart';

/// Big price with − and + buttons (RN-02, RN-03). Shows only the price and
/// a hint, never the per-km calculation (RF-P06).
class OfferStepper extends StatelessWidget {
  const OfferStepper({
    super.key,
    required this.offer,
    required this.recommended,
    required this.isNight,
    required this.onChange,
    this.label = 'TU OFERTA',
  });

  final double offer;
  final double recommended;
  final bool isNight;
  final ValueChanged<double> onChange;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final bounds = FareRules.bounds(recommended);
    final diff = offer - recommended;

    final (String hint, Color color) = diff.abs() < 0.05
        ? ('tarifa recomendada', AppColors.positive)
        : diff < 0
        ? ('menos conductores aceptarán', AppColors.sos)
        : ('encontrarás moto más rápido', AppColors.action);

    Widget stepButton(
      IconData icon,
      String tooltip,
      double delta,
      bool enabled,
    ) => IconButton.filledTonal(
      tooltip: tooltip,
      iconSize: 28,
      style: IconButton.styleFrom(
        fixedSize: const Size(52, 52),
        backgroundColor: AppColors.surfaceAlt,
        foregroundColor: AppColors.text,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      onPressed: enabled ? () => onChange(delta) : null,
      icon: Icon(icon),
    );

    return Column(
      children: [
        Text(
          label,
          style: text.labelMedium?.copyWith(
            color: AppColors.textMuted,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            stepButton(
              Icons.remove,
              'Bajar 50 céntimos',
              -FareRules.step,
              offer - FareRules.step >= bounds.min - 1e-9,
            ),
            const SizedBox(width: 20),
            Text(
              formatSoles(offer),
              style: text.displaySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 20),
            stepButton(
              Icons.add,
              'Subir 50 céntimos',
              FareRules.step,
              offer + FareRules.step <= bounds.max + 1e-9,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color),
          ),
          child: Text(hint, style: text.labelMedium?.copyWith(color: color)),
        ),
        if (isNight) ...[
          const SizedBox(height: 8),
          Text('Incluye S/ 2.00 de tarifa nocturna', style: text.bodySmall),
        ],
      ],
    );
  }
}
