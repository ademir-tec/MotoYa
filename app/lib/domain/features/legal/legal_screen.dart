/// The legal documents, kept as Markdown in assets/legal so the same text
/// can be published on the web (Play Store asks for a public link to the
/// privacy policy).
enum LegalDoc {
  terms('terminos', 'Términos de uso'),
  privacy('privacidad', 'Política de privacidad');

  const LegalDoc(this.slug, this.title);

  final String slug;
  final String title;

  String get asset => 'assets/legal/$slug.md';
  String get path => '/legal/$slug';

  static LegalDoc? fromSlug(String slug) {
    for (final doc in values) {
      if (doc.slug == slug) return doc;
    }
    return null;
  }
}

/// The version the person accepts; the server keeps it with their profile.
const legalVersion = '2026-09-29';
