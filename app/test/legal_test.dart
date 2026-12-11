import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/legal/legal_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('both documents ship with the app and read as sections', () async {
    for (final doc in LegalDoc.values) {
      final blocks = parseLegal(await rootBundle.loadString(doc.asset));
      expect(blocks.first, isA<LegalTitle>());
      expect(
        blocks.first.text,
        doc.title == 'Términos de uso'
            ? 'Términos y condiciones de uso'
            : 'Política de privacidad',
      );
      expect(blocks.whereType<LegalHeading>().length, greaterThan(8));
      expect(LegalDoc.fromSlug(doc.slug), doc);
    }
  });

  test('the privacy policy says how to reach who is responsible, and the rights (Ley 29733)', () async {
    final text = await rootBundle.loadString(LegalDoc.privacy.asset);
    expect(text, contains('29733'));
    expect(text, contains('soporte@motoya.pe'));
    for (final right in [
      'Acceso',
      'Rectificación',
      'Cancelación',
      'Oposición',
    ]) {
      expect(text, contains(right));
    }
  });

  test('Markdown pieces: headings, bullets and bold', () {
    final blocks = parseLegal('# T\n\n## 1. Uno\n\n- **Dato:** algo\nTexto');
    expect(blocks.map((b) => b.runtimeType), [
      LegalTitle,
      LegalHeading,
      LegalBullet,
      LegalParagraph,
    ]);
    expect(blocks[2].text, '**Dato:** algo');
  });
}
