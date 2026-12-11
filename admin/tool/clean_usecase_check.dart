import 'dart:io';

import 'package:motoya_admin/application/panel_operations.dart';
import 'package:motoya_admin/application/panel_sessions.dart';
import 'package:motoya_admin/domain/panel_identity.dart';
import 'package:motoya_admin/domain/panel_data.dart';
import 'package:motoya_admin/domain/core/session.dart';

void check(bool condition, String reason) {
  if (!condition) throw StateError(reason);
}

class Commands implements PanelCommandGateway {
  String? last;
  @override
  Future<Map<String, dynamic>> execute(
    String command,
    Map<String, Object?> data,
  ) async {
    last = command;
    return {};
  }
}

class Identity implements PanelIdentityRepository {
  @override
  Stream<PanelUser?> idTokenChanges() => Stream.value(Person());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Person implements PanelUser {
  @override
  String get uid => 'agent';
  @override
  String? get email => 'agent@example.test';
  @override
  Future<PanelToken> getIdTokenResult([bool forceRefresh = false]) async =>
      PanelToken({
        'role': 'agent',
      }, DateTime.fromMillisecondsSinceEpoch(1000000));
}

class Document
    implements
        PanelDocument<Map<String, dynamic>>,
        PanelDocumentReference<Map<String, dynamic>> {
  @override
  String get id => 'agent';
  @override
  bool get exists => true;
  @override
  Map<String, dynamic> data() => {'name': 'Agente'};
  @override
  Future<PanelDocument<Map<String, dynamic>>> get() async => this;
  @override
  Stream<PanelDocument<Map<String, dynamic>>> snapshots() => Stream.value(this);
}

class Data implements PanelDataRepository {
  @override
  PanelDocumentReference<Map<String, dynamic>> doc(String path) => Document();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> main() async {
  final commands = Commands();
  final operations = PanelOperations(commands);
  var rejected = false;
  try {
    await operations.execute(' ');
  } on ActionFailure {
    rejected = true;
  }
  check(
    rejected,
    'Empty commands must be rejected before reaching infrastructure',
  );
  await operations.execute('reviewDriver', {'driverId': 'driver'});
  check(
    commands.last == 'reviewDriver',
    'Commands must reach the injected gateway',
  );
  final session = await watchPanelSessions(
    Identity(),
    Data(),
    operations,
  ).first;
  check(
    session is StaffSession &&
        session.name == 'Agente' &&
        session.role == Role.agent,
    'A session must be built from injected identity and data ports',
  );
  stdout.writeln(
    'Panel use cases passed without Flutter or Firebase: command contract and staff session.',
  );
}
