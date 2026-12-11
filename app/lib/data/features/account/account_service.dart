import 'package:cloud_functions/cloud_functions.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/domain/features/account/account_service.dart';

class FakeAccountService implements AccountService {
  @override
  Future<void> sendFeedback(FeedbackKind kind, String topic, String text) =>
      Future.delayed(const Duration(milliseconds: 400));

  @override
  Future<void> deleteAccount() =>
      Future.delayed(const Duration(milliseconds: 400));
}

/// The same actions through the Cloud Functions `deleteAccount` and

/// `sendFeedback`.

class FirebaseAccountService implements AccountService {
  FirebaseAccountService([FirebaseFunctions? functions])
    : _functions = functions;

  final FirebaseFunctions? _functions;

  @override
  Future<void> sendFeedback(FeedbackKind kind, String topic, String text) =>
      _call('sendFeedback', {'kind': kind.name, 'topic': topic, 'text': text});

  @override
  Future<void> deleteAccount() => _call('deleteAccount', const {});

  Future<void> _call(String name, Map<String, Object?> data) async {
    try {
      await (_functions ?? appFunctions).httpsCallable(name).call(data);
    } on FirebaseFunctionsException catch (e) {
      throw AccountFailure(functionsMessage(e));
    }
  }
}
