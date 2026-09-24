import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import 'account_service.dart';

/// RN-66: suggestions go to support's inbox with a topic.
class SuggestionScreen extends ConsumerStatefulWidget {
  const SuggestionScreen({super.key});

  @override
  ConsumerState<SuggestionScreen> createState() => _SuggestionScreenState();
}

class _SuggestionScreenState extends ConsumerState<SuggestionScreen> {
  static const _minLength = 10;

  final _text = TextEditingController();
  var _topic = SuggestionTopic.app;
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
          .sendSuggestion(_topic, _text.text.trim());
    } on Exception {
      if (mounted) setState(() => _sending = false);
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo enviar. Intenta de nuevo.')),
      );
      return;
    }
    if (!mounted) return;
    context.pop();
    messenger.showSnackBar(
      const SnackBar(content: Text('Gracias. Soporte leerá tu sugerencia.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Enviar una sugerencia')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              '¿Qué mejorarías de MotoYa? Leemos todas las sugerencias.',
              style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),
            Text('Tema', style: text.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final topic in SuggestionTopic.values)
                  ChoiceChip(
                    label: Text(topic.label),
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
              decoration: const InputDecoration(
                labelText: 'Tu sugerencia',
                hintText: 'Cuéntanos tu idea',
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
