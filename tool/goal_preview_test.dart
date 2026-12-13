// Render the real app with isolated, in-memory demonstration records.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shiguang_focus/controller.dart';
import 'package:shiguang_focus/main.dart';
import 'package:shiguang_focus/models.dart';

import '../test/ctdp_gateway.dart';
import '../test/record_navigation.dart';
import '../test/test_gateway.dart';

void main() {
  testWidgets('Render goal prompt, goal-first history and record editor', (
    tester,
  ) async {
    const output = String.fromEnvironment('PREVIEW_DIR');
    const fontPath = String.fromEnvironment('PREVIEW_FONT');
    const iconPath = String.fromEnvironment('PREVIEW_ICONS');
    if (output.isEmpty) throw StateError('PREVIEW_DIR is required');
    final previousShadows = debugDisableShadows;
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = previousShadows);
    await tester.runAsync(() async {
      await Directory(output).create(recursive: true);
      final bytes = await File(fontPath).readAsBytes();
      for (final name in ['Roboto', 'Ahem']) {
        await (FontLoader(
          name,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
      final icons = await File(iconPath).readAsBytes();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(Future.value(ByteData.sublistView(icons)))).load();
    });
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
    tester.view.viewPadding = tester.view.padding;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    final g = TestGateway();
    (g.data['settings'] as Json)['haptics'] = false;
    (g.data['tasks'] as List).add({
      'id': 'english',
      'title': '英语',
      'color': '#8b70e8',
      'icon': 'language',
      'mode': 'down',
      'minutes': 25,
      'done': false,
    });
    final now = beijingNow();
    for (var i = 0; i < 3; i++) {
      final start = beijingEpoch(
        beijingCalendar(now.year, now.month, now.day, 8 + i),
      );
      final task = (g.data['tasks'] as List)[i] as Json;
      final duration = [45, 35, 25][i] * 60000;
      (g.data['sessions'] as List).add({
        'id': 'goal-preview-$i',
        'taskId': task['id'],
        'title': task['title'],
        'goal': ['完成第三章的 10 道练习题', '阅读《深度工作》第二章并整理笔记', '复习 20 个高频单词'][i],
        'color': task['color'],
        'mode': task['mode'],
        'startAt': start,
        'endAt': start + duration,
        'durationMs': duration,
        'segments': [
          {'start': start, 'end': start + duration},
        ],
      });
    }
    final c = FocusController(g);
    addTearDown(c.dispose);
    const canvas = ValueKey('goal-preview-canvas');
    await tester.pumpWidget(
      RepaintBoundary(
        key: canvas,
        child: ShiguangApp(controller: c, startPolling: false),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> capture(String name) async {
      final render = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(canvas),
      );
      await tester.runAsync(() async {
        final image = await render.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '$output/$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
    }

    await capture('todo');
    await tester.tap(find.byTooltip('开始专注').first);
    await tester.pumpAndSettle();
    expect(c.state.active!.goal, isEmpty);
    expect(find.byKey(const ValueKey('focus-goal-input')), findsNothing);
    await capture('goal-off-running');
    await c.command('finish');
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    await capture('goal-setting-off');
    await tester.tap(find.text('普通计时填写目标'));
    await tester.pumpAndSettle();
    expect(c.state.settings.promptFocusGoal, isTrue);
    await capture('goal-setting-on');
    await tester.tap(find.text('待办').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('开始专注').first);
    await tester.pumpAndSettle();
    await capture('goal-empty');
    await tester.enterText(
      find.byKey(const ValueKey('focus-goal-input')),
      '完成第三章的 10 道练习题',
    );
    await tester.pumpAndSettle();
    await capture('goal-filled');
    await tester.tap(find.byKey(const ValueKey('cancel-focus-goal')));
    await tester.pumpAndSettle();
    await c.command('setting', {'key': 'theme', 'value': 'dark'});
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('开始专注').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('focus-goal-input')),
      '完成第三章的 10 道练习题',
    );
    await tester.pumpAndSettle();
    await capture('goal-dark');
    await tester.tap(find.byKey(const ValueKey('cancel-focus-goal')));
    await tester.pumpAndSettle();
    await c.command('setting', {'key': 'theme', 'value': 'light'});
    await tester.pumpAndSettle();
    await tester.tap(find.text('统计数据').last);
    await tester.pumpAndSettle();
    await capture('stats-header');
    g.data['ctdp'] = protocolFixture('idle')['ctdp'];
    await c.reload();
    await tester.pumpAndSettle();
    await capture('stats-ctdp-header');
    g.data.remove('ctdp');
    await c.reload();
    await tester.pumpAndSettle();
    await showStatsRecords(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('focus-record-goal-preview-0')),
    );
    await tester.pumpAndSettle();
    await capture('goal-records');
    await tester.tap(find.byKey(const ValueKey('focus-record-goal-preview-0')));
    await tester.pumpAndSettle();
    await capture('goal-detail');
    await tester.tap(find.text('编辑记录'));
    await tester.pumpAndSettle();
    await capture('goal-editor');
    await tester.tap(find.byTooltip('关闭记录编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    await capture('settings');
    final row = find
        .ancestor(of: find.text('屏幕常亮'), matching: find.byType(InkWell))
        .first;
    final control = find.descendant(of: row, matching: find.byType(Switch));
    for (final direction in ['on', 'off']) {
      await capture('switch-$direction-00');
      await tester.tap(control);
      await tester.pump();
      for (var n = 1; n <= 15; n++) {
        await tester.pump(const Duration(milliseconds: 20));
        await capture('switch-$direction-${n.toString().padLeft(2, '0')}');
      }
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox());
    debugDisableShadows = previousShadows;
  });
}
