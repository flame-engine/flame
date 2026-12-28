import 'package:flame_cli/src/flame_connection.dart';
import 'package:vm_service/vm_service.dart';

/// A connection to one of the games of an app that has several, which passes
/// the id or the type of the [game] on with every call.
class SelectedGameConnection(
  final FlameConnection _connection,
  final String game,
) implements FlameConnection {
  @override
  String get uri => _connection.uri;

  @override
  VmService get service => _connection.service;

  @override
  String get isolateId => _connection.isolateId;

  @override
  Future<Map<String, dynamic>> call(
    String method, {
    Map<String, String>? args,
  }) {
    return _connection.call(method, args: {...?args, 'game': game});
  }

  @override
  bool supports(String method) => _connection.supports(method);

  @override
  Future<void> dispose() => _connection.dispose();
}
