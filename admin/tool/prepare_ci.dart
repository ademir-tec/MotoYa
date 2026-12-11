import 'dart:convert';
import 'dart:io';

/// Firebase web identifiers are public build configuration, never user secrets.
void main(List<String> args) {
  final target = File('lib/firebase_options.dart');
  if (target.existsSync() && !args.contains('--force')) return;
  final raw = Platform.environment['PANEL_FIREBASE_CONFIG'];
  if ((raw == null || raw.isEmpty) && args.contains('--require-config')) {
    throw StateError('Set the PANEL_FIREBASE_CONFIG repository variable');
  }
  final values = raw == null || raw.isEmpty
      ? <String, dynamic>{
          'apiKey': 'not-a-real-key',
          'appId': '1:000000000000:web:ci',
          'messagingSenderId': '000000000000',
          'projectId': 'demo-motoya',
        }
      : jsonDecode(raw) as Map<String, dynamic>;
  for (final name in ['apiKey', 'appId', 'messagingSenderId', 'projectId']) {
    if (values[name] is! String || (values[name] as String).isEmpty) {
      throw StateError('Missing Firebase identifier: $name');
    }
  }
  const allowed = [
    'apiKey',
    'appId',
    'messagingSenderId',
    'projectId',
    'authDomain',
    'databaseURL',
    'storageBucket',
    'measurementId',
  ];
  final fields = <String>[];
  for (final name in allowed) {
    final value = values[name];
    if (value == null) continue;
    if (value is! String || value.contains(r'$')) {
      throw StateError('Invalid Firebase identifier: $name');
    }
    fields.add('    $name: ${jsonEncode(value)},');
  }
  target.writeAsStringSync('''
// Generated from public Firebase web identifiers during CI.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
class DefaultFirebaseOptions {
  static const FirebaseOptions currentPlatform = FirebaseOptions(
${fields.join('\n')}
  );
}
''');
  stdout.writeln('Firebase web configuration prepared.');
}
