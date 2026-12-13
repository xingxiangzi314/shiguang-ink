import 'dart:convert';

import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/models.dart';

Json sampleState() => {
  'schemaVersion': 1,
  'tasks': [
    {
      'id': 'math',
      'title': '数学',
      'color': '#087dff',
      'icon': 'book',
      'mode': 'down',
      'minutes': 25,
      'done': false,
    },
    {
      'id': 'read',
      'title': '阅读',
      'color': '#ffad33',
      'icon': 'book',
      'mode': 'up',
      'minutes': 25,
      'done': false,
    },
  ],
  'sessions': [],
  'settings': {
    'goal': 120,
    'theme': 'light',
    'sound': true,
    'haptics': true,
    'keepAwake': false,
  },
  'selectedTaskId': 'math',
  'active': null,
  'elapsedMs': 0,
};

class TestGateway implements FocusGateway {
  Json data = jsonDecode(jsonEncode(sampleState())) as Json;
  final List<String> calls = [], exports = [];
  final List<Json> edits = [];
  final List<Json> additions = [];
  Future<String> Function()? delayedPoll;
  bool fail = false;
  @override
  Future<String> command(String name, Json params) async {
    calls.add(name);
    if (fail) throw StateError('offline bridge error');
    if (name == 'addSession') {
      additions.add(Map<String, dynamic>.from(params));
      final task =
          (data['tasks'] as List).firstWhere((t) => t['id'] == params['taskId'])
              as Json;
      (data['sessions'] as List).add({
        'id': 'manual-${additions.length}',
        'taskId': task['id'],
        'goal': params['goal'] ?? '',
        'title': task['title'],
        'color': task['color'],
        'mode': task['mode'],
        'startAt': params['startAt'],
        'endAt': params['endAt'],
        'durationMs': (params['endAt'] as int) - (params['startAt'] as int),
        'segments': [
          {'start': params['startAt'], 'end': params['endAt']},
        ],
      });
    }
    if (name == 'editSession') {
      edits.add(Map<String, dynamic>.from(params));
      final records = data['sessions'] as List;
      final index = records.indexWhere((r) => r['id'] == params['id']);
      final record = Map<String, dynamic>.from(records[index] as Map);
      if (params.containsKey('goal')) record['goal'] = params['goal'];
      if (params['taskId'] != record['taskId']) {
        final task =
            (data['tasks'] as List).firstWhere(
                  (t) => t['id'] == params['taskId'],
                )
                as Json;
        record.addAll({
          'taskId': task['id'],
          'title': task['title'],
          'color': task['color'],
        });
      }
      if (params['startAt'] != record['startAt'] ||
          params['endAt'] != record['endAt']) {
        record.addAll({
          'startAt': params['startAt'],
          'endAt': params['endAt'],
          'durationMs': (params['endAt'] as int) - (params['startAt'] as int),
          'segments': [
            {'start': params['startAt'], 'end': params['endAt']},
          ],
        });
      }
      records[index] = record;
    }
    if (name == 'sortTasks') {
      final tasks = data['tasks'] as List;
      data['tasks'] = [
        for (final id in params['ids'] as List)
          tasks.firstWhere((t) => t['id'] == id),
        ...tasks.where((t) => t['done'] == true),
      ];
    }
    if (name == 'doneTask') {
      final task = (data['tasks'] as List).firstWhere(
        (t) => t['id'] == params['id'],
      );
      task['done'] = task['done'] != true;
    }
    if (name == 'deleteTask') {
      (data['tasks'] as List).removeWhere((t) => t['id'] == params['id']);
    }
    if (name == 'setting')
      (data['settings'] as Json)[params['key']] = params['value'];
    if (name == 'start') {
      if (data['active'] != null) throw StateError('Focus already active');
      final goal = params['goal'];
      if (params.containsKey('goal') && goal is! String) {
        throw StateError('Invalid goal');
      }
      final normalized = (goal as String?)?.trim() ?? '';
      if (normalized.length > maxFocusGoalLength ||
          (data['ctdp'] as Json?)?['enabled'] == true && normalized.isEmpty) {
        throw StateError('Invalid goal');
      }
      if (data['active'] == null) {
        final t =
            (data['tasks'] as List).firstWhere(
                  (t) => t['id'] == (params['id'] ?? data['selectedTaskId']),
                )
                as Json;
        data['active'] = {
          ...t,
          'taskId': t['id'],
          'goal': normalized,
          'targetMs': t['minutes'] * 60000,
          'running': true,
        };
        data['elapsedMs'] = 0;
      }
    }
    if (name == 'resume') {
      if (data['active'] == null) throw StateError('No active focus');
      (data['active'] as Json)['running'] = true;
    }
    if (name == 'pause') (data['active'] as Json)['running'] = false;
    if (name == 'finish') {
      final active = data['active'] as Json?;
      final duration = data['elapsedMs'] as int;
      if (active != null && duration > 10000) {
        final end = DateTime.now().millisecondsSinceEpoch;
        (data['sessions'] as List).add({
          'id': 'finished-${(data['sessions'] as List).length}',
          'taskId': active['taskId'],
          'title': active['title'],
          'goal': active['goal'] ?? '',
          'color': active['color'],
          'mode': active['mode'],
          'startAt': end - duration,
          'endAt': end,
          'durationMs': duration,
          'segments': [
            {'start': end - duration, 'end': end},
          ],
        });
      }
      data['active'] = null;
      data['elapsedMs'] = 0;
    }
    if (name == 'saveTask') {
      final tasks = data['tasks'] as List;
      final index = tasks.indexWhere((t) => t['id'] == params['id']);
      if (index < 0) {
        tasks.add({...params, 'id': 'new', 'done': false});
      } else {
        tasks[index] = {...tasks[index] as Json, ...params};
      }
    }
    return jsonEncode(data);
  }

  @override
  Future<String> poll() async => delayedPoll != null
      ? delayedPoll!()
      : jsonEncode({
          'active': data['active'],
          'elapsedMs': data['elapsedMs'],
          'selectedTaskId': data['selectedTaskId'],
          'sessionCount': (data['sessions'] as List).length,
        });

  @override
  Future<void> export(String format) async {
    exports.add(format);
  }

  @override
  Future<void> importBackup() async {
    calls.add('import');
  }

  @override
  Future<void> minimize() async {
    calls.add('minimize');
  }
}
