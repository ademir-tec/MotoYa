import '../domain/panel_identity.dart';

class PanelOperations {
  const PanelOperations(this.gateway);
  final PanelCommandGateway gateway;
  Future<Map<String, dynamic>> execute(
    String name, [
    Map<String, Object?> data = const {},
  ]) {
    if (name.trim().isEmpty) throw const ActionFailure('Falta la operación');
    return gateway.execute(name, data);
  }
}
