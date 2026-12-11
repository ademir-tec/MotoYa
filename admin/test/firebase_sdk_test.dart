import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// web/firebase_sdk.js loads the Firebase JS SDK itself (for the CSP). Its
/// version must be the one firebase_core_web was built against.
void main() {
  test('web/firebase_sdk.js loads the version firebase_core_web expects', () {
    final config = jsonDecode(
      File('.dart_tool/package_config.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final core = (config['packages'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((p) => p['name'] == 'firebase_core_web');
    final root = Uri.parse('${core['rootUri']}/');
    final base = root.isAbsolute
        ? root
        : File('.dart_tool/package_config.json').absolute.uri.resolveUri(root);
    final versionFile = File.fromUri(
      base.resolve('lib/src/firebase_sdk_version.dart'),
    );
    final expected = RegExp(r"supportedFirebaseJsSdkVersion = '([^']+)'")
        .firstMatch(versionFile.readAsStringSync())!
        .group(1);

    final loader = File('web/firebase_sdk.js').readAsStringSync();
    final loaded = RegExp(r"const version = '([^']+)'")
        .firstMatch(loader)!
        .group(1);

    expect(loaded, expected);
  });
}
