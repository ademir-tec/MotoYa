import 'package:flutter/foundation.dart';

/// Testing helpers on screen: enter as an approved driver, the simulated
/// passenger's PIN, simulate a stopped motorbike. Always on while
/// developing; `flutter build apk --dart-define=DEMO=true` keeps them in a
/// release build for phone tests. Never in the Play Store build.
const demoMode = kDebugMode || bool.fromEnvironment('DEMO');
