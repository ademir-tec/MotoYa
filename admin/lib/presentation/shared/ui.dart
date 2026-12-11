import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:motoya_admin/domain/panel_identity.dart';
import 'package:motoya_admin/domain/shared/ui.dart';
import 'package:motoya_admin/presentation/core/theme.dart';

/// Title, one line under it and the page's actions on the right.

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,

    required this.title,

    this.subtitle,

    this.actions = const [],
  });

  final String title;

  final String? subtitle;

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,

        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Text(
                  title,

                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,

                    letterSpacing: -0.3,
                  ),
                ),

                if (subtitle != null) ...[
                  const SizedBox(height: 4),

                  Text(
                    subtitle!,

                    style: text.bodyMedium?.copyWith(color: AppColors.muted),
                  ),
                ],
              ],
            ),
          ),

          ...actions.expand((a) => [const SizedBox(width: 8), a]),
        ],
      ),
    );
  }
}

/// A white card with a thin border: the panel's only container.

class Panel extends StatelessWidget {
  const Panel({
    super.key,

    required this.child,

    this.padding = const EdgeInsets.all(20),

    this.title,

    this.trailing,
  });

  final Widget child;

  final EdgeInsetsGeometry padding;

  final String? title;

  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,

        borderRadius: BorderRadius.circular(14),

        border: Border.all(color: AppColors.border),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,

        mainAxisSize: MainAxisSize.min,

        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),

              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title!,

                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),

                  ?trailing,
                ],
              ),
            ),

          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// One number with its label, for the dashboard.

class Metric extends StatelessWidget {
  const Metric({
    super.key,

    required this.label,

    required this.value,

    this.hint,

    this.icon,

    this.tone = AppColors.text,

    this.onTap,
  });

  final String label;

  final String value;

  final String? hint;

  final IconData? icon;

  final Color tone;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Material(
      color: AppColors.surface,

      borderRadius: BorderRadius.circular(14),

      child: InkWell(
        onTap: onTap,

        borderRadius: BorderRadius.circular(14),

        child: Container(
          padding: const EdgeInsets.all(18),

          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),

            border: Border.all(color: AppColors.border),
          ),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18, color: AppColors.muted),

                    const SizedBox(width: 8),
                  ],

                  Expanded(
                    child: Text(
                      label,

                      style: text.bodySmall?.copyWith(color: AppColors.muted),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              Text(
                value,

                style: text.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,

                  color: tone,
                ),
              ),

              if (hint != null) ...[
                const SizedBox(height: 4),

                Text(
                  hint!,

                  style: text.bodySmall?.copyWith(color: AppColors.muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A small colored label: "En revisión", "Aprobado", "Suspendido".

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, required this.color});

  final String label;

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),

      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),

        borderRadius: BorderRadius.circular(999),
      ),

      child: Text(
        label,

        style: TextStyle(
          color: color,

          fontSize: 12,

          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Segment buttons above a list: "Pendientes · Confirmadas · Rechazadas".

class Tabs<T> extends StatelessWidget {
  const Tabs({
    super.key,

    required this.values,

    required this.selected,

    required this.label,

    required this.onChanged,
  });

  final List<T> values;

  final T selected;

  final String Function(T) label;

  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,

      children: [
        for (final v in values)
          ChoiceChip(
            label: Text(label(v)),

            selected: v == selected,

            onSelected: (_) => onChanged(v),

            showCheckmark: false,

            side: const BorderSide(color: AppColors.border),

            backgroundColor: AppColors.surface,

            selectedColor: AppColors.text,

            labelStyle: TextStyle(
              color: v == selected ? Colors.white : AppColors.text,

              fontWeight: FontWeight.w500,
            ),

            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
          ),
      ],
    );
  }
}

/// A list as rows of fixed columns, inside a [Panel].

class RowTable extends StatelessWidget {
  const RowTable({
    super.key,

    required this.columns,

    required this.rows,

    this.flex,

    this.onTap,

    this.empty = 'No hay nada aquí',
  });

  final List<String> columns;

  final List<List<Widget>> rows;

  final List<int>? flex;

  final void Function(int index)? onTap;

  final String empty;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    Widget line(List<Widget> cells, {bool header = false}) => Row(
      children: [
        for (var i = 0; i < cells.length; i++)
          Expanded(
            flex: flex?[i] ?? 1,

            child: Padding(
              padding: const EdgeInsets.only(right: 12),

              child: cells[i],
            ),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),

          child: line([
            for (final c in columns)
              Text(
                c.toUpperCase(),

                style: text.labelSmall?.copyWith(
                  color: AppColors.muted,

                  letterSpacing: 0.6,

                  fontWeight: FontWeight.w600,
                ),
              ),
          ], header: true),
        ),

        const Divider(),

        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),

            child: Center(
              child: Text(
                empty,

                style: text.bodyMedium?.copyWith(color: AppColors.muted),
              ),
            ),
          ),

        for (var i = 0; i < rows.length; i++) ...[
          InkWell(
            onTap: onTap == null ? null : () => onTap!(i),

            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),

              child: DefaultTextStyle.merge(
                style: text.bodyMedium,

                child: line(rows[i]),
              ),
            ),
          ),

          if (i < rows.length - 1) const Divider(),
        ],
      ],
    );
  }
}

/// A person's name with a muted line under it.

class TwoLines extends StatelessWidget {
  const TwoLines(this.first, this.second, {super.key, this.wrap = false});

  final String first;

  final String second;

  /// Shows the whole second line instead of cutting it (explanations).

  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        Text(
          first,

          style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),

