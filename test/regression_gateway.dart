import 'dart:async';
import 'dart:convert';

import 'package:shiguang_focus/models.dart';
import 'package:shiguang_focus/statistics.dart';

import 'ctdp_gateway.dart';
import 'test_gateway.dart';

class DelayedProtocolGateway extends CtdpTestGateway {
  Completer<void>? saving;
  bool rejectSave = false;
  int configureRequests = 0;
  DelayedProtocolGateway() : super('empty');

  @override
  Future<String> command(String name, Json params) async {
    final theme = (data['settings'] as Json)['theme'];
    if (name == 'ctdpConfigure') {
      configureRequests++;
      await saving?.future;
      if (rejectSave) throw StateError('Save failed');
    }
    final result = await super.command(name, params);
    if (name != 'ctdpConfigure') return result;
    (data['settings'] as Json)['theme'] = theme;
    return jsonEncode(data);
  }
}

class PaletteGateway extends TestGateway {
  PaletteGateway() {
    (data['settings'] as Json)['haptics'] = false;
    final start = beijingEpoch(dayStart(beijingNow())) + 8 * 3600000;
    data['sessions'] = [
      {
        'id': 'palette-math',
        'taskId': 'math',
        'title': '数学',
        'color': '#087dff',
        'mode': 'down',
        'goal': '完成本章练习并整理错题',
        'startAt': start,
        'endAt': start + 7200000,
        'durationMs': 7200000,
        'segments': [
          {'start': start, 'end': start + 7200000},
        ],
      },
      {
        'id': 'palette-read',
        'taskId': 'read',
        'title': '阅读',
        'color': '#ffad33',
        'mode': 'up',
        'goal': '读完一章并整理阅读笔记',
        'startAt': start + 7500000,
        'endAt': start + 11100000,
        'durationMs': 3600000,
        'segments': [
          {'start': start + 7500000, 'end': start + 11100000},
        ],
      },
    ];
  }

  @override
  Future<String> command(String name, Json params) async {
    if (name == 'saveTask') {
      final tasks = data['tasks'] as List;
      final index = tasks.indexWhere((t) => t['id'] == params['id']);
      if (index >= 0) {
        calls.add(name);
        tasks[index] = {...tasks[index] as Json, ...params};
        return jsonEncode(data);
      }
    }
    return super.command(name, params);
  }
}
