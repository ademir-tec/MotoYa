import '../data/firebase_setup.dart' as firebase;
import '../data/firebase_repositories.dart';
import '../domain/panel_data.dart';
import '../domain/panel_identity.dart';
import '../application/panel_operations.dart';
export '../domain/panel_data.dart';
export '../domain/panel_identity.dart';
export '../data/firebase_setup.dart' show useEmulators;

PanelDataRepository get db => FirebasePanelDataRepository(firebase.db);
PanelIdentityRepository get auth =>
    FirebasePanelIdentityRepository(firebase.auth);
Future<void> startBackend() => firebase.startBackend();
PanelOperations get panelOperations =>
    PanelOperations(FirebasePanelCommandGateway(firebase.functions));
Future<Map<String, dynamic>> call(
  String name, [
  Map<String, Object?> data = const {},
]) =>
    PanelOperations(FirebasePanelCommandGateway(firebase.functions))
        .execute(name, data);
