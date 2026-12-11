import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/account/account_service.dart';
import 'package:motoya/domain/features/account/account_service.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

/// A suggestion (RN-66) or a problem report (RF-P20) for support.

class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key, this.kind = FeedbackKind.suggestion});

  final FeedbackKind kind;

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  static const _minLength = 10;

  final _text = TextEditingController();

  late var _topic = widget.kind.topics.first;

  var _sending = false;

  @override
  void dispose() {
    _text.dispose();

    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _sending = true);

    final messenger = ScaffoldMessenger.of(context);

    try {
      await ref
          .read(accountServiceProvider)
          .sendFeedback(widget.kind, _topic, _text.text.trim());
    } on Exception catch (e) {
      if (mounted) setState(() => _sending = false);

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e is AccountFailure
                ? e.message
                : 'No se pudo enviar. Intenta de nuevo.',
          ),
        ),
      );

      return;
    }

    if (!mounted) return;

    context.pop();

    messenger.showSnackBar(SnackBar(content: Text(widget.kind.thanks)));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: Text(widget.kind.title)),

      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),

          children: [
            Text(
              widget.kind.intro,

              style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
            ),

            const SizedBox(height: 16),

            Text('Tema', style: text.titleMedium),

            const SizedBox(height: 8),

            Wrap(
              spacing: 8,

              runSpacing: 8,

              children: [
                for (final topic in widget.kind.topics)
                  ChoiceChip(
                    label: Text(topic),

                    selected: topic == _topic,

                    onSelected: (_) => setState(() => _topic = topic),
                  ),
              ],
            ),

            const SizedBox(height: 20),

            TextField(
              controller: _text,

              maxLines: 5,

              maxLength: 500,

              textCapitalization: TextCapitalization.sentences,

              decoration: InputDecoration(
                labelText: widget.kind == FeedbackKind.problem
                    ? 'Qué pasó'
                    : 'Tu sugerencia',

                hintText: widget.kind.hint,

                alignLabelWithHint: true,
              ),

              onChanged: (_) => setState(() {}),
            ),

            const SizedBox(height: 12),

            FilledButton(
              onPressed: _sending || _text.text.trim().length < _minLength
                  ? null
                  : _send,

              child: Text(_sending ? 'Enviando…' : 'Enviar'),
            ),
          ],
        ),
      ),
    );
  }
}
