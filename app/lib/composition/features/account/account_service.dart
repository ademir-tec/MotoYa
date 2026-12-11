import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/account/account_service.dart';
import 'package:motoya/domain/features/account/account_service.dart';

final accountServiceProvider = Provider<AccountService>(
  (ref) => firebaseReady ? FirebaseAccountService() : FakeAccountService(),
);
