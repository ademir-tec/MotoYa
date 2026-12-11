import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

/// Big price with − and + buttons (RN-02, RN-03). Tapping the price lets the
/// passenger type another amount. Shows only the price and a hint, never
/// the per-km calculation (RF-P06).
class OfferStepper extends StatelessWidget {
  const OfferStepper({
    super.key,
    required this.offer,
    required this.recommended,
    required this.isNight,
    required this.onChange,
    required this.onSet,
    this.label = 'TU OFERTA',
    this.bounds,
  });

  final double offer;
  final double recommended;
  final bool isNight;

  /// Changes the offer by a step.
  final ValueChanged<double> onChange;

  /// Sets an amount typed by hand, already checked against the bounds.
  final ValueChanged<double> onSet;
  final String label;
  final ({double min, double max})? bounds;

  Future<void> _typePrice(BuildContext context) async {
    final value = await showDialog<double>(
      context: context,
      builder: (_) => _TypedPriceDialog(
        offer: offer,
        recommended: recommended,
        bounds: bounds,
      ),
    );
    if (value != null) onSet(value);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final bounds = this.bounds ?? FareRules.bounds(recommended);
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
            const SizedBox(width: 12),
            Flexible(
              child: Semantics(
                button: true,
                label: 'Escribir otro precio',
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _typePrice(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatSoles(offer),
                            style: text.displaySmall?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.edit_outlined,
                            size: 18,
                            color: AppColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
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

class _TypedPriceDialog extends StatefulWidget {
  const _TypedPriceDialog({
    required this.offer,
    required this.recommended,
    this.bounds,
  });

  final double offer;
  final double recommended;
  final ({double min, double max})? bounds;

  @override
  State<_TypedPriceDialog> createState() => _TypedPriceDialogState();
}

class _TypedPriceDialogState extends State<_TypedPriceDialog> {
  // Starts selected, so typing replaces the current price.
  late final _input = TextEditingController.fromValue(
    TextEditingValue(
      text: widget.offer.toStringAsFixed(2),
      selection: TextSelection(
        baseOffset: 0,
        extentOffset: widget.offer.toStringAsFixed(2).length,
      ),
    ),
  );
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _submit() {
    final value = FareRules.parseTyped(_input.text);
    final b = widget.bounds ?? FareRules.bounds(widget.recommended);
    final error = value == null
        ? 'Escribe un monto, por ejemplo 8.50'
        : value < b.min || value > b.max
        ? 'Elige entre ${formatSoles(b.min)} y ${formatSoles(b.max)}'
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.bounds ?? FareRules.bounds(widget.recommended);
    return AlertDialog(
      title: const Text('¿Cuánto ofreces?'),
      content: TextField(
        controller: _input,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          LengthLimitingTextInputFormatter(6),
        ],
        style: Theme.of(context).textTheme.headlineMedium,
        decoration: InputDecoration(
          prefixText: 'S/ ',
          helperText: 'Entre ${formatSoles(b.min)} y ${formatSoles(b.max)}',
          errorText: _error,
        ),
        onChanged: (_) => setState(() => _error = null),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(96, 48)),
          onPressed: _submit,
          child: const Text('Listo'),
        ),
      ],
    );
  }
}
