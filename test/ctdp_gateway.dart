import 'dart:convert';
import 'dart:io';

import 'package:shiguang_focus/models.dart';
import 'test_gateway.dart';

// Responses are snapshots exported by the real Java protocol checks, rather
// than a second Dart implementation of the protocol state machine.
Json protocolFixture(String name) =>
    jsonDecode(File('test/fixtures/ctdp/$name.json').readAsStringSync())
        as Json;

class CtdpTestGateway extends TestGateway {
  final requests = <({String name, Json params})>[];
  final responses = <String, Json>{};
  CtdpTestGateway(String fixture) {
    data = protocolFixture(fixture);
    (data['settings'] as Json)['theme'] = 'light';
    (data['settings'] as Json)['haptics'] = false;
  }
  void respond(String command, String fixture) =>
      responses[command] = protocolFixture(fixture);

  void includeCompletedTaskResult() {
    final history = protocolFixture('history');
    (data['sessions'] as List).add((history['sessions'] as List).last);
    (data['ctdp']['nodes'] as List).add(
      (history['ctdp']['nodes'] as List).last,
    );
  }

  @override
  Future<String> command(String name, Json params) async {
    requests.add((name: name, params: Map<String, dynamic>.from(params)));
    if (responses.containsKey(name)) {
      calls.add(name);
      data = responses.remove(name)!;
      (data['settings'] as Json)['theme'] = 'light';
      (data['settings'] as Json)['haptics'] = false;
      return jsonEncode(data);
    }
    if (name.startsWith('ctdp'))
      throw StateError('Arrange a native response for $name');
    return super.command(name, params);
  }

  @override
  Future<String> poll() async => jsonEncode({
    'active': data['active'],
    'elapsedMs': data['elapsedMs'],
    'selectedTaskId': data['selectedTaskId'],
    'sessionCount': (data['sessions'] as List).length,
    'ctdpRevision': (data['ctdp'] as Json)['revision'],
    'reservationRemainingMs': data['reservationRemainingMs'],
  });
}
