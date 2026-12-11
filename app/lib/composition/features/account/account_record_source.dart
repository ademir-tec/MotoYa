import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/account/account_record_source.dart';
import 'package:motoya/domain/features/account/account_record_source.dart';

final accountRecordSourceProvider = Provider<AccountRecordSource>(
  (ref) => FirebaseAccountRecordSource(liveServer),
);
