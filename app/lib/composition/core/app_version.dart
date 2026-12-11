import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/app_version.dart';

final appVersionProvider = FutureProvider<String>(
  (ref) => installedAppVersion(),
);
