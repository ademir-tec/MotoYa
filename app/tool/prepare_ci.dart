import 'dart:io';

/// Compilation-only Firebase config for CI; never connects to a real project.
void main() {
  final target = File('lib/firebase_options.dart');
  if (target.existsSync()) return;
  target.writeAsStringSync('''
import 'package:firebase_core/firebase_core.dart';
class DefaultFirebaseOptions {
  static const currentPlatform = FirebaseOptions(
    apiKey: 'not-a-real-key', appId: '1:000000000000:android:ci',
    messagingSenderId: '000000000000', projectId: 'demo-motoya',
    storageBucket: 'demo-motoya.appspot.com',
  );
}
''');
}