          overflow: TextOverflow.ellipsis,
        ),

        Text(
          second,

          style: text.bodySmall?.copyWith(color: AppColors.muted),

          overflow: wrap ? null : TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

/// Label and value, one per line, for the detail pages.

class Fact extends StatelessWidget {
  const Fact(this.label, this.value, {super.key});

  final String label;

  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          SizedBox(
            width: 170,

            child: Text(
              label,

              style: text.bodyMedium?.copyWith(color: AppColors.muted),
            ),
          ),

          Expanded(child: SelectableText(value, style: text.bodyMedium)),
        ],
      ),
    );
  }
}

void showMessage(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),

      backgroundColor: error ? AppColors.sos : AppColors.text,
    ),
  );
}

/// Runs a panel action and tells how it went.

Future<T?> runAction<T>(
  BuildContext context,

  Future<T> Function() action, {

  String? done,
}) async {
  try {
    final result = await action();

    if (context.mounted && done != null) showMessage(context, done);

    return result;
  } on ActionFailure catch (e) {
    if (context.mounted) showMessage(context, e.message, error: true);

    return null;
  }
}

/// Asks the reason every sensitive action needs (section 10.4). Returns

/// null when cancelled.

Future<String?> askReason(
  BuildContext context, {

  required String title,

  String? message,

  String confirm = 'Confirmar',

  bool danger = false,

  Widget? extra,
}) {
  final controller = TextEditingController();

  return showDialog<String>(
    context: context,

    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title),

        content: SizedBox(
          width: 440,

          child: Column(
            mainAxisSize: MainAxisSize.min,

            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              if (message != null) ...[
                Text(message),

                const SizedBox(height: 16),
              ],

              ?extra,

              TextField(
                controller: controller,

                autofocus: true,

                maxLines: 3,

                maxLength: 500,

                onChanged: (_) => setState(() {}),

                decoration: const InputDecoration(
                  labelText: 'Motivo',

                  hintText: 'Queda en el historial',
                ),
              ),
            ],
          ),
        ),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),

            child: const Text('Cancelar'),
          ),

          FilledButton(
            style: danger
                ? FilledButton.styleFrom(backgroundColor: AppColors.sos)
                : null,

            onPressed: controller.text.trim().length < 5
                ? null
                : () => Navigator.pop(context, controller.text.trim()),

            child: Text(confirm),
          ),
        ],
      ),
    ),
  );
}

/// A photo sent by a function as base64, shown on demand.

class LoadingBox extends StatelessWidget {
  const LoadingBox({super.key, this.height = 160});

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,

    child: const Center(
      child: SizedBox(
        width: 22,

        height: 22,

        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );
}

/// The 6 digits of the authenticator app, in one field.

class CodeField extends StatelessWidget {
  const CodeField({
    super.key,

    required this.controller,

    this.onChanged,

    this.onSubmitted,

    this.autofocus = false,
  });

  final TextEditingController controller;

  final ValueChanged<String>? onChanged;

  final ValueChanged<String>? onSubmitted;

  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,

      autofocus: autofocus,

      keyboardType: TextInputType.number,

      autofillHints: const [AutofillHints.oneTimeCode],

      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,

        LengthLimitingTextInputFormatter(6),
      ],

      textAlign: TextAlign.center,

      style: const TextStyle(
        fontSize: 26,

        letterSpacing: 10,

        fontWeight: FontWeight.w600,
      ),

      decoration: const InputDecoration(
        hintText: '000000',

        helperText: 'Código de 6 dígitos de tu app autenticadora',
      ),

      onChanged: onChanged,

      onSubmitted: onSubmitted,
    );
  }
}

Future<Confirmed?> askReasonAndCode(
  BuildContext context, {

  required String title,

  String? message,

  String confirm = 'Confirmar',

  bool danger = false,

  bool needsReason = true,

  Widget? extra,
}) {
  final reason = TextEditingController();

  final code = TextEditingController();

  return showDialog<Confirmed>(
    context: context,

    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final ready =
            (!needsReason || reason.text.trim().length >= 5) &&
            code.text.length == 6;

        void submit() {
          if (ready) {
            Navigator.pop(context, Confirmed(reason.text.trim(), code.text));
          }
        }

        return AlertDialog(
          title: Text(title),

          content: SizedBox(
            width: 440,

            child: Column(
              mainAxisSize: MainAxisSize.min,

              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                if (message != null) ...[
                  Text(message),

                  const SizedBox(height: 16),
                ],

                ?extra,

                if (needsReason) ...[
                  TextField(
                    controller: reason,

                    autofocus: true,

                    maxLines: 3,

                    maxLength: 500,

                    onChanged: (_) => setState(() {}),

                    decoration: const InputDecoration(
                      labelText: 'Motivo',

                      hintText: 'Queda en el historial',
                    ),
                  ),

                  const SizedBox(height: 8),
                ],

                CodeField(
                  controller: code,

                  autofocus: !needsReason,

                  onChanged: (_) => setState(() {}),

                  onSubmitted: (_) => submit(),
                ),
              ],
            ),
          ),

          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),

              child: const Text('Cancelar'),
            ),

            FilledButton(
              style: danger
                  ? FilledButton.styleFrom(backgroundColor: AppColors.sos)
                  : null,

              onPressed: ready ? submit : null,

              child: Text(confirm),
            ),
          ],
        );
      },
    ),
  );
}

/// Only the authenticator code, for confirmations without a reason.

Future<String?> askCode(
  BuildContext context, {

  required String title,

  String? message,

  String confirm = 'Confirmar',
}) async {
  final result = await askReasonAndCode(
    context,

    title: title,

    message: message,

    confirm: confirm,

    needsReason: false,
  );

  return result?.code;
}
