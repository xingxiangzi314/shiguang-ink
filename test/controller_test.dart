import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'test_gateway.dart';
import 'haptic_mock.dart';
import 'package:shiguang_focus/haptics.dart';

class _DelayedStartup extends TestGateway {
  final snapshot = Completer<String>();

  @override
  Future<String> command(String name, Map<String, dynamic> params) =>
      name == 'snapshot' ? snapshot.future : super.command(name, params);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('启动请求晚于页面销毁时不会遗留定时器', (tester) async {
    final gateway = _DelayedStartup();
    final controller = FocusController(gateway);
    final startup = controller.initialize();
    controller.dispose();
    gateway.snapshot.complete(jsonEncode(sampleState()));
    await startup;
    expect(controller.loaded, isFalse);
  });

  testWidgets('禁用轮询的预览在恢复前台后仍不启动定时器', (tester) async {
    var polls = 0;
    final gateway = TestGateway()
      ..delayedPoll = () async {
        polls++;
        return '{}';
      };
    final controller = FocusController(gateway);
    addTearDown(controller.dispose);
    await controller.initialize(polling: false);
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(polls, 0);
  });
  testWidgets('触感分级、旧备份迁移、关闭及失败时保持静默', (tester) async {
    final pulses = captureHaptics();
    final g = TestGateway();
    final controller = FocusController(g);
    addTearDown(controller.dispose);
    final settings = g.data['settings'] as Map;
    settings.remove('haptics');
    await controller.initialize(polling: false);
    expect(AppHaptics.enabled, isTrue);
    settings['haptics'] = false;
    await controller.reload();
    AppHaptics.selection();
    AppHaptics.light();
    AppHaptics.medium();
    expect(pulses, isEmpty);
    final enabling = controller.command('setting', {
      'key': 'hapticsEnabled',
      'value': true,
    });
    expect(pulses, ['light']);
    await enabling;
    await controller.command('start', {'goal': 'Practice'});
    await controller.command('pause');
    await controller.command('deleteSession', {'id': 'unused'});
    expect(pulses, ['light', 'light', 'selection', 'medium']);
    g.fail = true;
    expect(await controller.command('reset'), isFalse);
    expect(
      await controller.command('setting', {
        'key': 'hapticsEnabled',
        'value': false,
      }),
      isFalse,
    );
    expect(AppHaptics.enabled, isTrue);
    g.fail = false;
    await controller.command('setting', {
      'key': 'hapticsEnabled',
      'value': false,
    });
    await controller.reload();
    expect(AppHaptics.enabled, isFalse);
    expect(pulses.length, 4);
  });
  test('迟到的轮询结果不会把暂停状态恢复成运行', () async {
    final g = TestGateway();
    final c = FocusController(g);
    await c.initialize(polling: false);
    await c.command('start', {'goal': 'Practice'});
    final delayed = Completer<String>();
    final stale = jsonEncode({
      'active': {...g.data['active'] as Map},
      'elapsedMs': 15000,
      'selectedTaskId': 'math',
      'sessionCount': 0,
    });
    g.delayedPoll = () => delayed.future;
    final pending = c.poll();
    await c.command('pause');
    delayed.complete(stale);
    await pending;
    expect(c.state.active!.running, isFalse);
    c.dispose();
  });
  test('轻量轮询保留统计缓存，自动结束会完整刷新记录', () async {
    final g = TestGateway();
    final controller = FocusController(g);
    await controller.initialize(polling: false);
    await controller.command('start', {'goal': 'Practice'});
    final sessions = controller.state.sessions;
    var screenChanges = 0;
    controller.addListener(() => screenChanges++);
    final ticks = controller.timerTicks.value;
    g.data['elapsedMs'] = 20000;
    await controller.poll();
    expect(controller.state.elapsedMs, 20000);
    expect(screenChanges, 0);
    expect(controller.timerTicks.value, ticks + 1);
    expect(identical(sessions, controller.state.sessions), isTrue);
    g.data['active'] = null;
    (g.data['sessions'] as List).add({
      'id': 's',
      'taskId': 'math',
      'title': '数学',
      'color': '#087dff',
      'mode': 'down',
      'startAt': 100000,
      'endAt': 160000,
      'durationMs': 60000,
      'segments': [
        {'start': 100000, 'end': 160000},
      ],
    });
    await controller.poll();
    expect(controller.state.active, isNull);
    expect(controller.state.sessions.single.durationMs, 60000);
    expect(screenChanges, 1);
    controller.dispose();
  });
}
