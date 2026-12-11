import 'package:flutter/foundation.dart';

/// Standalone exhibition build: no Firebase identity or production operations.
const standaloneDemo = bool.fromEnvironment('STANDALONE_DEMO');
const demoMode = standaloneDemo || kDebugMode || bool.fromEnvironment('DEMO');
const appDisplayName = standaloneDemo ? 'MotoYa Demo' : 'MotoYa';
bool liveServerEnabled = false;
