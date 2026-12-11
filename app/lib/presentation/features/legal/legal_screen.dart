import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/domain/features/legal/legal_screen.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});

  final LegalDoc doc;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(doc.title),

        leading: IconButton(
          icon: const Icon(Icons.arrow_back),

          tooltip: 'Volver',

          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
        ),
      ),

      body: FutureBuilder<String>(
        future: rootBundle.loadString(doc.asset),

        builder: (context, snapshot) {
          final markdown = snapshot.data;

          if (markdown == null) {
            return const Center(child: CircularProgressIndicator());
          }

          return SelectionArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),

              children: [
                // The title is already in the bar.

                for (final block in parseLegal(markdown))
                  if (block is! LegalTitle) block.build(context),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A piece of a legal document: the few Markdown forms the texts use.

sealed class LegalBlock {
  const LegalBlock(this.text);

  final String text;

  Widget build(BuildContext context);
}

class LegalTitle extends LegalBlock {
  const LegalTitle(super.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 4),

    child: Text(text, style: Theme.of(context).textTheme.headlineSmall),
  );
}

class LegalHeading extends LegalBlock {
  const LegalHeading(super.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),

    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class LegalParagraph extends LegalBlock {
  const LegalParagraph(super.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),

    child: Text.rich(
      _withBold(text),

      style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.45),
    ),
  );
}

class LegalBullet extends LegalBlock {
  const LegalBullet(super.text);

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(height: 1.45);

    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Text('•  ', style: style?.copyWith(color: AppColors.action)),

          Expanded(child: Text.rich(_withBold(text), style: style)),
        ],
      ),
    );
  }
}

/// "**bold**" inside a line.

TextSpan _withBold(String line) {
  final parts = line.split('**');

  return TextSpan(
    children: [
      for (final (i, part) in parts.indexed)
        TextSpan(
          text: part,

          style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w700) : null,
        ),
    ],
  );
}

/// Headings (#, ##), bullets (-) and paragraphs; blank lines separate.

List<LegalBlock> parseLegal(String markdown) => [
  for (final raw in markdown.split('\n'))
    if (raw.trim() case final line when line.isNotEmpty)
      if (line.startsWith('## '))
        LegalHeading(line.substring(3))
      else if (line.startsWith('# '))
        LegalTitle(line.substring(2))
      else if (line.startsWith('- '))
        LegalBullet(line.substring(2))
      else
        LegalParagraph(line),
];

/// "Al continuar, aceptas los Términos de uso y la Política de privacidad",

/// with both documents a tap away.

class LegalConsent extends StatelessWidget {
  const LegalConsent({super.key, this.lead = 'Al continuar, aceptas los'});

  final String lead;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final muted = text.bodySmall?.copyWith(color: AppColors.textMuted);

    Widget link(LegalDoc doc) => TextButton(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 48),

        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),

      onPressed: () => context.push(doc.path),

      child: Text(doc.title),
    );

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,

      children: [
        Text('$lead ', style: muted),

        link(LegalDoc.terms),

        Text('y la', style: muted),

        link(LegalDoc.privacy),
      ],
    );
  }
}
