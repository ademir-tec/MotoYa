import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/local_store.dart';
import 'package:motoya/domain/core/local_store.dart';

/// main() replaces it with the phone's storage.
final localStoreProvider = Provider<LocalStore>((ref) => MemoryStore());
