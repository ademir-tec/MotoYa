import 'package:flutter/material.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

/// Reasons while drivers are still answering (RF-P12).
const searchCancelReasons = [
  'Ya no necesito la moto',
  'Los precios son muy altos',
  'Tardan mucho en responder',
  'Me equivoqué de dirección',
  'Otro motivo',
];

/// Reasons once a driver is assigned and before boarding (RF-P12).
const tripCancelReasons = [
  'El conductor tarda mucho',
  'El conductor no viene hacia mí',
  'Me equivoqué de dirección',
  'Ya no necesito la moto',
  'Otro motivo',
];

/// Asks why the passenger cancels. Pops with the reason, or null when they
/// change their mind. [warning] shows above the reasons, such as a
/// reminder that the driver already arrived.
Future<String?> showCancelReasonSheet(
  BuildContext context, {
  required String title,
  required List<String> reasons,
  required String confirmLabel,
  required String keepLabel,
  String? warning,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) => _CancelReasons(
      title: title,
      reasons: reasons,
      confirmLabel: confirmLabel,
      keepLabel: keepLabel,
      warning: warning,
    ),
  );
}

class _CancelReasons extends StatefulWidget {
  const _CancelReasons({
    required this.title,
    required this.reasons,
    required this.confirmLabel,
    required this.keepLabel,
    this.warning,
  });

  final String title;
  final List<String> reasons;
  final String confirmLabel;
  final String keepLabel;
  final String? warning;

  @override
  State<_CancelReasons> createState() => _CancelReasonsState();
}

class _CancelReasonsState extends State<_CancelReasons> {
  String? _reason;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final warning = widget.warning;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: text.headlineSmall),
          if (warning != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.notice,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.noticeBorder),
              ),
              child: Text(warning, style: text.bodyMedium),
            ),
          ],
          const SizedBox(height: 8),
          for (final reason in widget.reasons)
            Semantics(
              selected: reason == _reason,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  reason == _reason
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: reason == _reason
                      ? AppColors.action
                      : AppColors.textMuted,
                ),
                title: Text(reason),
                onTap: () => setState(() => _reason = reason),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.sos),
            onPressed: _reason == null
                ? null
                : () => Navigator.pop(context, _reason),
            child: Text(widget.confirmLabel),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(widget.keepLabel),
          ),
        ],
      ),
    );
  }
}
